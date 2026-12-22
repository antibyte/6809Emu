<script lang="ts">
  import { t } from "../i18n";
  import { showToast } from "../toast";
  import { errorText, saveBytes } from "../saveFile";
  import {
    disks,
    ejectDisk,
    exportDisk,
    floppySound,
    fromBase64,
    insertBlankDisk,
    insertDisk,
    markDiskSaved,
    setDiskController,
    writeProtectDisk,
    type DiskState,
    type DiskSystem,
    type DriveState,
  } from "../disks";
  import type { MachineKind } from "../types";
  import { confirmLoss } from "../unsaved";
  import Icon from "./Icon.svelte";

  let {
    kind,
    onRestart,
    onStartDiskSystem,
  }: {
    kind: MachineKind;
    /** The controller was plugged in or out, which restarts the machine. */
    onRestart?: () => void;
    onStartDiskSystem?: (system: DiskSystem) => void;
  } = $props();

  let busy = $state(false);
  let input: HTMLInputElement | undefined = $state();
  let pickFor = 0;

  /** Run a disk command; `failed` introduces the error message. */
  async function run(failed: string, action: () => Promise<DiskState | void>) {
    if (busy) return;
    busy = true;
    const before = $disks?.controller;
    try {
      const after = await action();
      if (after && after.controller !== before) onRestart?.();
    } catch (e) {
      showToast(`${$t(failed)}: ${errorText(e)}`, "error");
    } finally {
      busy = false;
    }
  }

  function pick(drive: number) {
    pickFor = drive;
    input?.click();
  }

  async function onPicked() {
    const file = input?.files?.[0];
    const drive = pickFor;
    if (!file) return;
    await run("disks.insertFailed", async () => {
      if (await confirmLoss({ disks: drive })) return insertDisk(drive, file);
    });
    if (input) input.value = ""; // allow picking the same file again
  }

  function insertBlank(drive: number) {
    void run("disks.insertFailed", async () => {
      // DragonDOS has its own format, written by DSKINIT.
      const formatted = kind === "coco2";
      const state = await insertBlankDisk(drive, `${$t("disks.newName")}.dsk`, formatted);
      if (!formatted) showToast($t("disks.formatFirst"), "info");
      return state;
    });
  }

  function eject(drive: number) {
    void run("disks.ejectFailed", async () => {
      if (await confirmLoss({ disks: drive })) return ejectDisk(drive);
    });
  }

  function saveDisk(drive: number, state: DriveState) {
    void run("peripherals.saveFailed", async () => {
      const file = await exportDisk(drive);
      const name = withExtension(state.name ?? "disk", file.format, state.format);
      const saved = await saveBytes(name, fromBase64(file.data_b64), "Disk", [file.format]);
      if (!saved) return;
      if (file.format !== state.format) showToast($t("disks.savedAsDmk"), "info");
      return markDiskSaved(drive, file.revision);
    });
  }

  /** Keep the name; replace the extension when the file type had to change. */
  function withExtension(name: string, format: string, original: string | null): string {
    if (format === original && name.includes(".")) return name;
    return `${name.replace(/\.[^.]*$/, "")}.${format}`;
  }

  function details(d: DriveState): string {
    const sides = d.heads === 1 ? $t("disks.side") : $t("disks.sides");
    const size =
      d.sectors === 0
        ? $t("disks.unformatted")
        : `${d.cylinders} ${$t("disks.tracks")} · ${d.heads} ${sides}`;
    return `${(d.format ?? "").toUpperCase()} · ${size} · ${$t("disks.head")} ${d.cylinder}`;
  }
</script>

