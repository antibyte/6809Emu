// Floppy disk drives of the CoCo 2 (Disk BASIC) and the Dragon 32 (DragonDOS).
import { invoke } from "@tauri-apps/api/core";
import { writable } from "svelte/store";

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
  /** Modified, and the changes are in no session file either. */
  unsaved: boolean;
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

const FLOPPY_SOUND_KEY = "floppySound";

function loadFloppySound(): boolean {
  try {
    return localStorage.getItem(FLOPPY_SOUND_KEY) !== "false";
  } catch {
    return true;
  }
}

/** The disk drives can be heard (on by default, persisted). */
export const floppySound = writable(loadFloppySound());

floppySound.subscribe((on) => {
  try {
    localStorage.setItem(FLOPPY_SOUND_KEY, String(on));
  } catch {
    /* storage unavailable */
  }
  invoke("set_floppy_sound", { on }).catch((e) => console.error("Floppy sound switch failed:", e));
});

/** Disk operating systems that come with the emulator. */
export type DiskSystem = "os9" | "taskdos";

/** Restart the CoCo 2 with the built-in disks of `system` and boot them. */
export const startDiskSystem = (system: DiskSystem) => change(`machine_start_${system}`);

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
