// Questions before unsaved work gets lost: disks, the tape recording and the
// source text. Saving a session keeps all three safe.
import { getCurrentWindow } from "@tauri-apps/api/window";
import { get } from "svelte/store";
import { askConfirm } from "./confirm";
import { disks, refreshDisks } from "./disks";
import { t } from "./i18n";
import { cassetteState } from "./machineApi";

/** What an action is about to discard. */
export interface Discards {
  /** The disks in all drives, or in one of them. */
  disks?: "all" | number;
  recording?: boolean;
  /** The editor's text, if it was changed. */
  source?: boolean;
}

/** One line for everything among `discards` that is not saved anywhere. */
async function unsavedWork(discards: Discards): Promise<string[]> {
  const text = get(t);
  const items: string[] = [];
  if (discards.disks !== undefined) {
    await refreshDisks();
    (get(disks)?.drives ?? []).forEach((d, i) => {
      if (d.unsaved && (discards.disks === "all" || discards.disks === i)) {
        items.push(`${text("disks.drive")} ${i}: ${d.name ?? ""}`);
      }
    });
  }
  if (discards.recording) {
    const tape = await cassetteState();
    if (tape?.recording_unsaved) {
      items.push(`${text("unsaved.recording")} (${tape.recorded_bytes} ${text("peripherals.bytes")})`);
    }
  }
  if (discards.source) items.push(text("unsaved.source"));
  return items;
}

function ask(items: string[], discards: Discards): Promise<boolean> {
  const text = get(t);
  return askConfirm({
    title: text("unsaved.title"),
    message: text("unsaved.text"),
    items,
    // A session is the only file for the source, and one save for several things.
    hint: discards.source || items.length > 1 ? text("unsaved.hint") : undefined,
    confirm: text("unsaved.discard"),
    cancel: text("unsaved.keep"),
  });
}

/** Ask before unsaved work gets lost. True = go ahead. */
export async function confirmLoss(discards: Discards): Promise<boolean> {
  const items = await unsavedWork(discards);
  return items.length === 0 || ask(items, discards);
}

/** Ask before closing the window loses work. Resolves to "stop watching". */
export function guardWindowClose(discards: () => Discards): Promise<() => void> {
  const win = getCurrentWindow();
  return win.onCloseRequested(async (event) => {
    try {
      const all = discards();
      const items = await unsavedWork(all);
      if (items.length === 0) return;
      // Closed from the taskbar while minimized: the question must be visible.
      await win.unminimize();
      await win.setFocus();
      if (!(await ask(items, all))) event.preventDefault();
    } catch (e) {
      // The window must stay closable whatever goes wrong here.
      console.error("Close check failed:", e);
    }
  });
}
