<script lang="ts">
  import { t } from "../i18n";
  import { theme } from "../theme";
  import { locale } from "../i18n";
  import Icon from "./Icon.svelte";
  import Popover from "./Popover.svelte";
  import logo from "../assets/logo.png";
  import { layout, togglePanel, type PanelId } from "../layout";
  import { toHex } from "../format";
  import type { DiskSystem } from "../disks";
  import type { IconName } from "../icons";
  import type { CpuVariant, MachineInfo, MachineKind } from "../types";

  let {
    running,
    busy,
    onRun,
    onPause,
    onStep,
    onReset,
    onInterrupt,
    onImport,
    onExport,
    onSendEprom,
    onSaveSession,
    onLoadSession,
    cpuVariant,
    onCpuVariantChange,
    machineKind,
    machineProfiles,
    onMachineChange,
    machineChanging,
    loadAddr,
    resetPc,
    onLoadAddrChange,
    onResetPcChange,
    configDirty,
    onApplyConfig,
    aciaEnabled,
    onAciaToggle,
    aciaBase,
    onAciaBaseChange,
    aciaBaud,
    onAciaBaudChange,
    aciaMotorola = false,
    onAciaMotorolaChange = () => {},
    aciaStrictRx = false,
    onAciaStrictRxChange = () => {},
    onCycleTheme,
    onToggleLocale,
    boardAvailable,
    videoAvailable,
    videoActive,
    onToggleVideo,
    onOpenShortcuts,
    onResetLayout,
    onCheckUpdates,
    appVersion = "",
    updateAvailable = false,
    piaEnabled,
    onPiaToggle,
    piaBase,
    onPiaBaseChange,
    ayEnabled,
    onAyToggle,
    ayBase,
    onAyBaseChange,
    ayChipClock,
    onAyChipClockChange,
    speechEnabled,
    onSpeechToggle,
    speechBase,
    onSpeechBaseChange,
    vdpEnabled,
    onVdpToggle,
    vdpBase,
    onVdpBaseChange,
    diskController = null,
    onDiskControllerToggle = () => {},
    onStartDiskSystem = () => {},
  }: {
    running: boolean;
    busy: boolean;
    onRun: () => void;
    onPause: () => void;
    onStep: () => void;
    onReset: () => void;
    onInterrupt: (type: "irq" | "firq" | "nmi") => void;
    onImport: () => void;
    onExport: () => void;
    onSendEprom: () => void;
    onSaveSession: () => void;
    onLoadSession: () => void;
    cpuVariant: CpuVariant;
    onCpuVariantChange: (v: CpuVariant) => void;
    machineKind: MachineKind;
    machineProfiles: MachineInfo[];
    onMachineChange: (k: MachineKind) => void;
    machineChanging: boolean;
    loadAddr: number;
    resetPc: number;
    onLoadAddrChange: (v: number) => void;
    onResetPcChange: (v: number) => void;
    configDirty: boolean;
    onApplyConfig: () => void;
    aciaEnabled: boolean;
    onAciaToggle: (enabled: boolean) => void;
    aciaBase: number;
    onAciaBaseChange: (v: number) => void;
    aciaBaud: number;
    onAciaBaudChange: (v: number) => void;
    /** RS = A0 register order (status/control at base, data at base+1). */
    aciaMotorola?: boolean;
    onAciaMotorolaChange?: (v: boolean) => void;
    /** Strict receive timing with real overrun instead of host flow control. */
    aciaStrictRx?: boolean;
    onAciaStrictRxChange?: (v: boolean) => void;
    onCycleTheme: () => void;
    onToggleLocale: () => void;
    /** CoCo 2 or Dragon 32: keyboard, joysticks, cassette, disks. */
    boardAvailable: boolean;
    videoAvailable: boolean;
    videoActive: boolean;
    onToggleVideo: () => void;
    onOpenShortcuts: () => void;
    onResetLayout: () => void;
    onCheckUpdates: () => void;
    appVersion?: string;
    updateAvailable?: boolean;
    piaEnabled: boolean;
    onPiaToggle: (enabled: boolean) => void;
    piaBase: number;
    onPiaBaseChange: (v: number) => void;
    ayEnabled: boolean;
    onAyToggle: (enabled: boolean) => void;
    ayBase: number;
    onAyBaseChange: (v: number) => void;
    ayChipClock: number;
    onAyChipClockChange: (v: number) => void;
    speechEnabled: boolean;
    onSpeechToggle: (enabled: boolean) => void;
    speechBase: number;
    onSpeechBaseChange: (v: number) => void;
    vdpEnabled: boolean;
    onVdpToggle: (enabled: boolean) => void;
    vdpBase: number;
    onVdpBaseChange: (v: number) => void;
    /** Floppy controller plugged in; null on machines without one. */
    diskController?: boolean | null;
    onDiskControllerToggle?: (on: boolean) => void;
    onStartDiskSystem?: (system: DiskSystem) => void;
  } = $props();

  /** The list follows `machineKind`, so it stays put if the change is called off. */
  function pickMachine(e: Event) {
    const select = e.target as HTMLSelectElement;
    const kind = select.value as MachineKind;
    select.value = machineKind;
    onMachineChange(kind);
  }

  const themeLabel = $derived(
    $theme === "dark" ? $t("theme.dark") : $theme === "light" ? $t("theme.light") : $t("theme.highContrast"),
  );
  const localeLabel = $derived($locale === "de" ? "DE" : "EN");

  type ViewPanel = { id: PanelId; icon: IconName; label: string; missing?: string };

  /** Panels by screen area. `missing` says why a panel cannot be shown right now. */
  const viewGroups: { label: string; panels: ViewPanel[] }[] = $derived.by(() => {
    const board = boardAvailable ? undefined : $t("panels.needsBoard");
    const screen = videoAvailable ? undefined : $t("panels.needsVideo");
    const chip = (on: boolean) => (on ? undefined : $t("panels.needsHardware"));
    return [
      {
        label: $t("panels.groupSidebar"),
        panels: [
          { id: "registers", icon: "registers", label: $t("registers.title") },
          { id: "io", icon: "io", label: $t("machine.ioTitle") },
          { id: "breakpoints", icon: "breakpoint", label: $t("breakpoints.title") },
          { id: "watchpoints", icon: "watch", label: $t("watchpoints.title") },
          { id: "pia", icon: "chip", label: $t("pia.title"), missing: chip(piaEnabled) },
          { id: "ay", icon: "sound", label: $t("ay.title"), missing: chip(ayEnabled) },
          { id: "speech", icon: "sound", label: $t("speech.title"), missing: chip(speechEnabled) },
          { id: "peripherals", icon: "folder-open", label: $t("peripherals.title"), missing: board },
        ],
      },
      {
        label: $t("panels.groupCenter"),
        panels: [
          { id: "disasm", icon: "disasm", label: $t("disasm.title") },
          { id: "asm", icon: "code", label: $t("asm.title") },
          { id: "video", icon: "video", label: $t("machine.videoTitle"), missing: screen },
        ],
      },
      {
        label: $t("panels.groupBottom"),
        panels: [
          { id: "memory", icon: "memory", label: $t("memory.title") },
          { id: "trace", icon: "trace", label: $t("trace.title") },
          { id: "terminal", icon: "terminal", label: $t("acia.title"), missing: chip(aciaEnabled) },
        ],
      },
    ];
  });

  /** Commits a hex field on Enter or when it loses focus; anything else puts the old value back. */
  function hexInput(handler: (v: number) => void, current: number) {
    return (e: Event) => {
      const input = e.target as HTMLInputElement;
      const text = input.value.trim().replace(/^\$/, "");
      if (/^[0-9a-f]{1,4}$/i.test(text)) handler(parseInt(text, 16));
      else input.value = toHex(current, 4);
    };
  }

  const standardBauds = [300, 1200, 2400, 4800, 9600, 19200, 38400, 57600, 115200];
  // Keep a non-standard rate chosen by a machine profile selectable.
  const baudOptions = $derived(
    standardBauds.includes(aciaBaud)
      ? standardBauds
      : [...standardBauds, aciaBaud].sort((a, b) => a - b)
  );

  const chipClockPresets = [1_000_000, 1_773_400, 1_996_800, 2_000_000];