{#if $disks}
  <section class="group" aria-label={$t("disks.title")}>
    <div class="group-head">
      <span class="group-title">{$t("disks.title")}</span>
      <label class="plug" title={$t("disks.controllerHint")}>
        {$t("disks.controller")}
        <input
          class="switch"
          type="checkbox"
          role="switch"
          checked={$disks.controller}
          disabled={busy}
          onchange={(e) => {
            const on = e.currentTarget.checked;
            void run("disks.controllerFailed", () => setDiskController(on));
          }}
        />
      </label>
    </div>

    {#if kind === "coco2"}
      <div class="systems">
        <button class="btn" disabled={busy} onclick={() => onStartDiskSystem?.("taskdos")} title={$t("disks.startTaskdosHint")}>
          <Icon name="play" size={12} />{$t("disks.startTaskdos")}
        </button>
        <button class="btn" disabled={busy} onclick={() => onStartDiskSystem?.("os9")} title={$t("disks.startOs9Hint")}>
          <Icon name="play" size={12} />{$t("disks.startOs9")}
        </button>
      </div>
    {/if}

    {#each $disks.drives as d, i (i)}
      <div class="drive" class:loaded={d.loaded} role="group" aria-label={`${$t("disks.drive")} ${i}`}>
        <div class="drive-line">
          <span class="led" class:on={d.active} title={d.active ? $t("disks.active") : undefined}></span>
          <span class="drive-no mono" title={`${$t("disks.drive")} ${i}`}>{i}</span>
          {#if d.loaded}
            <span class="drive-name mono" title={d.name ?? ""}>{d.name}</span>
            {#if d.modified}<span class="chip">{$t("disks.modified")}</span>{/if}
          {:else}
            <span class="drive-name empty">{$t("disks.empty")}</span>
            <button class="mini-btn" disabled={busy} onclick={() => pick(i)}>{$t("disks.insert")}</button>
            <button class="mini-btn" disabled={busy} onclick={() => insertBlank(i)}>{$t("disks.new")}</button>
          {/if}
        </div>
        {#if d.loaded}
          <div class="sub mono">{details(d)}</div>
          <div class="drive-actions">
            <button class="mini-btn" disabled={busy} onclick={() => pick(i)}>{$t("disks.swap")}</button>
            <button class="mini-btn" disabled={busy} onclick={() => saveDisk(i, d)}>{$t("peripherals.save")}</button>
            <button class="mini-btn" disabled={busy} onclick={() => eject(i)}>{$t("peripherals.eject")}</button>
            <label class="check">
              <input
                type="checkbox"
                checked={d.write_protected}
                disabled={busy}
                onchange={(e) => {
                  const on = e.currentTarget.checked;
                  void run("disks.protectFailed", () => writeProtectDisk(i, on));
                }}
              />
              {$t("disks.protected")}
            </label>
          </div>
        {/if}
      </div>
    {/each}

    <label class="plug sound" title={$t("disks.soundHint")}>
      {$t("disks.sound")}
      <input class="switch" type="checkbox" role="switch" bind:checked={$floppySound} />
    </label>

    <input
      class="file-input"
      type="file"
      accept=".dsk,.jvc,.os9,.vdk,.dmk"
      bind:this={input}
      onchange={onPicked}
      tabindex="-1"
      aria-hidden="true"
    />
    {#if $disks.hides_ay}
      <div class="hint warn">{$t("disks.hidesAy")}</div>
    {/if}
    <div class="hint">
      {$disks.controller ? $t(kind === "coco2" ? "disks.hintCoco" : "disks.hintDragon") : $t("disks.hintOff")}
    </div>
  </section>
{/if}

<style>
  .group {
    display: flex;
    flex-direction: column;
    gap: 6px;
    padding-bottom: 10px;
    border-bottom: 1px solid var(--border);
  }

  .group-head {
    display: flex;
    align-items: center;
    justify-content: space-between;
    gap: 8px;
  }

  .group-title {
    color: var(--text-faint);
    text-transform: uppercase;
    letter-spacing: 0.04em;
    font-size: 10px;
    font-weight: 600;
  }

  .systems {
    display: flex;
    flex-wrap: wrap;
    gap: 6px;
  }

  .plug,
  .check {
    display: inline-flex;
    align-items: center;
    gap: 6px;
    font-size: 11px;
    color: var(--text-dim);
    cursor: pointer;
  }

  .sound {
    justify-content: space-between;
  }

  .check {
    gap: 4px;
    margin-left: auto;
  }

  .btn {
    display: inline-flex;
    align-items: center;
    gap: 5px;
    align-self: flex-start;
    background: var(--bg-0);
    color: var(--text);
    border: 1px solid var(--border);
    border-radius: var(--radius-sm);
    padding: 4px 9px;
    font-size: 11px;
    cursor: pointer;
  }

  .btn:hover:not(:disabled) {
    border-color: var(--accent-line);
    color: var(--accent);
  }

  .btn:disabled {
    opacity: 0.5;
    cursor: default;
  }

  .drive {
    display: flex;
    flex-direction: column;
    gap: 4px;
    padding: 5px 8px;
    border-radius: var(--radius-sm);
    background: var(--bg-0);
  }

  .drive-line {
    display: flex;
    align-items: center;
    gap: 6px;
    min-width: 0;
  }

  .led {
    flex: none;
    width: 7px;
    height: 7px;
    border-radius: 50%;
    background: var(--border-strong);
  }

  .led.on {
    background: var(--danger);
    box-shadow: 0 0 5px var(--danger);
  }

  .drive-no {
    flex: none;
    color: var(--text-dim);
    font-size: 11px;
    font-weight: 700;
  }

  .drive-name {
    flex: 1;
    min-width: 0;
    color: var(--text);
    font-size: 11px;
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
  }

  .drive-name.empty {
    color: var(--text-faint);
  }

  .chip {
    flex: none;
    font-size: 10px;
    font-weight: 700;
    color: var(--accent);
    background: var(--accent-soft);
    padding: 1px 6px;
    border-radius: 3px;
  }

  .sub {
    color: var(--text-faint);
    font-size: 10px;
  }

  .drive-actions {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: 4px;
    margin-left: -6px;
  }

  .mini-btn {
    flex: none;
    background: none;
    border: 1px solid transparent;
    border-radius: var(--radius-sm);
    color: var(--accent);
    font-size: 10.5px;
    padding: 1px 6px;
    cursor: pointer;
  }

  .mini-btn:hover:not(:disabled) {
    border-color: var(--accent-line);
    background: var(--accent-soft);
  }

  .mini-btn:disabled {
    color: var(--text-faint);
    cursor: default;
  }

  .file-input {
    display: none;
  }

  .hint {
    color: var(--text-faint);
    font-size: 10px;
    line-height: 1.4;
  }

  .hint.warn {
    color: var(--text);
  }
</style>
