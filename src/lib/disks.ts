// Floppy disk drives of the CoCo 2 (Disk BASIC) and the Dragon 32 (DragonDOS).
import { invoke } from "@tauri-apps/api/core";
import { getCurrentWindow } from "@tauri-apps/api/window";
import { get, writable } from "svelte/store";
import { askConfirm } from "./confirm";
import { t } from "./i18n";

export interface DriveState {
  loaded: boolean;
  name: string | null;
  /** File type of the image: "dsk", "vdk" or "dmk". */
  format: string | null;
  cylinders: number;
  heads: number;
  sectors: number;
  write_protected: boolean;
  /** Written to since it was inserted or last saved. */
  modified: boolean;
  /** Head position. */
  cylinder: number;
  /** Selected with the motor running. */
  active: boolean;
}

export interface DiskState {
  /** The controller is plugged into the cartridge slot. */
  controller: boolean;
  /** Firmware on the controller. */
  dos: string;
  motor: boolean;
  drives: DriveState[];
  /** The enabled AY-3-8910 lies in the controller's address range. */
  hides_ay: boolean;
}

export interface DiskFile {
  data_b64: string;
  format: string;
  revision: number;
}

/** Last known state; null on machines without disk drives. */
export const disks = writable<DiskState | null>(null);

/** Every command answers with the new state. */
async function change(command: string, args: Record<string, unknown> = {}): Promise<DiskState> {
  const state = await invoke<DiskState>(command, args);
  disks.set(state);
  return state;
}

export async function refreshDisks(): Promise<void> {
  disks.set(await invoke<DiskState | null>("machine_disk_state"));
}

/** Plug the controller in or out; this restarts the machine. */
export const setDiskController = (on: boolean) => change("machine_disk_controller", { on });

/** Insert an image file; without a controller this also plugs that in. */
export async function insertDisk(drive: number, file: File): Promise<DiskState> {
  return change("machine_disk_insert", { drive, name: file.name, dataB64: await toBase64(file) });
}

/** Insert a new disk, formatted for Disk BASIC or not formatted at all. */
export const insertBlankDisk = (drive: number, name: string, formatted: boolean) =>
  change("machine_disk_insert_blank", { drive, name, formatted });

export const ejectDisk = (drive: number) => change("machine_disk_eject", { drive });

export const writeProtectDisk = (drive: number, on: boolean) =>
  change("machine_disk_write_protect", { drive, on });

export const exportDisk = (drive: number) => invoke<DiskFile>("machine_disk_export", { drive });

/** The export with this revision is stored in a file. */
export const markDiskSaved = (drive: number, revision: number) =>
  change("machine_disk_mark_saved", { drive, revision });

/** Restart the CoCo 2 with the built-in NitrOS-9 disks and boot them. */
export const startOs9 = () => change("machine_start_os9");

function toBase64(file: Blob): Promise<string> {
  return new Promise((resolve, reject) => {
    const reader = new FileReader();
    reader.onload = () => resolve(String(reader.result).split(",", 2)[1] ?? "");
    reader.onerror = () => reject(reader.error);
    reader.readAsDataURL(file);
  });
}

export function fromBase64(data: string): Uint8Array<ArrayBuffer> {
  return Uint8Array.from(atob(data), (c) => c.charCodeAt(0));
}

/** Disks with unsaved changes, in one drive or in all of them. */
async function unsavedDisks(drive?: number) {
  await refreshDisks();
  return (get(disks)?.drives ?? [])
    .map((d, index) => ({ index, name: d.name ?? "", modified: d.modified }))
    .filter((d) => d.modified && (drive === undefined || d.index === drive));
}

/**
 * Ask before unsaved disk changes get lost (in one drive or in all of them).
 * True = go ahead.
 */
export async function confirmDiskLoss(drive?: number): Promise<boolean> {
  const changed = await unsavedDisks(drive);
  if (changed.length === 0) return true;
  const text = get(t);
  return askConfirm({
    title: text("disks.unsavedTitle"),
    message: text("disks.unsavedText"),
    items: changed.map((d) => `${text("disks.drive")} ${d.index}: ${d.name}`),
    confirm: text("disks.discard"),
    cancel: text("disks.keep"),
  });
}

/** Ask before closing the window loses disk changes. Resolves to "stop watching". */
export function guardWindowClose(): Promise<() => void> {
  const win = getCurrentWindow();
  return win.onCloseRequested(async (event) => {
    try {
      if ((await unsavedDisks()).length === 0) return;
      // Closed from the taskbar while minimized: the question must be visible.
      await win.unminimize();
      await win.setFocus();
      if (!(await confirmDiskLoss())) event.preventDefault();
    } catch (e) {
      // The window must stay closable whatever goes wrong here.
      console.error("Close check failed:", e);
    }
  });
}