</script>

<header class="app-header">
  <div class="brand">
    <img class="logo" src={logo} alt="6809" width="33" height="26" draggable="false" />
    <span class="brand-title">{$t("app.title")}</span>
  </div>

  <span class="sep"></span>

  <div class="transport">
    <button class="primary icon-btn" onclick={onRun} disabled={running || busy} title={$t("shortcuts.run")} aria-label={$t("shortcuts.run")}>
      <Icon name="run" size={13} /><span class="lbl">{$t("toolbar.run")}</span>
    </button>
    <button class="icon-btn" onclick={onPause} disabled={!running} title={$t("shortcuts.pause")} aria-label={$t("shortcuts.pause")}>
      <Icon name="pause" size={13} /><span class="lbl">{$t("toolbar.pause")}</span>
    </button>
    <button class="icon-btn" onclick={onStep} disabled={running || busy} title={$t("shortcuts.step")} aria-label={$t("shortcuts.step")}>
      <Icon name="step" size={13} /><span class="lbl">{$t("toolbar.step")}</span>
    </button>
    <button class="icon-btn" onclick={onReset} disabled={busy} title={$t("shortcuts.reset")} aria-label={$t("shortcuts.reset")}>
      <Icon name="reset" size={14} /><span class="lbl">{$t("toolbar.reset")}</span>
    </button>
  </div>

  <span class="sep"></span>

  <div class="interrupts" role="group" aria-label={$t("interrupts.group")}>
    <button class="ghost" onclick={() => onInterrupt("irq")} disabled={running} title={$t("interrupts.trigger").replace("{name}", "IRQ")}>IRQ</button>
    <button class="ghost" onclick={() => onInterrupt("firq")} disabled={running} title={$t("interrupts.trigger").replace("{name}", "FIRQ")}>FIRQ</button>
    <button class="ghost" onclick={() => onInterrupt("nmi")} disabled={running} title={$t("interrupts.trigger").replace("{name}", "NMI")}>NMI</button>
  </div>

  <span class="sep"></span>

  <div class="menus">
    <div class="menu-wrap">
      <Popover label={$t("menu.file")} buttonLabel={$t("menu.file")} icon="file">
        <button class="menu-item" onclick={onImport} disabled={busy}>
          <Icon name="import" size={13} /> {$t("menu.open")}
        </button>
        <button class="menu-item" onclick={onExport} disabled={busy} title={$t("memory.exportHint")}>
          <Icon name="export" size={13} /> {$t("menu.export")}
        </button>
        <button class="menu-item" onclick={onSendEprom} title={$t("eprom.menuHint")}>
          <Icon name="chip" size={13} /> {$t("menu.eprom")}
        </button>
        <div class="menu-sep"></div>
        <button class="menu-item" onclick={onSaveSession} disabled={busy}>
          <Icon name="save" size={13} /> {$t("menu.saveSession")}
        </button>
        <button class="menu-item" onclick={onLoadSession} disabled={busy}>
          <Icon name="folder-open" size={13} /> {$t("menu.loadSession")}
        </button>
        <div class="menu-sep"></div>
        <button class="menu-item" onclick={() => onStartDiskSystem("taskdos")} disabled={busy} title={$t("disks.startTaskdosHint")}>
          <Icon name="disk" size={13} /> {$t("disks.startTaskdos")}
        </button>
        <button class="menu-item" onclick={() => onStartDiskSystem("os9")} disabled={busy} title={$t("disks.startOs9Hint")}>
          <Icon name="disk" size={13} /> {$t("disks.startOs9")}
        </button>
      </Popover>
    </div>

    <div class="menu-wrap">
      <Popover label={$t("setup.title")} buttonLabel={$t("setup.title")} icon="settings" active={configDirty} kind="panel">
        <div class="setup">
          {#if running}
            <p class="notice">{$t("setup.pauseFirst")}</p>
          {/if}
          <div class="menu-label">{$t("machine.label")}</div>
          <label class="field">
            <span class="lk">{$t("setup.machine")}</span>
            <select value={machineKind} disabled={running || machineChanging} onchange={pickMachine}>
              {#each machineProfiles as profile}
                <option value={profile.kind}>{profile.name}</option>
              {/each}
            </select>
          </label>
          <p class="hint">{$t(`machine.desc.${machineKind}`)}</p>
          <label class="field">
            <span class="lk">{$t("cpu.label")}</span>
            <select value={cpuVariant} disabled={running} onchange={(e) => onCpuVariantChange((e.target as HTMLSelectElement).value as CpuVariant)}>
              <option value="mc6809">{$t("cpu.mc6809")}</option>
              <option value="hd6309">{$t("cpu.hd6309")}</option>
            </select>
          </label>

          <div class="menu-sep"></div>
          <div class="menu-label">{$t("setup.addresses")}</div>
          <label class="field">
            <span class="lk">{$t("config.loadAddr")}</span>
            <input class="mono" value={toHex(loadAddr, 4)} onchange={hexInput(onLoadAddrChange, loadAddr)} maxlength="5" spellcheck="false" />
          </label>
          <label class="field">
            <span class="lk">{$t("config.resetPc")}</span>
            <input class="mono" value={toHex(resetPc, 4)} onchange={hexInput(onResetPcChange, resetPc)} maxlength="5" spellcheck="false" />
          </label>
          {#if configDirty}
            <button class="primary apply" onclick={onApplyConfig}>
              <Icon name="check" size={13} /> {$t("setup.dirty")}
            </button>
          {/if}

          <div class="menu-sep"></div>
          <div class="menu-label">{$t("setup.extras")}</div>
          {#if diskController !== null}
          <label class="field" title={$t("disks.controllerHint")}>
            <span class="lk strong">{$t("setup.disks")}</span>
            <input class="switch" type="checkbox" role="switch" checked={diskController} disabled={running} onchange={(e) => onDiskControllerToggle((e.target as HTMLInputElement).checked)} />
          </label>
          {/if}
          <label class="field">
            <span class="lk strong">{$t("setup.acia")}</span>
            <input class="switch" type="checkbox" role="switch" checked={aciaEnabled} disabled={running} onchange={(e) => onAciaToggle((e.target as HTMLInputElement).checked)} />
          </label>
          {#if aciaEnabled}
          <label class="field sub">
            <span class="lk">{$t("setup.aciaBase")}</span>
            <input class="mono" value={toHex(aciaBase, 4)} disabled={running} onchange={hexInput(onAciaBaseChange, aciaBase)} maxlength="5" spellcheck="false" />
          </label>
            <label class="field sub">
              <span class="lk">{$t("setup.aciaBaud")}</span>
              <select value={aciaBaud} disabled={running} onchange={(e) => onAciaBaudChange(parseInt((e.target as HTMLSelectElement).value, 10))}>
                {#each baudOptions as b}
                  <option value={b}>{b}</option>
                {/each}
              </select>
            </label>
            <label class="field sub" title={$t("acia.motorolaHint")}>
              <span class="lk">{$t("acia.motorola")}</span>
              <input type="checkbox" checked={aciaMotorola} disabled={running} onchange={(e) => onAciaMotorolaChange((e.target as HTMLInputElement).checked)} />
            </label>
            <label class="field sub" title={$t("acia.strictRxHint")}>
              <span class="lk">{$t("acia.strictRx")}</span>
              <input type="checkbox" checked={aciaStrictRx} disabled={running} onchange={(e) => onAciaStrictRxChange((e.target as HTMLInputElement).checked)} />
            </label>
          {/if}
          <label class="field">
            <span class="lk strong">{$t("setup.pia")}</span>
            <input class="switch" type="checkbox" role="switch" checked={piaEnabled} disabled={running} onchange={(e) => onPiaToggle((e.target as HTMLInputElement).checked)} />
          </label>
          {#if piaEnabled}
          <label class="field sub">
            <span class="lk">{$t("pia.baseAddr")}</span>
            <input class="mono" value={toHex(piaBase, 4)} disabled={running} onchange={hexInput(onPiaBaseChange, piaBase)} maxlength="5" spellcheck="false" />
          </label>
          {/if}
          <label class="field">
            <span class="lk strong">{$t("setup.ay")}</span>
            <input class="switch" type="checkbox" role="switch" checked={ayEnabled} disabled={running} onchange={(e) => onAyToggle((e.target as HTMLInputElement).checked)} />
          </label>
          {#if ayEnabled}
          <label class="field sub">
            <span class="lk">{$t("ay.baseAddr")}</span>
            <input class="mono" value={toHex(ayBase, 4)} disabled={running} onchange={hexInput(onAyBaseChange, ayBase)} maxlength="5" spellcheck="false" />
          </label>
            <label class="field sub">
              <span class="lk">{$t("ay.chipClock")}</span>
              <select value={ayChipClock} disabled={running} onchange={(e) => onAyChipClockChange(parseInt((e.target as HTMLSelectElement).value, 10))}>
                {#each chipClockPresets as clk}
                  <option value={clk}>{(clk / 1_000_000).toFixed(4)} MHz</option>
                {/each}
              </select>
            </label>
          {/if}
          <label class="field">
            <span class="lk strong">{$t("setup.speech")}</span>
            <input class="switch" type="checkbox" role="switch" checked={speechEnabled} disabled={running} onchange={(e) => onSpeechToggle((e.target as HTMLInputElement).checked)} />
          </label>
          {#if speechEnabled}
          <label class="field sub">
            <span class="lk">{$t("speech.baseAddr")}</span>
            <input class="mono" value={toHex(speechBase, 4)} disabled={running} onchange={hexInput(onSpeechBaseChange, speechBase)} maxlength="5" spellcheck="false" />
          </label>
          {/if}
          <label class="field">
            <span class="lk strong">{$t("setup.vdp")}</span>
            <input class="switch" type="checkbox" role="switch" checked={vdpEnabled} disabled={running} onchange={(e) => onVdpToggle((e.target as HTMLInputElement).checked)} />
          </label>
          {#if vdpEnabled}
          <label class="field sub">
            <span class="lk">{$t("setup.vdpBase")}</span>
            <input class="mono" value={toHex(vdpBase, 4)} disabled={running} onchange={hexInput(onVdpBaseChange, vdpBase)} maxlength="5" spellcheck="false" />
          </label>
          {/if}
        </div>
      </Popover>
    </div>

    <div class="menu-wrap">
      <Popover label={$t("panels.toggle")} buttonLabel={$t("menu.view")} icon="view" kind="panel">
        {#each viewGroups as group}
          <div class="menu-label">{group.label}</div>
          {#each group.panels as p (p.id)}
            <label class="menu-item check" class:disabled={p.missing} title={p.missing}>
              <input type="checkbox" checked={$layout.visible[p.id] && !p.missing} disabled={!!p.missing} onchange={() => togglePanel(p.id)} />
              <Icon name={p.icon} size={13} />
              <span>{p.label}</span>
            </label>
          {/each}
        {/each}
        <div class="menu-sep"></div>
        <button class="menu-item" onclick={onResetLayout}>
          <Icon name="reset" size={13} /> {$t("layout.reset")}
        </button>
      </Popover>
    </div>

    <div class="menu-wrap">
      <Popover label={$t("menu.help")} buttonLabel={$t("menu.help")} icon="help" active={updateAvailable}>
        <button class="menu-item" onclick={onCheckUpdates} disabled={busy}>
          <Icon name="external" size={13} /> {$t("update.check")}
          {#if updateAvailable}
            <span class="badge">!</span>
          {/if}
        </button>
        <button class="menu-item" onclick={onOpenShortcuts}>
          <Icon name="keyboard" size={13} /> {$t("shortcuts.open")}
        </button>
        {#if appVersion}
          <div class="menu-sep"></div>
          <div class="menu-meta mono">{$t("update.versionLabel")} {appVersion}</div>
        {/if}
      </Popover>
    </div>
  </div>

  <div class="spacer"></div>

  <div class="trailing">
    {#if videoAvailable}
      <button class="hdr-btn" class:active={videoActive} onclick={onToggleVideo} aria-pressed={videoActive} title={`${$t("shortcuts.videoToggle")} (V)`} aria-label={$t("shortcuts.videoToggle")}>
        <Icon name="video" size={15} />
      </button>
    {/if}
    <button class="hdr-btn" onclick={onOpenShortcuts} title={`${$t("shortcuts.open")} (?)`} aria-label={$t("shortcuts.open")}>
      <Icon name="keyboard" size={15} />
    </button>
    <button class="hdr-btn" onclick={onCycleTheme} title={`${$t("shortcuts.theme")} (T) · ${themeLabel}`} aria-label={`${$t("shortcuts.theme")}: ${themeLabel}`}>
      <Icon name="theme" size={15} />
    </button>
    <button class="hdr-btn locale" onclick={onToggleLocale} title={`${$t("shortcuts.locale")} (L)`} aria-label={$t("shortcuts.locale")}>{localeLabel}</button>
  </div>
</header>

<style>
  .app-header {
    position: relative;
    display: flex;
    align-items: center;
    gap: 10px;
    height: var(--header-h);
    padding: 0 12px;
    background: var(--bg-1);
    border: 1px solid var(--border);
    border-radius: var(--radius);
    box-shadow: var(--shadow);
    flex-shrink: 0;
    z-index: 100;
  }

  .brand {
    display: flex;
    align-items: center;
    gap: 9px;
    flex-shrink: 0;
  }

  .logo {
    display: block;
    flex-shrink: 0;
  }

  .brand-title {
    font-weight: 600;
    font-size: 13px;
    color: var(--text);
    white-space: nowrap;
  }

  .sep {
    width: 1px;
    height: 22px;
    background: var(--border);
    flex-shrink: 0;
  }

  .transport,
  .interrupts,
  .menus,
  .trailing {
    display: flex;
    align-items: center;
    gap: 4px;
    flex-shrink: 0;
  }

  .interrupts button {
    padding: 5px 8px;
    font-size: 11px;
    font-weight: 600;
    letter-spacing: 0.04em;
  }

  .transport button {
    gap: 6px;
  }

  .menus {
    gap: 2px;
  }

  .menu-wrap {
    position: relative;
    display: inline-flex;
  }

  .spacer {
    flex: 1;
    min-width: 0;
  }

  .trailing {
    gap: 2px;
  }

  .locale {
    font-size: 11px;
    font-weight: 700;
    min-width: 30px;
    letter-spacing: 0.04em;
  }

  .menu-item.check {
    cursor: pointer;
    user-select: none;
  }

  .menu-item.check.disabled {
    opacity: 0.4;
    cursor: not-allowed;
  }

  .menu-item.check {
    padding-top: 5px;
    padding-bottom: 5px;
  }

  .setup {
    width: 300px;
    /* 100%: leave room for the menu's own scroll bar in low windows. */
    max-width: min(100%, calc(100vw - 48px));
  }

  .setup .field {
    min-height: 32px;
    padding: 3px 10px;
  }

  .setup .field.sub {
    padding-left: 22px;
  }

  .setup .lk.strong {
    color: var(--text);
  }

  .apply {
    display: flex;
    align-items: center;
    justify-content: center;
    gap: 6px;
    width: calc(100% - 20px);
    margin: 6px 10px 4px;
  }

  .hint {
    margin: 0;
    padding: 0 10px 6px;
    font-size: 11px;
    line-height: 1.4;
    color: var(--text-faint);
  }

  .notice {
    margin: 2px 4px 6px;
    padding: 7px 10px;
    border-radius: var(--radius-sm);
    border: 1px solid color-mix(in srgb, var(--amber) 40%, transparent);
    background: color-mix(in srgb, var(--amber) 12%, transparent);
    color: var(--text);
    font-size: 11.5px;
    line-height: 1.35;
  }

  .badge {
    margin-left: auto;
    min-width: 16px;
    height: 16px;
    padding: 0 4px;
    border-radius: 99px;
    background: var(--accent);
    color: var(--on-accent, #0a0e12);
    font-size: 10px;
    font-weight: 700;
    line-height: 16px;
    text-align: center;
  }

  .menu-meta {
    padding: 6px 10px 4px;
    font-size: 11px;
    color: var(--text-faint);
  }

  @media (max-width: 1240px) {
    .transport .lbl {
      display: none;
    }
  }

  @media (max-width: 880px) {
    .brand-title {
      display: none;
    }
    .interrupts {
      display: none;
    }
    .sep {
      display: none;
    }
  }

  @media (max-width: 720px) {
    .menus :global(.popover-trigger .lbl) {
      display: none;
    }
    .menus :global(.popover-trigger) {
      padding: 0 7px;
    }
  }

  @media (max-width: 520px) {
    .app-header {
      gap: 6px;
      padding: 0 8px;
    }
  }

  @media (max-width: 400px) {
    .app-header {
      gap: 4px;
      padding: 0 6px;
    }
    .locale {
      display: none;
    }
  }
</style>
