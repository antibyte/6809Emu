// Save bytes through the native dialog.
import { save } from "@tauri-apps/plugin-dialog";
import { writeFile } from "@tauri-apps/plugin-fs";
import { get } from "svelte/store";
import { t } from "./i18n";
import { showToast } from "./toast";

export type Bytes = Uint8Array<ArrayBuffer>;

export function errorText(e: unknown): string {
  return e instanceof Error ? e.message : String(e);
}

function downloadBlob(name: string, bytes: Bytes) {
  const blob = new Blob([bytes], { type: "application/octet-stream" });
  const url = URL.createObjectURL(blob);
  const link = document.createElement("a");
  link.href = url;
  link.download = name;
  link.click();
  setTimeout(() => URL.revokeObjectURL(url), 1000);
}

/**
 * Native save dialog + fs write; falls back to a browser download.
 * False if the user cancels or writing fails (which is reported here).
 */
export async function saveBytes(
  name: string,
  bytes: Bytes,
  filterName: string,
  extensions: string[]
): Promise<boolean> {
  let path: string | null;
  try {
    path = await save({
      title: get(t)("peripherals.save"),
      defaultPath: name,
      filters: [{ name: filterName, extensions }],
    });
  } catch {
    downloadBlob(name, bytes);
    return true;
  }
  if (!path) return false;
  try {
    await writeFile(path, bytes);
    return true;
  } catch (e) {
    showToast(`${get(t)("peripherals.saveFailed")}: ${errorText(e)}`, "error");
    return false;
  }
}
