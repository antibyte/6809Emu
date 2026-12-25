<script lang="ts">
  import { onMount, tick } from "svelte";
  import { get } from "svelte/store";
  import RegisterPanel from "./lib/components/RegisterPanel.svelte";
  import BreakpointList from "./lib/components/BreakpointList.svelte";
  import WatchpointList from "./lib/components/WatchpointList.svelte";
  import DisasmPanel from "./lib/components/DisasmPanel.svelte";
  import AsmEditor from "./lib/components/AsmEditor.svelte";
  import MemoryView from "./lib/components/MemoryView.svelte";
  import TraceLog from "./lib/components/TraceLog.svelte";
  import Toast from "./lib/components/Toast.svelte";
  import OnboardingBanner from "./lib/components/OnboardingBanner.svelte";
  import TabBar from "./lib/components/TabBar.svelte";
  import IoPanel from "./lib/components/IoPanel.svelte";
  import PiaPanel from "./lib/components/PiaPanel.svelte";
  import AyPanel from "./lib/components/AyPanel.svelte";
  import SpeechPanel from "./lib/components/SpeechPanel.svelte";
  import PeripheralsPanel from "./lib/components/PeripheralsPanel.svelte";
  import VideoModal from "./lib/components/VideoModal.svelte";
  import VideoPanel from "./lib/components/VideoPanel.svelte";
  import TerminalPanel from "./lib/components/TerminalPanel.svelte";
  import Splitter from "./lib/components/Splitter.svelte";
  import AppHeader from "./lib/components/AppHeader.svelte";
  import StatusBar from "./lib/components/StatusBar.svelte";
  import ShortcutsOverlay from "./lib/components/ShortcutsOverlay.svelte";
  import EpromDialog from "./lib/components/EpromDialog.svelte";
  import UpdateDialog from "./lib/components/UpdateDialog.svelte";
  import ConfirmDialog from "./lib/components/ConfirmDialog.svelte";
  import { t, locale, toggleLocale } from "./lib/i18n";
  import { theme, cycleTheme } from "./lib/theme";
  import { showToast } from "./lib/toast";
  import { disks, refreshDisks, setDiskController, startDiskSystem, type DiskSystem } from "./lib/disks";
  import { confirmLoss, guardWindowClose } from "./lib/unsaved";
  import { registerShortcuts } from "./lib/shortcuts";
  import {
    checkForUpdates,
    downloadAndInstall,
    getAppVersion,
    skipVersion,
    type UpdateOffer,
  } from "./lib/updater";
  import {
    layout,
    togglePanel,
    setPanel,
    toggleCollapsed,
    patchSizes,
    redistribute,
    getLayout,
    defaultLayoutState,
    type PanelId,
    type SidebarSection,
  } from "./lib/layout";
  import type { AciaConfig, AciaTerminalState, AyConfig, AyState, CpuState, CpuVariant, DisasmLine, MachineInfo, MachineKind, MachineState, PiaConfig, PiaState, SpeechConfig, SpeechState, TraceEntry, VdpConfig, VdpFrame, VideoFrame, VideoSource } from "./lib/types";
  import * as api from "./lib/api";

  let cpu = $state<CpuState | null>(null);
  let running = $state(false);
  let disasmLines = $state<DisasmLine[]>([]);
  let memoryAddr = $state(0x0100);
  let memoryBytes = $state<number[]>([]);
  let trace = $state<TraceEntry[]>([]);
  let breakpoints = $state(new Set<number>());
  let watchpoints = $state(new Set<number>());
  let breakpointTexts = $state(new Map<number, string>());
  // Maps a 1-based source line number to the address emitted by that line,
  // populated after each successful assemble. Lets the user set breakpoints
  // directly in the source editor.
  let sourceLineMap = $state(new Map<number, number>());
  const STARTUP_SOURCE = `        ORG $0100
start   LDA  #$42
        NOP
        BRA  start
        END`;
  let asmSource = $state(STARTUP_SOURCE);
  // The text as it was loaded or last saved with a session.
  let savedSource = STARTUP_SOURCE;
  const sourceUnsaved = () => asmSource !== savedSource && asmSource.trim() !== "";
  let asmErrors = $state<{ line: number; message: string }[]>([]);
  // Editing the source invalidates the line->address mapping; clear it so stale
  // addresses can't be toggled until the next successful assemble repopulates it.
  $effect(() => {
    asmSource;
    sourceLineMap = new Map();
  });
  let loadAddr = $state(0x0100);
  let resetPc = $state(0x0100);
  let appliedLoadAddr = $state(0x0100);
  let appliedResetPc = $state(0x0100);
  let memoryFollowPc = $state(
    typeof localStorage !== "undefined" &&
      localStorage.getItem("memoryFollowPc") === "true"
  );
  let traceMaxDisplay = $state(
    (() => {
      const raw = typeof localStorage !== "undefined" ? localStorage.getItem("traceMaxDisplay") : null;
      const n = parseInt(raw ?? "50", 10);
      return Number.isFinite(n) && n > 0 ? n : 50;
    })()
  );
  let runSpeedIndex = $state(
    (() => {
      const raw = typeof localStorage !== "undefined" ? localStorage.getItem("runSpeedIndex") : null;
      const n = parseInt(raw ?? "0", 10);
      return Number.isFinite(n) && n >= 0 ? n : 0;
    })()
  );
  let configDirty = $derived(
    loadAddr !== appliedLoadAddr || resetPc !== appliedResetPc
  );
  let breakpointEntries = $derived(
    [...breakpoints]
      .sort((a, b) => a - b)
      .map((address) => ({
        address,
        text: breakpointTexts.get(address) ?? "",
      }))
  );
  // Inverted view of sourceLineMap: address -> source line. Rebuilt whenever the
  // source mapping changes so the editor gutter can highlight active breakpoints.
  let addrToLine = $derived(
    new Map<number, number>([...sourceLineMap].map(([l, a]) => [a, l]))
  );
  let breakpointLines = $derived(
    new Set([...breakpoints].map((a) => addrToLine.get(a)).filter((l): l is number => l !== undefined))
  );
  let traceId = 0;
  let tickRaf = 0;
  let pendingTick: api.TickPayload | null = null;
  let disasmFocus = $state.raw<{ addr: number } | null>(null);
  let disasmRefreshing = false;
  let busyCount = $state(0);
  let busy = $derived(busyCount > 0);
  let assembling = $state(false);
  let lastTrap = $state<string | null>(null);
  let compactLayout = $state(false);
  let activeMainTab = $state("disasm");
  let activeBottomTab = $state("memory");
  let showShortcuts = $state(false);
  let showEpromDialog = $state(false);
  let showVideoModal = $state(false);
  let appVersion = $state("");
  let updateOffer = $state<UpdateOffer | null>(null);
  let showUpdateDialog = $state(false);
  let updateInstalling = $state(false);
  let updateProgress = $state<number | null>(null);
  let updateChecking = $state(false);

  const LAYOUT_LIMITS = {
    mainMinPx: 300,
    bottomMinPx: 200,
    sidebarMinPx: 240,
    sidebarMaxPx: 460,
    disasmMinPx: 280,
    asmMinPx: 280,
    videoMinPx: 240,
    videoMaxPx: 640,
  } as const;

  function splitterPx(): number {
    if (typeof document === "undefined") return 10;
    return parseInt(getComputedStyle(document.documentElement).getPropertyValue("--splitter-w")) || 10;
  }

  function clamp(value: number, min: number, max: number): number {
    return Math.min(max, Math.max(min, value));
  }

  type ResizeOp =
    | { kind: "main-bottom" }
    | { kind: "sidebar-main" }
    | { kind: "disasm-asm" }
    | { kind: "center-video" }
    | { kind: "group"; group: "bottom" | "sidebarRows"; a: string; b: string; axis: "x" | "y" };

  let activeResize = $state<ResizeOp | null>(null);
  let lastPointer = $state({ x: 0, y: 0 });
  let contentSplit: HTMLDivElement | undefined = $state();
  let workspaceSplit: HTMLElement | undefined = $state();
  let mainColumns: HTMLDivElement | undefined = $state();
  let bottomPanelsEl: HTMLDivElement | undefined = $state();
  let sidebarEl: HTMLElement | undefined = $state();

  let layoutStyle = $derived(
    `--main-pct: ${$layout.sizes.mainPct}%; --sidebar-px: ${$layout.sizes.sidebarPx}px; --disasm-pct: ${$layout.sizes.disasmPct}%; --video-px: ${$layout.sizes.videoPx}px;`
  );

  let machineProfiles = $state<MachineInfo[]>([]);
  let machineState = $state<MachineState>({
    kind: "bare",
    io_registers: [],
    acia: { enabled: false, base_addr: 0xffa0, baud: 9600, e_clock_hz: 1_000_000, motorola: false },
    pia: null,
    ay: { enabled: false, base_addr: 0xff40, chip_clock_hz: 1_000_000 },
    speech: { enabled: false, base_addr: 0xff50, xtal_hz: 3_120_000, cts_enabled: true },
    vdp: { enabled: false, base_addr: 0xff70 },
  });
  let aciaEnabled = $state(false);
  let videoFrame = $state<VideoFrame | null>(null);
  /** Picture of the TMS9918A while it is plugged in. */
  let vdpFrame = $state<VdpFrame | null>(null);
  let wantedSource = $state<VideoSource>("vdg");
  let aciaTerminal = $state<AciaTerminalState | null>(null);
  let piaState = $state<PiaState | null>(null);
  let ayState = $state<AyState | null>(null);
  /** Mute button of the AY and speech panels: silences the whole machine. */
  let ayMuted = $state(false);
  let speechState = $state<SpeechState | null>(null);
  let machineChanging = $state(false);

  // Web Audio playback state for AY-3-8910 output.
  let audioCtx: AudioContext | null = null;
  let audioFilter: BiquadFilterNode | null = null;
  let nextStartTime = 0;
  /** Schedule ahead of the playhead so IPC jitter does not underrun. */
  const AUDIO_LEAD_S = 0.18;
  const AUDIO_MAX_LEAD_S = 0.45;

  function decodeAyAudioB64(b64: string): Float32Array {
    const bin = atob(b64);
    const bytes = new Uint8Array(bin.length);
    for (let i = 0; i < bin.length; i++) bytes[i] = bin.charCodeAt(i);
    const out = new Float32Array(bytes.byteLength >> 2);
    const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
    for (let i = 0; i < out.length; i++) {
      out[i] = view.getFloat32(i * 4, true);
    }
    return out;
  }

  function resetAyPlayback() {
    nextStartTime = 0;
    // Drop already-scheduled AY buffers so they cannot overlap a new
    // speech utterance (that overlap is heard as broadband hiss).
    if (audioCtx && audioFilter) {
      audioFilter.disconnect();
      audioFilter = audioCtx.createBiquadFilter();
      audioFilter.type = "lowpass";
      audioFilter.frequency.value = 12_000;
      audioFilter.Q.value = 0.7;
      audioFilter.connect(audioCtx.destination);
    }
  }

  function ensureAudioCtx(): AudioContext | null {
    if (typeof window === "undefined") return null;
    if (!audioCtx) {
      try {
        audioCtx = new AudioContext({ sampleRate: 44100 });
        // Soft low-pass: hard AY square waves alias into whistling without it.
        audioFilter = audioCtx.createBiquadFilter();
        audioFilter.type = "lowpass";
        audioFilter.frequency.value = 12_000;
        audioFilter.Q.value = 0.7;
        audioFilter.connect(audioCtx.destination);
        nextStartTime = audioCtx.currentTime + AUDIO_LEAD_S;
      } catch {
        audioCtx = null;
        audioFilter = null;
      }
    }
    return audioCtx;
  }

  function playAyAudioChunk(samples: Float32Array | number[]) {
    // Without these chips there is no mute button to get the sound back.
    if ((ayMuted && (ayEnabled || speechEnabled)) || samples.length === 0) return;
    const ctx = ensureAudioCtx();
    if (!ctx || !audioFilter) return;
    if (ctx.state === "suspended") {
      void ctx.resume();
    }
    const rate = 44100;
    let pcm: Float32Array;
    if (samples instanceof Float32Array) {
      pcm = samples;
    } else {
      pcm = new Float32Array(samples.length);
      for (let i = 0; i < samples.length; i++) {
        const s = samples[i];
        pcm[i] = Number.isFinite(s) ? s : 0;
      }
    }
    const now = ctx.currentTime;
    let start = nextStartTime;
    if (start <= 0) {
      start = now + AUDIO_LEAD_S;
    } else if (start < now) {
      // Underrun: rebuild the lead instead of scheduling at "now" (which would
      // leave a gap before every following chunk and crackle continuously).
      start = now + AUDIO_LEAD_S;
    } else if (start - now > AUDIO_MAX_LEAD_S && pcm.length > 1) {
      const skip = Math.min(
        pcm.length - 1,
        Math.floor((start - now - AUDIO_LEAD_S) * rate)
      );
      if (skip > 0) pcm = pcm.subarray(skip);
    }
    const buf = ctx.createBuffer(1, pcm.length, rate);
    buf.getChannelData(0).set(pcm);
    const src = ctx.createBufferSource();
    src.buffer = buf;
    src.connect(audioFilter);
    src.start(start);
    nextStartTime = start + pcm.length / rate;
  }

  // ---- Derived panel visibility / stacks ----

  /** CoCo 2 or Dragon 32: with a screen, a keyboard and drives. */
  let hasBoard = $derived(machineState.kind === "coco2" || machineState.kind === "dragon32");
  let vdpEnabled = $derived(machineState.vdp?.enabled ?? false);
  let hasVideo = $derived(hasBoard || vdpEnabled);
  let videoSource = $derived<VideoSource>(!vdpFrame ? "vdg" : hasBoard ? wantedSource : "vdp");

  /** Smallest useful height (px) of a panel that shares the free space. */
  const SIDEBAR_MIN: Record<SidebarSection, number> = {
    registers: 0,
    io: 112,
    breakpoints: 90,
    watchpoints: 90,
    pia: 220,
    ay: 220,
    speech: 220,
    peripherals: 220,
  };

  type SidebarItem = {
    id: SidebarSection;
    share: number;
    collapsed: boolean;
    /** As tall as its content: the register block and lists without entries. */
    auto: boolean;
    /** Nearest panel above that shares the free space (partner of the splitter). */
    above: SidebarSection | null;
  };

  let sidebarItems = $derived.by(() => {
    const visible = $layout.visible;
    const auto: Partial<Record<SidebarSection, boolean>> = {
      registers: true,
      io: machineState.io_registers.length === 0,
      breakpoints: breakpoints.size === 0,
      watchpoints: watchpoints.size === 0,
    };
    const shown: Record<SidebarSection, boolean> = {
      registers: visible.registers,
      io: visible.io,
      breakpoints: visible.breakpoints,
      watchpoints: visible.watchpoints,
      pia: visible.pia && piaEnabled,
      ay: visible.ay && ayEnabled,
      speech: visible.speech && speechEnabled,
      peripherals: visible.peripherals && hasBoard,
    };
    const items: SidebarItem[] = [];
    let above: SidebarSection | null = null;
    for (const id of Object.keys(shown) as SidebarSection[]) {
      if (!shown[id]) continue;
      const item: SidebarItem = {
        id,
        share: $layout.sizes.sidebarRows[id],
        collapsed: $layout.collapsed[id],
        auto: auto[id] ?? false,
        above: null,
      };
      if (!item.collapsed && !item.auto) {
        item.above = above;
        above = id;
      }
      items.push(item);
    }
    return items;
  });
  /** With no sharing panel left, the last open one takes the free space. */
  let sidebarFiller = $derived(
    sidebarItems.some((x) => !x.collapsed && !x.auto)
      ? null
      : (sidebarItems.filter((x) => !x.collapsed).at(-1)?.id ?? null),
  );

  // A panel that was just switched on may sit below the fold of the sidebar.
  let sidebarSeen: Set<SidebarSection> | null = null;
  $effect(() => {
    const ids = sidebarItems.map((x) => x.id);
    const added = sidebarSeen ? ids.find((id) => !sidebarSeen!.has(id)) : undefined;
    sidebarSeen = new Set(ids);
    if (added) {
      void tick().then(() =>
        sidebarEl?.querySelector(`[data-panel="${added}"]`)?.scrollIntoView({ block: "nearest" }),
      );
    }
  });

  function sidebarStyle(item: SidebarItem): string {
    if (item.collapsed) return "flex: 0 0 auto";
    if (item.auto) return item.id === sidebarFiller ? "flex: 1 0 auto" : "flex: 0 0 auto";
    return `flex: ${item.share} 1 0; min-height: ${SIDEBAR_MIN[item.id]}px`;
  }
  let sidebarVisible = $derived(sidebarItems.length > 0);

  let bottomItems = $derived.by(() => {
    const items: { id: "memory" | "trace" | "terminal"; share: number }[] = [];
    if ($layout.visible.memory) items.push({ id: "memory", share: $layout.sizes.bottom.memory });
    if ($layout.visible.trace) items.push({ id: "trace", share: $layout.sizes.bottom.trace });
    if ($layout.visible.terminal && aciaEnabled) items.push({ id: "terminal", share: $layout.sizes.bottom.terminal });
    return items;
  });
  let bottomVisible = $derived(bottomItems.length > 0);

  let videoDockedVisible = $derived(
    $layout.visible.video && $layout.videoDocked && hasVideo
  );

  let disasmVisible = $derived($layout.visible.disasm);
  let asmVisible = $derived($layout.visible.asm);

  // ---- Compact tabs (filtered by visibility) ----

  const mainTabs = $derived(
    [
      { id: "disasm", label: $t("disasm.title"), show: $layout.visible.disasm },
      { id: "asm", label: $t("asm.title"), show: $layout.visible.asm },
      { id: "video", label: $t("machine.videoTitle"), show: videoDockedVisible },
      { id: "registers", label: $t("registers.title"), show: $layout.visible.registers },
      { id: "io", label: $t("machine.ioTitle"), show: $layout.visible.io },
      { id: "pia", label: $t("pia.title"), show: $layout.visible.pia && (machineState.pia?.enabled ?? false) },
      { id: "ay", label: $t("ay.title"), show: $layout.visible.ay && ayState !== null },
      { id: "speech", label: $t("speech.title"), show: $layout.visible.speech && speechState !== null },
      { id: "peripherals", label: $t("peripherals.title"), show: $layout.visible.peripherals && hasBoard },
    ].filter((x) => x.show)
  );

  const bottomTabs = $derived(
    [
      { id: "memory", label: $t("memory.title"), show: $layout.visible.memory },
      { id: "trace", label: $t("trace.title"), show: $layout.visible.trace },
      { id: "terminal", label: $t("acia.title"), show: $layout.visible.terminal && aciaEnabled },
      { id: "breakpoints", label: $t("breakpoints.title"), show: $layout.visible.breakpoints },
      { id: "watchpoints", label: $t("watchpoints.title"), show: $layout.visible.watchpoints },
    ].filter((x) => x.show)
  );

  $effect(() => {
    if (compactLayout && !mainTabs.some((x) => x.id === activeMainTab)) {
      activeMainTab = mainTabs[0]?.id ?? "disasm";
    }
  });
  $effect(() => {
    if (compactLayout && !bottomTabs.some((x) => x.id === activeBottomTab)) {
      activeBottomTab = bottomTabs[0]?.id ?? "memory";
    }
  });

  function translate(key: string) {
    return get(t)(key);
  }

  async function withBusy<T>(fn: () => Promise<T>): Promise<T> {
    busyCount++;
    try {
      return await fn();
    } finally {
      busyCount--;
    }
  }

  function syncBreakpointTextsFromDisasm() {
    const next = new Map(breakpointTexts);
    for (const line of disasmLines) {
      if (breakpoints.has(line.address)) {
        next.set(line.address, line.text);
      }
    }
    breakpointTexts = next;
  }

  async function fetchBreakpointText(addr: number) {
    const lines = await api.disassembleRange(addr, 16);
    if (lines[0]) {
      const next = new Map(breakpointTexts);
      next.set(addr, lines[0].text);
      breakpointTexts = next;
    }
  }

  async function syncBreakpointsFromBackend() {
    const bps = await api.getBreakpoints();
    breakpoints = new Set(bps);
    for (const addr of bps) {
      if (!breakpointTexts.has(addr)) {
        await fetchBreakpointText(addr);
      }
    }
    watchpoints = new Set(await api.getWatchpoints());
  }

  async function refreshMachineState() {
    machineState = await api.getMachineState();
    aciaEnabled = machineState.acia.enabled;
    videoFrame = await api.getVideoFrame();
    showVdpFrame(await api.getVdpFrame());
    await refreshDisks();
    if (aciaEnabled) {
      aciaTerminal = await api.getAciaTerminal();
    } else {
      aciaTerminal = null;
    }
    if (machineState.ay?.enabled) {
      await refreshAyState();
    } else {
      ayState = null;
    }
    if (machineState.speech?.enabled) {
      await refreshSpeechState();
    } else {
      speechState = null;
    }
  }

  /** The video panel follows a program that switches the picture of the VDP on or off. */
  function showVdpFrame(frame: VdpFrame | null) {
    const on = frame?.display_on ?? false;
    if (on !== (vdpFrame?.display_on ?? false)) wantedSource = on ? "vdp" : "vdg";
    vdpFrame = frame;
  }

  async function handleVdpConfigChange(patch: Partial<VdpConfig>) {
    machineState = await api.setVdpConfig({ ...machineState.vdp, ...patch });
    showVdpFrame(await api.getVdpFrame());
    if (patch.enabled !== undefined && !hasBoard) {
      // On a machine without its own screen this is the only picture.
      setPanel("video", patch.enabled);
      if (!patch.enabled) showVideoModal = false;
    }
  }

  async function handleAciaConfigChange(patch: Partial<AciaConfig>) {
    const next: AciaConfig = { ...machineState.acia, ...patch };
    if (patch.enabled !== undefined) {
      aciaEnabled = patch.enabled;
    }
    const dto = await api.setAciaConfig(next);
    machineState = { ...dto, acia: next };
    if (!aciaEnabled) {
      aciaTerminal = null;
      if (compactLayout && activeBottomTab === "terminal") {
        activeBottomTab = "memory";
      }
    } else {
      aciaTerminal = await api.getAciaTerminal();
    }
  }

  let aciaSendChain = Promise.resolve();

  async function handleAciaSend(text: string) {
    const payload = text.replace(/\n/g, "\r");
    if (!payload) return;
    aciaSendChain = aciaSendChain.then(() => flushAciaSend(payload)).catch(() => {});
    await aciaSendChain;
  }

  async function flushAciaSend(payload: string) {
    const steps = machineState.kind === "ms_basic"
      ? (payload.includes("\r") ? 400_000 : 80_000)
      : 20_000;
    if (running) {
      await api.aciaSendInput(payload);
      return;
    }
    try {
      aciaTerminal = await api.aciaSendAndRun(payload, steps);
      cpu = await api.getCpuState();
    } catch {
      await api.aciaSendInput(payload);
      aciaTerminal = await api.getAciaTerminal();
    }
  }

  async function handleAciaClear() {
    aciaTerminal = await api.clearAciaTerminal();
  }

  // ---- PIA handlers ----

  let piaEnabled = $derived(machineState.pia?.enabled ?? false);

  async function refreshPiaState() {
    piaState = await api.getPiaState();
  }

  async function handlePiaConfigChange(patch: Partial<PiaConfig>) {
    const base: PiaConfig = machineState.pia ?? { enabled: false, base_addr: 0xFF10 };
    const next: PiaConfig = { ...base, ...patch };
    const dto = await api.setPiaConfig(next);
    machineState = { ...dto };
    if (next.enabled) {
      await refreshPiaState();
      setPanel("pia", true);
    } else {
      piaState = null;
      if (compactLayout && activeMainTab === "pia") {
        activeMainTab = "disasm";
      }
    }
  }

  async function handlePiaInputToggle(port: "a" | "b", bit: number, on: boolean) {
    piaState = await api.setPiaInput(port, bit, on);
  }

  async function maybeRefreshPiaOnTick() {
    if (!piaEnabled) return;
    piaState = await api.getPiaState();
  }

  // ---- AY-3-8910 handlers ----

  let ayEnabled = $derived(machineState.ay?.enabled ?? false);

  async function refreshAyState() {
    ayState = await api.getAyState();
  }

  async function handleAyConfigChange(patch: Partial<AyConfig>) {
    const base: AyConfig = machineState.ay ?? { enabled: false, base_addr: 0xFF40, chip_clock_hz: 1_000_000 };
    const next: AyConfig = { ...base, ...patch };
    const dto = await api.setAyConfig(next);
    machineState = dto;
    if (next.enabled) {
      await refreshAyState();
      setPanel("ay", true);
    } else {
      ayState = null;
      resetAyPlayback();
      if (!speechEnabled && audioCtx && audioCtx.state !== "suspended") {
        void audioCtx.suspend();
      }
      if (compactLayout && activeMainTab === "ay") {
        activeMainTab = "disasm";
      }
    }
  }

  async function maybeRefreshAyOnTick() {
    if (!ayEnabled) return;
    ayState = await api.getAyState();
  }

  function handleAyToggleMute() {
    ayMuted = !ayMuted;
    if (ayMuted && audioCtx && audioCtx.state !== "suspended") {
      void audioCtx.suspend();
    } else if (!ayMuted && audioCtx && audioCtx.state === "suspended") {
      void audioCtx.resume();
    }
  }

  let speechEnabled = $derived(machineState.speech?.enabled ?? false);

  async function refreshSpeechState() {
    speechState = await api.getSpeechState();
  }

  async function handleSpeechConfigChange(patch: Partial<SpeechConfig>) {
    const base: SpeechConfig = machineState.speech ?? {
      enabled: false,
      base_addr: 0xFF50,
      xtal_hz: 3_120_000,
      cts_enabled: true,
    };
    const next: SpeechConfig = { ...base, ...patch };
    const dto = await api.setSpeechConfig(next);
    machineState = dto;
    if (next.enabled) {
      resetAyPlayback();
      await refreshSpeechState();
      setPanel("speech", true);
    } else {
      speechState = null;
      if (!ayEnabled && audioCtx && audioCtx.state !== "suspended") {
        void audioCtx.suspend();
      }
      if (compactLayout && activeMainTab === "speech") {
        activeMainTab = "disasm";
      }
    }
  }

  async function maybeRefreshSpeechOnTick() {
    if (!speechEnabled) return;
    speechState = await api.getSpeechState();
  }

  async function handleSpeechSay(text: string) {
    const b64 = await api.speechSay(text);
    await refreshSpeechState();
    if (b64) {
      resetAyPlayback();
      playAyAudioChunk(decodeAyAudioB64(b64));
    }
  }

  async function handleSpeechGreeting(on: boolean) {
    speechState = await api.setSpeechGreeting(on);
  }

  /** Cartridge insert/eject cold-starts the machine in the backend. */
  async function handlePeripheralReset() {
    running = false;
    await refresh();
  }

  async function handleDiskController(on: boolean) {
    await withBusy(async () => {
      try {
        await setDiskController(on);
        await refresh();
      } catch {
        showToast(translate("disks.controllerFailed"), "error");
      }
    });
  }

  /** CoCo 2 with the built-in disks of an operating system, from any machine, in one go. */
  async function handleStartDiskSystem(system: DiskSystem) {
    const otherMachine = machineState.kind !== "coco2";
    // TaskDOS replaces drive 0 only; its other disks go into drives that are empty.
    const drives = otherMachine || system === "os9" ? "all" : 0;
    if (!(await confirmLoss({ disks: drives, recording: otherMachine }))) return;
    if (otherMachine && !(await handleMachineChange("coco2", true))) return;
    try {
      await startDiskSystem(system);
    } catch {
      showToast(translate(`disks.${system}Failed`), "error");
      return;
    }
    setPanel("video", true);
    if (compactLayout) activeMainTab = "video";
    await refresh();
    await handleRun();
    showToast(translate(`disks.${system}Started`), "info", 8000);
    await tick();
    document.querySelector<HTMLElement>(".crt-body")?.focus();
  }

  async function refresh() {
    cpu = await api.getCpuState();
    await refreshDisasm();
    await refreshMemory();
    trace = (await api.getTrace()).map((s) => ({ ...s, id: ++traceId })).slice(-traceMaxDisplay);
    await syncBreakpointsFromBackend();
    await refreshMachineState();
    await refreshPiaState();
    await refreshAyState();
    await refreshSpeechState();
  }

  /** Bytes decoded in front of the address as context, and length of the window. */
  const DISASM_CONTEXT = 12;
  const DISASM_WINDOW = 96;

  /**
   * Disassembles a window that contains `addr` as the start of an instruction. Decoding from an
   * arbitrary address can step over `addr`, so start addresses are tried until one lands on it.
   */
  async function disassembleAround(addr: number): Promise<DisasmLine[]> {
    const decode = (start: number) =>
      api.disassembleRange(start, Math.min(DISASM_WINDOW, 0x10000 - start));
    for (let back = Math.min(DISASM_CONTEXT, addr); back > 0; back--) {
      const lines = await decode(addr - back);
      const at = lines.findIndex((line) => line.address === addr);
      if (at < 0) continue;
      // Zeroed memory in front of a program is not code.
      const blank = lines.slice(0, at).every((line) => line.bytes.every((byte) => byte === 0));
      return blank ? lines.slice(at) : lines;
    }
    return decode(addr);
  }

  async function showDisasm(addr: number) {
    disasmLines = await disassembleAround(addr);
    syncBreakpointTextsFromDisasm();
  }

  async function refreshDisasm() {
    if (cpu) await showDisasm(cpu.pc);
  }

  function pcInDisasmRange(pc: number) {
    return disasmLines.some((line) => line.address === pc);
  }

  /** Bring the current PC back into view after looking elsewhere. */
  async function handleShowPc() {
    if (!cpu) return;
    const { pc } = cpu;
    if (!pcInDisasmRange(pc)) await showDisasm(pc);
    disasmFocus = { addr: pc };
  }

  function applyTick(payload: api.TickPayload) {
    cpu = payload.cpu;
    lastTrap = payload.step.trap;
    if (payload.step.trap || payload.cpu.halted) {
      running = false;
    }
    if (payload.acia) {
      aciaTerminal = payload.acia;
    }
    if (payload.video !== undefined) {
      videoFrame = payload.video;
    }
    if (payload.vdp !== undefined) {
      showVdpFrame(payload.vdp);
    }
    trace = [
      ...trace.slice(-(traceMaxDisplay - 1)),
      { ...payload.step, id: ++traceId },
    ];
    // Audio is scheduled immediately in the event listener — never coalesce
    // it through rAF (dropped chunks = choppy tone).
  }

  function trapLabel(trap: string | null): string | null {
    if (!trap) return null;
    const map: Record<string, string> = {
      Breakpoint: "status.trapBreakpoint",
      Watchpoint: "status.trapWatchpoint",
      Halted: "status.trapHalted",
      IllegalOpcode: "status.trapIllegal",
      Swi: "status.trapSwi",
      DivideByZero: "status.trapDivZero",
    };
    const key = map[trap];
    return key ? translate(key) : trap;
  }

  async function maybeRefreshDisasmOnTick(pc: number) {
    if (pcInDisasmRange(pc) || disasmRefreshing) return;
    disasmRefreshing = true;
    try {
      await showDisasm(pc);
    } finally {
      disasmRefreshing = false;
    }
  }

  async function maybeFollowMemory(pc: number) {
    if (!memoryFollowPc) return;
    const aligned = pc & 0xfff0;
    if (memoryAddr !== aligned) {
      memoryAddr = aligned;
      await refreshMemory();
    }
  }

  // Memory and I/O values stay live while the program runs, a few times per second.
  const LIVE_VIEW_MS = 250;
  let liveViewAt = 0;
  let liveViewBusy = false;

  async function maybeRefreshViewsOnTick() {
    const now = performance.now();
    if (liveViewBusy || now - liveViewAt < LIVE_VIEW_MS) return;
    liveViewBusy = true;
    liveViewAt = now;
    try {
      if ($layout.visible.memory) await refreshMemory();
      if ($layout.visible.io && !$layout.collapsed.io && machineState.io_registers.length > 0) {
        const { kind, io_registers } = await api.getMachineState();
        if (kind === machineState.kind) machineState = { ...machineState, io_registers };
      }
    } catch {
      /* the next tick tries again */
    } finally {
      liveViewBusy = false;
    }
  }

  async function refreshMemory() {
    const chunk = await api.getMemory(memoryAddr, 256);
    memoryBytes = chunk.bytes;
  }

  async function handleApplyConfig() {
    await api.setLoadConfig(loadAddr, resetPc);
    appliedLoadAddr = loadAddr;
    appliedResetPc = resetPc;
  }

  async function ensureConfigApplied(): Promise<boolean> {
    if (!configDirty) return true;
    await handleApplyConfig();
    showToast(translate("config.unapplied"), "warning");
    return true;
  }

  async function handleReset() {
    await withBusy(async () => {
      await api.pauseEmulator();
      running = false;
      await api.resetEmulator();
      await api.clearTrace();
      trace = [];
      await refresh();
    });
  }

  async function handleStep() {
    await withBusy(async () => {
      await api.pauseEmulator();
      running = false;
      const step = await api.stepEmulator();
      lastTrap = step.trap;
      trace = [...trace, { ...step, id: ++traceId }];
      cpu = await api.getCpuState();
      if (!pcInDisasmRange(cpu.pc)) {
        await refreshDisasm();
      }
      await maybeFollowMemory(cpu.pc);
    });
  }

  async function handleRun() {
    if (running) return;
    running = true;
    lastTrap = null;
    try {
      await api.runEmulator();
    } catch {
      running = false;
    }
  }

  async function handlePause() {
    await api.pauseEmulator();
    running = false;
    await refreshDisasm();
  }

  async function handleImport() {
    await withBusy(async () => {
      try {
        await ensureConfigApplied();
        const result = await api.importBinary(
          loadAddr,
          translate("dialog.importTitle")
        );
        if (result) {
          cpu = result;
          await refresh();
          showToast(translate("toast.importSuccess"), "success");
        }
      } catch {
        showToast(translate("toast.importError"), "error");
      }
    });
  }

  async function handleExport() {
    await withBusy(async () => {
      try {
        const ok = await api.exportBinary(
          memoryAddr,
          256,
          translate("dialog.exportTitle")
        );
        if (ok) {
          showToast(translate("toast.exportSuccess"), "success");
        }
      } catch {
        showToast(translate("toast.exportError"), "error");
      }
    });
  }

  async function handleAssemble() {
    assembling = true;
    try {
      await ensureConfigApplied();
      const result = await api.assembleSource(asmSource, loadAddr, true);
      asmErrors = result.errors;
      if (result.errors.length === 0) {
        loadAddr = result.origin;
        appliedLoadAddr = result.origin;
        sourceLineMap = new Map(
          Object.entries(result.line_map ?? {}).map(([l, a]) => [Number(l), a])
        );
        if (aciaEnabled) {
          await api.resetEmulator();
          cpu = await api.getCpuState();
        }
        await refresh();
        showToast(translate("toast.assembleSuccess"), "success");
      } else {
        showToast(translate("toast.assembleError"), "error");
      }
    } catch {
      showToast(translate("toast.assembleError"), "error");
    } finally {
      assembling = false;
    }
  }

  async function handleSetPc(addr: number) {
    await withBusy(async () => {
      cpu = await api.setCpuRegister("PC", addr);
      if (!pcInDisasmRange(cpu.pc)) {
        await refreshDisasm();
      }
    });
  }

  async function handleRunTo(addr: number) {
    if (running) return;
    await withBusy(async () => {
      await api.pauseEmulator();
      running = false;
      const hadBp = breakpoints.has(addr);
      if (!hadBp) {
        await api.setBreakpoint(addr);
        breakpoints.add(addr);
        breakpoints = new Set(breakpoints);
        await fetchBreakpointText(addr);
      }
      running = true;
      const stopPromise = api.waitForEmulatorStop();
      try {
        await api.runEmulator();
        await stopPromise;
      } finally {
        running = false;
        if (!hadBp) {
          await api.clearBreakpoint(addr);
          breakpoints.delete(addr);
          const next = new Map(breakpointTexts);
          next.delete(addr);
          breakpointTexts = next;
          breakpoints = new Set(breakpoints);
        }
        await refresh();
      }
    });
  }

  async function setupAciaEchoDemo() {
    if (machineState.kind !== "bare") {
      await handleMachineChange("bare", true);
    }
    const dto = await api.setAciaConfig({
      enabled: true,
      base_addr: 0xffa0,
      baud: 1_000_000,
      e_clock_hz: 1_000_000,
      motorola: false,
    });
    machineState = { ...dto, acia: { ...dto.acia } };
    aciaEnabled = true;
    aciaTerminal = await api.getAciaTerminal();
  }

  async function setupCocoVideoDemo() {
    if (machineState.kind !== "coco2") {
      await handleMachineChange("coco2", true);
    }
    setPanel("video", true);
  }

  async function setupAyDemo() {
    if (machineState.kind !== "bare") {
      await handleMachineChange("bare", true);
    }
    const dto = await api.setAyConfig({
      enabled: true,
      base_addr: 0xFF40,
      chip_clock_hz: 1_000_000,
    });
    machineState = dto;
    ayState = await api.getAyState();
    setPanel("ay", true);
  }

  async function setupSpeechDemo() {
    if (machineState.kind !== "bare") {
      await handleMachineChange("bare", true);
    }
    // aymusic leaves the AY noise channel running; keep it off for speech.
    if (machineState.ay?.enabled) {
      await handleAyConfigChange({ enabled: false });
    }
    const dto = await api.setSpeechConfig({
      enabled: true,
      base_addr: 0xFF50,
      xtal_hz: 3_120_000,
      cts_enabled: true,
    });
    machineState = dto;
    speechState = await api.getSpeechState();
    setPanel("speech", true);
  }

  async function handleLoadExample(source: string, exampleId?: string) {
    const machine: MachineKind | null = ["coco2", "coco2video", "coco2sg4"].includes(exampleId ?? "")
      ? "coco2"
      : ["aciaecho", "aymusic", "speechhello"].includes(exampleId ?? "")
        ? "bare"
        : null;
    const switches = machine !== null && machine !== machineState.kind;
    const discards = { disks: switches ? ("all" as const) : undefined, recording: switches, source: sourceUnsaved() };
    if (!(await confirmLoss(discards))) return;
    asmSource = source;
    savedSource = source;
    const needsAcia = exampleId === "aciaecho";
    const needsCoco =
      exampleId === "coco2" ||
      exampleId === "coco2video" ||
      exampleId === "coco2sg4";
    const needsHd6309 = exampleId === "hd6309";
    const needsPia = exampleId === "pia";
    const needsAy = exampleId === "aymusic";
    const needsSpeech = exampleId === "speechhello";
    if (!needsAcia && !needsCoco && !needsHd6309 && !needsPia && !needsAy && !needsSpeech) return;

    await withBusy(async () => {
      try {
        if (needsAcia) {
          await setupAciaEchoDemo();
        }
        if (needsCoco) {
          await setupCocoVideoDemo();
        }
        if (needsHd6309 && cpu?.variant !== "hd6309") {
          cpu = await api.setCpuVariant("hd6309");
        }
        if (needsPia && !piaEnabled) {
          await handlePiaConfigChange({ enabled: true, base_addr: machineState.pia?.base_addr ?? 0xFF10 });
        }
        if (needsAy) {
          await setupAyDemo();
        }
        if (needsSpeech) {
          await setupSpeechDemo();
        }

        const result = await api.assembleSource(asmSource, loadAddr, true);
        asmErrors = result.errors;
        if (result.errors.length > 0) {
          showToast(translate("toast.assembleError"), "error");
          return;
        }
        loadAddr = result.origin;
        appliedLoadAddr = result.origin;
        sourceLineMap = new Map(
          Object.entries(result.line_map ?? {}).map(([l, a]) => [Number(l), a])
        );

        if (needsAcia) {
          await api.resetEmulator();
          cpu = await api.getCpuState();
          if (aciaEnabled) {
            aciaTerminal = await api.aciaRunSteps(200);
          }
        } else if (needsCoco) {
          // Jump straight to the RAM program (boot ROM already installed
          // the PIA/SAM defaults; our examples re-init VDG themselves).
          await api.resetEmulator();
          cpu = await api.setCpuRegister("PC", result.origin);
        } else {
          await api.resetEmulator();
          cpu = await api.setCpuRegister("PC", result.origin);
        }

        await refresh();
        showToast(translate("toast.assembleSuccess"), "success");
      } catch {
        showToast(translate("toast.sessionError"), "error");
      }
    });
  }

  function dismissOnboarding() {
    showOnboarding = false;
    localStorage.setItem("onboardingDismissed", "true");
  }

  let showOnboarding = $state(
    typeof localStorage !== "undefined" &&
      localStorage.getItem("onboardingDismissed") !== "true"
  );

  async function handleToggleBreakpoint(addr: number) {
    await withBusy(async () => {
      if (breakpoints.has(addr)) {
        breakpoints.delete(addr);
        const next = new Map(breakpointTexts);
        next.delete(addr);
        breakpointTexts = next;
        await api.clearBreakpoint(addr);
      } else {
        breakpoints.add(addr);
        await api.setBreakpoint(addr);
        await fetchBreakpointText(addr);
      }
      breakpoints = new Set(breakpoints);
    });
  }

  // Toggle a breakpoint from a source line: resolve the line to its emitted
  // address, then delegate to the address-based breakpoint handler.
  async function handleToggleBreakpointLine(line: number) {
    const addr = sourceLineMap.get(line);
    if (addr === undefined) return;
    await handleToggleBreakpoint(addr);
  }

  async function handleToggleBreakpointAtPc() {
    if (!cpu) return;
    await handleToggleBreakpoint(cpu.pc);
  }

  async function handleClearAllBreakpoints() {
    await withBusy(async () => {
      await api.clearAllBreakpoints();
      breakpoints = new Set();
      breakpointTexts = new Map();
    });
  }

  async function handleToggleWatchpoint(addr: number) {
    await withBusy(async () => {
      if (watchpoints.has(addr)) {
        watchpoints.delete(addr);
        await api.clearWatchpoint(addr);
      } else {
        watchpoints.add(addr);
        await api.setWatchpoint(addr);
      }
      watchpoints = new Set(watchpoints);
    });
  }

  async function handleClearAllWatchpoints() {
    await withBusy(async () => {
      await api.clearAllWatchpoints();
      watchpoints = new Set();
    });
  }

  async function handleWatchpointGoto(addr: number) {
    memoryAddr = addr & 0xfff0;
    await refreshMemory();
  }

  async function handleSaveSession() {
    await withBusy(async () => {
      try {
        const source = asmSource;
        const ok = await api.saveSessionDialog(
          source,
          translate("dialog.sessionSaveTitle")
        );
        if (!ok) return;
        savedSource = source;
        showToast(translate("toast.sessionSaved"), "success");
      } catch {
        showToast(translate("toast.sessionError"), "error");
      }
    });
  }

  /** Everything the user may have to save, for closing and session loading. */
  const allWork = () => ({ disks: "all" as const, recording: true, source: sourceUnsaved() });

  async function handleLoadSession() {
    if (!(await confirmLoss(allWork()))) return;
    await withBusy(async () => {
      try {
        await api.pauseEmulator();
        running = false;
        const result = await api.loadSessionDialog(
          translate("dialog.sessionLoadTitle")
        );
        if (!result) return;
        cpu = result.cpu;
        breakpoints = new Set(result.breakpoints);
        watchpoints = new Set(result.watchpoints);
        breakpointTexts = new Map();
        for (const addr of result.breakpoints) {
          await fetchBreakpointText(addr);
        }
        if (result.asm_source) {
          asmSource = result.asm_source;
          savedSource = result.asm_source;
          const asm = await api.assembleSource(result.asm_source, loadAddr, false);
          if (asm.errors.length === 0) {
            sourceLineMap = new Map(
              Object.entries(asm.line_map ?? {}).map(([l, a]) => [Number(l), a])
            );
          } else {
            sourceLineMap = new Map();
          }
        } else {
          sourceLineMap = new Map();
        }
        loadAddr = result.load_config.load_addr;
        resetPc = result.load_config.reset_pc;
        appliedLoadAddr = loadAddr;
        appliedResetPc = resetPc;
        machineState = result.machine;
        setPanel("video", hasVideo);
        await api.clearTrace();
        trace = [];
        await refresh();
        showToast(translate("toast.sessionLoaded"), "success");
      } catch {
        showToast(translate("toast.sessionError"), "error");
      }
    });
  }

  async function handleBreakpointGoto(addr: number) {
    if (!pcInDisasmRange(addr)) await showDisasm(addr);
    disasmFocus = { addr };
    memoryAddr = addr & 0xfff0;
    await refreshMemory();
  }

  async function handleSetRegister(register: string, value: number) {
    await withBusy(async () => {
      cpu = await api.setCpuRegister(register, value);
      if (!pcInDisasmRange(cpu.pc)) {
        await refreshDisasm();
      }
    });
  }

  async function handleToggleFlag(flag: string) {
    await withBusy(async () => {
      cpu = await api.toggleCpuFlag(flag);
    });
  }

  async function handleInterrupt(type: "irq" | "firq" | "nmi") {
    if (running) return;
    await withBusy(async () => {
      try {
        if (type === "irq") {
          cpu = await api.triggerIrq();
          showToast(translate("toast.interruptTriggered"), "info");
        } else if (type === "firq") {
          cpu = await api.triggerFirq();
          showToast(translate("toast.interruptTriggered"), "info");
        } else {
          cpu = await api.triggerNmi();
          if (cpu.lds_encountered) {
            showToast(translate("toast.interruptTriggered"), "info");
          } else {
            showToast(translate("toast.nmiIgnored"), "warning");
          }
        }
      } catch {
        /* ignore */
      }
    });
  }

  async function handleSpeedChange(index: number) {
    runSpeedIndex = index;
    localStorage.setItem("runSpeedIndex", String(index));
    const preset = api.RUN_SPEED_PRESETS[index] ?? api.RUN_SPEED_PRESETS[0];
    await api.setRunSpeed(preset.config);
  }

  async function handleTraceDepthChange(value: number) {
    traceMaxDisplay = value;
    localStorage.setItem("traceMaxDisplay", String(value));
    await api.setTraceLimit(value);
    trace = trace.slice(-value);
  }

  async function handleTraceNavigate(addr: number) {
    await handleBreakpointGoto(addr);
  }

  async function handleMemoryGoto(addr: number) {
    memoryAddr = addr;
    await refreshMemory();
  }

  async function handleMemoryEdit(addr: number, value: number) {
    await api.writeMemory(addr, [value]);
    await refreshMemory();
  }

  async function handleIoWrite(addr: number, value: number) {
    await api.writeMemory(addr, [value]);
    await refreshMachineState();
  }

  async function handleClearTrace() {
    await api.clearTrace();
    trace = [];
  }

  async function handleCpuVariantChange(variant: CpuVariant) {
    if (cpu?.variant === variant) return;
    await withBusy(async () => {
      try {
        await api.pauseEmulator();
        running = false;
        cpu = await api.setCpuVariant(variant);
        await refresh();
        showToast(translate("cpu.changed"), "info");
      } catch {
        showToast(translate("toast.sessionError"), "error");
      }
    });
  }

  /** `confirmed`: the user already agreed to lose unsaved disks and recordings.
   *  True if the machine was changed. */
  async function handleMachineChange(kind: MachineKind, confirmed = false): Promise<boolean> {
    if (machineChanging || machineState.kind === kind) return false;
    if (!confirmed && !(await confirmLoss({ disks: "all", recording: true }))) return false;
    let changed = false;
    machineChanging = true;
    await withBusy(async () => {
      try {
        await api.pauseEmulator();
        running = false;
        const result = await api.setMachineProfile(kind);
        cpu = result.cpu;
        loadAddr = result.load_config.load_addr;
        resetPc = result.load_config.reset_pc;
        appliedLoadAddr = loadAddr;
        appliedResetPc = resetPc;
        machineState = result.machine;
        aciaEnabled = machineState.acia.enabled;
        // A machine with a screen shows it; the others have none.
        setPanel("video", hasVideo);
        if (!hasVideo) showVideoModal = false;
        if (kind === "ms_basic") {
          setPanel("terminal", true);
        }

        breakpoints = new Set();
        watchpoints = new Set();
        breakpointTexts = new Map();
        await api.clearTrace();
        trace = [];
        await refresh();
        showToast(translate("machine.changed"), "info");
        changed = true;
      } catch {
        showToast(translate("toast.sessionError"), "error");
      } finally {
        machineChanging = false;
      }
    });
    return changed;
  }

  // ---- Layout actions ----

  function handleToggleVideo() {
    if (!hasVideo) {
      showToast(translate("machine.videoEmpty"), "info");
      return;
    }
    togglePanel("video");
    if (compactLayout && getLayout().visible.video) activeMainTab = "video";
  }

  function handleVideoFullscreen() {
    showVideoModal = true;
  }

  function handleVideoDockClose() {
    setPanel("video", false);
  }

  async function handleCheckUpdates(silent = false) {
    if (updateChecking || updateInstalling) return;
    updateChecking = true;
    if (!silent) {
      showToast(translate("update.checking"), "info", 2500);
    }
    try {
      const offer = await checkForUpdates({ silent });
      if (offer) {
        updateOffer = offer;
        showUpdateDialog = true;
      } else if (!silent) {
        const ver = appVersion || (await getAppVersion());
        showToast(translate("update.upToDate").replace("{version}", ver), "success");
      }
    } catch (e) {
      console.error("Update check failed:", e);
      if (!silent) {
        showToast(translate("update.error"), "error");
      }
    } finally {
      updateChecking = false;
    }
  }

  async function handleInstallUpdate() {
    if (!updateOffer || updateInstalling) return;
    // Installing ends the app.
    if (!(await confirmLoss(allWork()))) return;
    updateInstalling = true;
    updateProgress = null;
    try {
      await downloadAndInstall(updateOffer.update, (pct) => {
        updateProgress = pct;
      });
    } catch (e) {
      console.error("Update install failed:", e);
      showToast(translate("update.installError"), "error");
      updateInstalling = false;
      updateProgress = null;
    }
  }

  function handleUpdateLater() {
    showUpdateDialog = false;
  }

  function handleUpdateSkip() {
    if (updateOffer) skipVersion(updateOffer.version);
    showUpdateDialog = false;
  }

  function handleResetLayout() {
    layout.set(defaultLayoutState());
  }

  function handlePanelClose(id: PanelId) {
    setPanel(id, false);
  }

  // ---- Resize engine ----

  function applyResize(op: ResizeOp, clientX: number, clientY: number): void {
    const L = LAYOUT_LIMITS;
    const sizes = getLayout().sizes;
    if (op.kind === "main-bottom" && contentSplit) {
      const rect = contentSplit.getBoundingClientRect();
      const y = clientY - rect.top;
      const minMain = L.mainMinPx;
      const maxMain = rect.height - splitterPx() - L.bottomMinPx;
      if (maxMain < minMain) return;
      const mainPct = (clamp(y, minMain, maxMain) / rect.height) * 100;
      patchSizes({ mainPct });
      return;
    }
    if (op.kind === "sidebar-main" && workspaceSplit) {
      const rect = workspaceSplit.getBoundingClientRect();
      const x = clientX - rect.left;
      const hasVideo = videoDockedVisible;
      const reserved = splitterPx() + (hasVideo ? splitterPx() + L.videoMinPx : 0);
      const maxSidebar = Math.min(L.sidebarMaxPx, rect.width - reserved - L.disasmMinPx - L.asmMinPx);
      if (maxSidebar < L.sidebarMinPx) return;
      patchSizes({ sidebarPx: clamp(x, L.sidebarMinPx, maxSidebar) });
      return;
    }
    if (op.kind === "disasm-asm" && mainColumns) {
      const rect = mainColumns.getBoundingClientRect();
      const x = clientX - rect.left;
      const maxDisasm = rect.width - splitterPx() - L.asmMinPx;
      if (maxDisasm < L.disasmMinPx) return;
      const disasmPct = (clamp(x, L.disasmMinPx, maxDisasm) / rect.width) * 100;
      patchSizes({ disasmPct });
      return;
    }
    if (op.kind === "center-video" && workspaceSplit) {
      const rect = workspaceSplit.getBoundingClientRect();
      const videoLeft = rect.right - clientX;
      const maxVideo = Math.min(L.videoMaxPx, rect.width - splitterPx() - L.sidebarMinPx - L.disasmMinPx - L.asmMinPx - splitterPx());
      if (maxVideo < L.videoMinPx) return;
      patchSizes({ videoPx: clamp(videoLeft, L.videoMinPx, maxVideo) });
      return;
    }
  }

  function startResize(op: ResizeOp, event: PointerEvent): void {
    if (compactLayout) return;
    event.preventDefault();
    activeResize = op;
    lastPointer = { x: event.clientX, y: event.clientY };
    const el = event.currentTarget as HTMLElement | null;
    if (el?.setPointerCapture) {
      try {
        el.setPointerCapture(event.pointerId);
      } catch {
        /* ignore */
      }
    }
    if (!resizeListenersAttached) {
      window.addEventListener("pointermove", onResizePointerMove);
      window.addEventListener("pointerup", stopResize);
      window.addEventListener("pointercancel", stopResize);
      resizeListenersAttached = true;
    }
  }

  let resizeListenersAttached = false;

  function onResizePointerMove(event: PointerEvent): void {
    if (!activeResize) return;
    if (activeResize.kind === "group") {
      const el = activeResize.group === "bottom" ? bottomPanelsEl : sidebarEl;
      if (!el) return;
      const { group, a, b, axis } = activeResize;
      const size = (id: string) => {
        const rect = el.querySelector(`[data-panel="${id}"]`)?.getBoundingClientRect();
        return rect ? (axis === "x" ? rect.width : rect.height) : 0;
      };
      const pixels = size(a) + size(b);
      if (pixels <= 0) return;
      let delta = axis === "x" ? event.clientX - lastPointer.x : event.clientY - lastPointer.y;
      if (group === "sidebarRows") {
        // Stop at the minimum heights, otherwise the shares drift on without any visible effect.
        const shrinkA = Math.max(0, size(a) - SIDEBAR_MIN[a as SidebarSection]);
        const shrinkB = Math.max(0, size(b) - SIDEBAR_MIN[b as SidebarSection]);
        delta = clamp(delta, -shrinkA, shrinkB);
      }
      lastPointer = axis === "x" ? { x: lastPointer.x + delta, y: 0 } : { x: 0, y: lastPointer.y + delta };
      // The two panels keep their common share; convert the pointer travel into it.
      const shares = getLayout().sizes[group] as Record<string, number>;
      redistribute(group, a, b, (delta / pixels) * (shares[a] + shares[b]));
    } else {
      applyResize(activeResize, event.clientX, event.clientY);
    }
  }

  function stopResize(): void {
    if (!resizeListenersAttached) return;
    window.removeEventListener("pointermove", onResizePointerMove);
    window.removeEventListener("pointerup", stopResize);
    window.removeEventListener("pointercancel", stopResize);
    resizeListenersAttached = false;
    activeResize = null;
  }

  function handleSplitterKeydown(op: ResizeOp, event: KeyboardEvent): void {
    if (compactLayout) return;
    const step = event.shiftKey ? 8 : 3;
    let delta = 0;
    if (op.kind === "group") {
      if (op.axis === "x") {
        if (event.key === "ArrowRight") delta = step;
        else if (event.key === "ArrowLeft") delta = -step;
        else return;
      } else {
        if (event.key === "ArrowDown") delta = step;
        else if (event.key === "ArrowUp") delta = -step;
        else return;
      }
      event.preventDefault();
      redistribute(op.group, op.a, op.b, delta);
      return;
    }
    // pixel/percent based
    const pxStep = event.shiftKey ? 80 : 24;
    if (op.kind === "main-bottom") {
      if (event.key === "ArrowDown") delta = pxStep;
      else if (event.key === "ArrowUp") delta = -pxStep;
      else return;
      event.preventDefault();
      const rect = contentSplit?.getBoundingClientRect();
      if (!rect) return;
      const sizes = getLayout().sizes;
      const mainPx = (sizes.mainPct / 100) * rect.height + delta;
      const minMain = LAYOUT_LIMITS.mainMinPx;
      const maxMain = rect.height - splitterPx() - LAYOUT_LIMITS.bottomMinPx;
      if (maxMain < minMain) return;
      patchSizes({ mainPct: (clamp(mainPx, minMain, maxMain) / rect.height) * 100 });
      return;
    }
    if (op.kind === "sidebar-main") {
      if (event.key === "ArrowRight") delta = pxStep;
      else if (event.key === "ArrowLeft") delta = -pxStep;
      else return;
      event.preventDefault();
      const sizes = getLayout().sizes;
      patchSizes({ sidebarPx: clamp(sizes.sidebarPx + delta, LAYOUT_LIMITS.sidebarMinPx, LAYOUT_LIMITS.sidebarMaxPx) });
      return;
    }
    if (op.kind === "disasm-asm") {
      if (event.key === "ArrowRight") delta = pxStep;
      else if (event.key === "ArrowLeft") delta = -pxStep;
      else return;
      event.preventDefault();
      const rect = mainColumns?.getBoundingClientRect();
      if (!rect) return;
      const sizes = getLayout().sizes;
      const disasmPx = (sizes.disasmPct / 100) * rect.width + delta;
      const maxDisasm = rect.width - splitterPx() - LAYOUT_LIMITS.asmMinPx;
      if (maxDisasm < LAYOUT_LIMITS.disasmMinPx) return;
      patchSizes({ disasmPct: (clamp(disasmPx, LAYOUT_LIMITS.disasmMinPx, maxDisasm) / rect.width) * 100 });
      return;
    }
    if (op.kind === "center-video") {
      if (event.key === "ArrowLeft") delta = pxStep;
      else if (event.key === "ArrowRight") delta = -pxStep;
      else return;
      event.preventDefault();
      const sizes = getLayout().sizes;
      patchSizes({ videoPx: clamp(sizes.videoPx + delta, LAYOUT_LIMITS.videoMinPx, LAYOUT_LIMITS.videoMaxPx) });
      return;
    }
  }

  // ---- Status bar derived ----

  const pendingText = $derived.by(() => {
    if (!cpu) return null;
    const parts: string[] = [];
    if (cpu.irq_pending) parts.push("IRQ");
    if (cpu.firq_pending) parts.push("FIRQ");
    if (cpu.nmi_pending) parts.push("NMI");
    return parts.length ? parts.join(" ") : null;
  });

  const cpuLabel = $derived(cpu?.variant === "hd6309" ? $t("cpu.hd6309") : $t("cpu.mc6809"));
  const machineLabel = $derived(
    machineState.kind === "coco2"
      ? $t("machine.coco2")
      : machineState.kind === "dragon32"
        ? $t("machine.dragon32")
        : machineState.kind === "ms_basic"
          ? $t("machine.msBasic")
          : $t("machine.bare"),
  );
  const trapText = $derived(!running && lastTrap ? trapLabel(lastTrap) : null);

  $effect(() => {
    localStorage.setItem("memoryFollowPc", String(memoryFollowPc));
  });

  onMount(() => {
    const mq = window.matchMedia("(max-width: 1200px)");
    compactLayout = mq.matches;
    const onResize = (e: MediaQueryListEvent) => {
      compactLayout = e.matches;
    };
    mq.addEventListener("change", onResize);

    let unlistenTick: (() => void) | undefined;
    let unlistenStopped: (() => void) | undefined;
    let unlistenClose: (() => void) | undefined;
    guardWindowClose(allWork)
      .then((unlisten) => (unlistenClose = unlisten))
      .catch((e) => console.error("Close guard failed:", e));

    (async () => {
      try {
        appVersion = await getAppVersion();
        machineProfiles = await api.listMachineProfiles();
        const boot = await api.setMachineProfile("bare");
        cpu = boot.cpu;
        loadAddr = boot.load_config.load_addr;
        resetPc = boot.load_config.reset_pc;
        appliedLoadAddr = loadAddr;
        appliedResetPc = resetPc;
        machineState = boot.machine;
        aciaEnabled = machineState.acia.enabled;
        await handleApplyConfig();
        await api.assembleSource(asmSource, loadAddr, true);
        await api.resetEmulator();
        await handleSpeedChange(runSpeedIndex);
        await api.setTraceLimit(traceMaxDisplay);
        await refresh();
      } catch (e) {
        console.error("Startup failed:", e);
        showToast(translate("toast.sessionError"), "error");
      }

      unlistenTick = await api.onEmulatorTick((payload) => {
        // Schedule audio on every event — must not go through rAF coalescing,
        // otherwise intermediate chunks are dropped and the tone stutters.
        if (payload.ay_audio_b64) {
          playAyAudioChunk(decodeAyAudioB64(payload.ay_audio_b64));
        } else if (payload.ay_audio && payload.ay_audio.length > 0) {
          playAyAudioChunk(payload.ay_audio);
        }
        // Pictures come only when they have changed: keep the one of a tick that is skipped.
        if (pendingTick) {
          payload.video ??= pendingTick.video;
          payload.vdp ??= pendingTick.vdp;
        }
        pendingTick = payload;
        if (!tickRaf) {
          tickRaf = requestAnimationFrame(() => {
            tickRaf = 0;
            if (pendingTick) {
              const payload = pendingTick;
              applyTick(payload);
              pendingTick = null;
              void maybeRefreshDisasmOnTick(payload.cpu.pc);
              void maybeFollowMemory(payload.cpu.pc);
              void maybeRefreshViewsOnTick();
              void maybeRefreshPiaOnTick();
              void maybeRefreshAyOnTick();
              void maybeRefreshSpeechOnTick();
            }
          });
        }
      });

      unlistenStopped = await api.onEmulatorStopped(() => {
        running = false;
        resetAyPlayback();
        void refresh();
      });
    })().catch(() => {});

    const updateTimer = window.setTimeout(() => {
      void handleCheckUpdates(true);
    }, 2000);

    const unregisterShortcuts = registerShortcuts([
      { key: "F5", handler: () => { if (busy) return; void handleRun(); } },
      { key: "F5", shift: true, handler: () => { if (busy) return; void handlePause(); } },
      { key: "F10", handler: () => { if (busy) return; void handleStep(); } },
      { key: "F5", ctrl: true, shift: true, handler: () => { if (busy) return; void handleReset(); } },
      { key: "F9", handler: () => { if (busy) return; void handleToggleBreakpointAtPc(); } },
      { key: "v", handler: () => handleToggleVideo() },
      { key: "t", handler: () => cycleTheme() },
      { key: "l", handler: () => toggleLocale() },
      { key: "?", shift: true, handler: () => { showShortcuts = !showShortcuts; } },
      { key: "Escape", handler: () => { if (showShortcuts) showShortcuts = false; } },
    ]);

    return () => {
      window.clearTimeout(updateTimer);
      cancelAnimationFrame(tickRaf);
      tickRaf = 0;
      stopResize();
      unlistenTick?.();
      unlistenStopped?.();
      unlistenClose?.();
      unregisterShortcuts();
      mq.removeEventListener("change", onResize);
      if (audioCtx) {
        void audioCtx.close();
        audioCtx = null;
        audioFilter = null;
      }
    };
  });
</script>

<div class="app">
  {#if showOnboarding}
    <OnboardingBanner onDismiss={dismissOnboarding} />
  {/if}

  <AppHeader
    {running}
    {busy}
    onRun={handleRun}
    onPause={handlePause}
    onStep={handleStep}
    onReset={handleReset}
    onInterrupt={handleInterrupt}
    onImport={handleImport}
    onExport={handleExport}
    onSendEprom={() => (showEpromDialog = true)}
    onSaveSession={handleSaveSession}
    onLoadSession={handleLoadSession}
    cpuVariant={cpu?.variant ?? "mc6809"}
    onCpuVariantChange={handleCpuVariantChange}
    machineKind={machineState.kind}
    {machineProfiles}
    onMachineChange={(kind) => void handleMachineChange(kind)}
    diskController={$disks?.controller ?? null}
    onDiskControllerToggle={(on) => void handleDiskController(on)}
    onStartDiskSystem={(system) => void handleStartDiskSystem(system)}
    {machineChanging}
    {loadAddr}
    {resetPc}
    onLoadAddrChange={(v) => (loadAddr = v)}
    onResetPcChange={(v) => (resetPc = v)}
    {configDirty}
    onApplyConfig={handleApplyConfig}
    {aciaEnabled}
    onAciaToggle={(enabled) => void handleAciaConfigChange({ enabled })}
    aciaBase={machineState.acia.base_addr}
    onAciaBaseChange={(v) => void handleAciaConfigChange({ base_addr: v })}
    aciaBaud={machineState.acia.baud}
    onAciaBaudChange={(v) => void handleAciaConfigChange({ baud: v })}
    aciaMotorola={machineState.acia.motorola ?? false}
    onAciaMotorolaChange={(v) => void handleAciaConfigChange({ motorola: v })}
    aciaStrictRx={machineState.acia.strict_rx ?? false}
    onAciaStrictRxChange={(v) => void handleAciaConfigChange({ strict_rx: v })}
    onCycleTheme={cycleTheme}
    onToggleLocale={toggleLocale}
    boardAvailable={hasBoard}
    videoAvailable={hasVideo}
    videoActive={$layout.visible.video}
    onToggleVideo={handleToggleVideo}
    onOpenShortcuts={() => (showShortcuts = true)}
    onResetLayout={handleResetLayout}
    onCheckUpdates={() => void handleCheckUpdates(false)}
    {appVersion}
    updateAvailable={updateOffer != null}
    piaEnabled={piaEnabled}
    onPiaToggle={(enabled) => void handlePiaConfigChange({ enabled })}
    piaBase={machineState.pia?.base_addr ?? 0xFF10}
    onPiaBaseChange={(v) => void handlePiaConfigChange({ base_addr: v })}
    ayEnabled={ayEnabled}
    onAyToggle={(enabled) => void handleAyConfigChange({ enabled })}
    ayBase={machineState.ay?.base_addr ?? 0xFF40}
    onAyBaseChange={(v) => void handleAyConfigChange({ base_addr: v })}
    ayChipClock={machineState.ay?.chip_clock_hz ?? 1_000_000}
    onAyChipClockChange={(v) => void handleAyConfigChange({ chip_clock_hz: v })}
    speechEnabled={speechEnabled}
    onSpeechToggle={(enabled) => void handleSpeechConfigChange({ enabled })}
    speechBase={machineState.speech?.base_addr ?? 0xFF50}
    onSpeechBaseChange={(v) => void handleSpeechConfigChange({ base_addr: v })}
    {vdpEnabled}
    onVdpToggle={(enabled) => void handleVdpConfigChange({ enabled })}
    vdpBase={machineState.vdp?.base_addr ?? 0xFF70}
    onVdpBaseChange={(v) => void handleVdpConfigChange({ base_addr: v })}
  />

  <div
    class="content-split"
    class:compact={compactLayout}
    class:resizing={activeResize !== null}
    bind:this={contentSplit}
    style={layoutStyle}
  >
    <main
      class="workspace"
      class:compact={compactLayout}
      class:has-sidebar={sidebarVisible && !compactLayout}
      class:has-video={videoDockedVisible && !compactLayout}
      bind:this={workspaceSplit}
    >
      {#if compactLayout}
        <TabBar tabs={mainTabs} active={activeMainTab} onSelect={(id) => (activeMainTab = id)} />
      {/if}

      {#if !compactLayout && sidebarVisible}
        <aside class="sidebar" bind:this={sidebarEl}>
          {#each sidebarItems as item, i (item.id)}
            {#if item.above}
              {@const op = { kind: "group", group: "sidebarRows", a: item.above, b: item.id, axis: "y" } as const}
              <Splitter
                orientation="horizontal"
                label={$t("layout.resizeSidebar")}
                valueNow={item.share}
                valueMin={8}
                valueMax={80}
                active={activeResize?.kind === "group" && activeResize.group === "sidebarRows" && activeResize.b === item.id}
                onPointerDown={(e) => startResize(op, e)}
                onKeydown={(e) => handleSplitterKeydown(op, e)}
              />
            {:else if i > 0}
              <div class="side-gap"></div>
            {/if}
            <section
              class="side-section"
              class:collapsed={item.collapsed}
              data-panel={item.id}
              style={sidebarStyle(item)}
            >
              {#if item.id === "registers"}
                <RegisterPanel
                  {cpu}
                  collapsed={item.collapsed}
                  onToggleCollapse={() => toggleCollapsed("registers")}
                  onSetRegister={handleSetRegister}
                  onToggleFlag={handleToggleFlag}
                />
              {:else if item.id === "io"}
                <IoPanel
                  kind={machineState.kind}
                  registers={machineState.io_registers}
                  collapsed={item.collapsed}
                  onToggleCollapse={() => toggleCollapsed("io")}
                  onGoto={handleMemoryGoto}
                  onWrite={handleIoWrite}
                />
              {:else if item.id === "breakpoints"}
                <BreakpointList
                  entries={breakpointEntries}
                  collapsed={item.collapsed}
                  onToggleCollapse={() => toggleCollapsed("breakpoints")}
                  onRemove={handleToggleBreakpoint}
                  onClearAll={handleClearAllBreakpoints}
                  onGoto={handleBreakpointGoto}
                />
              {:else if item.id === "watchpoints"}
                <WatchpointList
                  addresses={[...watchpoints].sort((a, b) => a - b)}
                  collapsed={item.collapsed}
                  onToggleCollapse={() => toggleCollapsed("watchpoints")}
                  onRemove={handleToggleWatchpoint}
                  onClearAll={handleClearAllWatchpoints}
                  onGoto={handleWatchpointGoto}
                />
              {:else if item.id === "pia"}
                <PiaPanel
                  state={piaState}
                  onToggleInput={handlePiaInputToggle}
                  onClose={() => handlePanelClose("pia")}
                />
              {:else if item.id === "ay"}
                <AyPanel
                  state={ayState}
                  muted={ayMuted}
                  onToggleMute={handleAyToggleMute}
                  onClose={() => handlePanelClose("ay")}
                />
              {:else if item.id === "speech"}
                <SpeechPanel
                  speech={speechState}
                  muted={ayMuted}
                  onToggleMute={handleAyToggleMute}
                  onSay={handleSpeechSay}
                  onGreetingChange={handleSpeechGreeting}
                  onClose={() => handlePanelClose("speech")}
                />
              {:else if item.id === "peripherals"}
                <PeripheralsPanel
                  kind={machineState.kind}
                  onMachineReset={handlePeripheralReset}
                  onDiskRestart={() => void refresh()}
                  onStartDiskSystem={(system) => void handleStartDiskSystem(system)}
                  onClose={() => handlePanelClose("peripherals")}
                />
              {/if}
            </section>
          {/each}
        </aside>
      {/if}

      {#if !compactLayout && sidebarVisible}
        <Splitter
          orientation="vertical"
          label={$t("layout.resizeSidebar")}
          valueNow={$layout.sizes.sidebarPx}
          valueMin={LAYOUT_LIMITS.sidebarMinPx}
          valueMax={LAYOUT_LIMITS.sidebarMaxPx}
          active={activeResize?.kind === "sidebar-main"}
          onPointerDown={(e) => startResize({ kind: "sidebar-main" }, e)}
          onKeydown={(e) => handleSplitterKeydown({ kind: "sidebar-main" }, e)}
        />
      {/if}

      <div
        class="main-columns"
        bind:this={mainColumns}
        class:tab-hidden={compactLayout && activeMainTab !== "disasm" && activeMainTab !== "asm"}
        class:only-disasm={disasmVisible && !asmVisible && !compactLayout}
        class:only-asm={!disasmVisible && asmVisible && !compactLayout}
      >
        <section class="center" class:tab-hidden={compactLayout && activeMainTab !== "disasm"} class:hidden={!disasmVisible && !compactLayout}>
          <DisasmPanel
            lines={disasmLines}
            pc={cpu?.pc ?? 0}
            {running}
            {breakpoints}
            focus={disasmFocus}
            onShowPc={() => void handleShowPc()}
            onToggleBreakpoint={handleToggleBreakpoint}
            onSetPc={handleSetPc}
            onRunTo={handleRunTo}
          />
        </section>
        {#if disasmVisible && asmVisible && !compactLayout}
          <Splitter
            orientation="vertical"
            label={$t("layout.resizeDisasmAsm")}
            valueNow={$layout.sizes.disasmPct}
            valueMin={30}
            valueMax={70}
            active={activeResize?.kind === "disasm-asm"}
            onPointerDown={(e) => startResize({ kind: "disasm-asm" }, e)}
            onKeydown={(e) => handleSplitterKeydown({ kind: "disasm-asm" }, e)}
          />
        {/if}
        <section class="right" class:tab-hidden={compactLayout && activeMainTab !== "asm"} class:hidden={!asmVisible && !compactLayout}>
          <AsmEditor
            bind:source={asmSource}
            errors={asmErrors}
            {assembling}
            onAssemble={handleAssemble}
            onLoadExample={handleLoadExample}
            breakpointLines={breakpointLines}
            hasAddress={(line) => sourceLineMap.has(line)}
            onToggleBreakpointLine={handleToggleBreakpointLine}
          />
        </section>
      </div>

      {#if videoDockedVisible}
        {#if !compactLayout}
          <Splitter
            orientation="vertical"
            label={$t("layout.resizeVideo")}
            valueNow={$layout.sizes.videoPx}
            valueMin={LAYOUT_LIMITS.videoMinPx}
            valueMax={LAYOUT_LIMITS.videoMaxPx}
            active={activeResize?.kind === "center-video"}
            onPointerDown={(e) => startResize({ kind: "center-video" }, e)}
            onKeydown={(e) => handleSplitterKeydown({ kind: "center-video" }, e)}
          />
        {/if}
        <section class="video-dock" class:tab-hidden={compactLayout && activeMainTab !== "video"}>
          <VideoPanel
            vdg={videoFrame}
            vdp={vdpFrame}
            source={videoSource}
            onSource={(source) => (wantedSource = source)}
            keyboardEnabled={hasBoard}
            firmwareLabel={machineState.firmware?.name ?? ""}
            onGoto={handleMemoryGoto}
            onFullscreen={handleVideoFullscreen}
            onClose={handleVideoDockClose}
          />
        </section>
      {/if}

      {#if compactLayout}
        <section class="compact-panel" class:tab-hidden={activeMainTab !== "registers"}>
          <RegisterPanel
            {cpu}
            onSetRegister={handleSetRegister}
            onToggleFlag={handleToggleFlag}
          />
        </section>
        <section class="compact-panel" class:tab-hidden={activeMainTab !== "io"}>
          <IoPanel
            kind={machineState.kind}
            registers={machineState.io_registers}
            onGoto={handleMemoryGoto}
            onWrite={handleIoWrite}
          />
        </section>
        <section class="compact-panel" class:tab-hidden={activeMainTab !== "pia"}>
          <PiaPanel
            state={piaState}
            onToggleInput={handlePiaInputToggle}
            onClose={() => handlePanelClose("pia")}
          />
        </section>
        <section class="compact-panel" class:tab-hidden={activeMainTab !== "ay"}>
          <AyPanel
            state={ayState}
            muted={ayMuted}
            onToggleMute={handleAyToggleMute}
            onClose={() => handlePanelClose("ay")}
          />
        </section>
        <section class="compact-panel" class:tab-hidden={activeMainTab !== "speech"}>
          <SpeechPanel
            speech={speechState}
            muted={ayMuted}
            onToggleMute={handleAyToggleMute}
            onSay={handleSpeechSay}
            onGreetingChange={handleSpeechGreeting}
            onClose={() => handlePanelClose("speech")}
          />
        </section>
        {#if hasBoard}
          <section class="compact-panel" class:tab-hidden={activeMainTab !== "peripherals"}>
            <PeripheralsPanel
              kind={machineState.kind}
              onMachineReset={handlePeripheralReset}
              onDiskRestart={() => void refresh()}
              onStartDiskSystem={(system) => void handleStartDiskSystem(system)}
              onClose={() => handlePanelClose("peripherals")}
            />
          </section>
        {/if}
      {/if}
    </main>

    {#if !compactLayout && bottomVisible}
      <Splitter
        orientation="horizontal"
        label={$t("layout.resizeMainBottom")}
        valueNow={$layout.sizes.mainPct}
        valueMin={38}
        valueMax={78}
        active={activeResize?.kind === "main-bottom"}
        onPointerDown={(e) => startResize({ kind: "main-bottom" }, e)}
        onKeydown={(e) => handleSplitterKeydown({ kind: "main-bottom" }, e)}
      />
    {/if}

    <footer class="bottom" class:compact={compactLayout}>
      {#if compactLayout}
        <TabBar tabs={bottomTabs} active={activeBottomTab} onSelect={(id) => (activeBottomTab = id)} />
      {/if}

      <div class="bottom-panels" bind:this={bottomPanelsEl}>
        {#if !compactLayout}
          {#each bottomItems as item, i}
            {#if i > 0}
              <Splitter
                orientation="vertical"
                label={$t("layout.resizeMainBottom")}
                valueNow={item.share}
                valueMin={8}
                valueMax={80}
                active={activeResize?.kind === "group" && activeResize.group === "bottom" && activeResize.b === item.id}
                onPointerDown={(e) => startResize({ kind: "group", group: "bottom", a: bottomItems[i - 1].id, b: item.id, axis: "x" }, e)}
                onKeydown={(e) => handleSplitterKeydown({ kind: "group", group: "bottom", a: bottomItems[i - 1].id, b: item.id, axis: "x" }, e)}
              />
            {/if}
            <section class="bottom-cell" data-panel={item.id} style={`flex: ${item.share} 1 0`}>
              {#if item.id === "memory"}
                <MemoryView
                  address={memoryAddr}
                  bytes={memoryBytes}
                  bind:followPc={memoryFollowPc}
                  {watchpoints}
                  onGoto={handleMemoryGoto}
                  onEdit={handleMemoryEdit}
                  onToggleWatchpoint={handleToggleWatchpoint}
                  onClose={() => handlePanelClose("memory")}
                />
              {:else if item.id === "trace"}
                <TraceLog
                  entries={trace}
                  maxDisplay={traceMaxDisplay}
                  onMaxDisplayChange={handleTraceDepthChange}
                  onClear={handleClearTrace}
                  onNavigate={handleTraceNavigate}
                  onClose={() => handlePanelClose("trace")}
                />
              {:else if item.id === "terminal"}
                <TerminalPanel
                  terminal={aciaTerminal}
                  baseAddr={machineState.acia.base_addr}
                  capsLockDefault={machineState.kind === "ms_basic"}
                  onSend={(text) => void handleAciaSend(text)}
                  onClear={handleAciaClear}
                  onClose={() => handlePanelClose("terminal")}
                />
              {/if}
            </section>
          {/each}
        {:else}
          {#each bottomItems as item}
            <section class="bottom-cell" class:tab-hidden={activeBottomTab !== item.id}>
              {#if item.id === "memory"}
                <MemoryView
                  address={memoryAddr}
                  bytes={memoryBytes}
                  bind:followPc={memoryFollowPc}
                  {watchpoints}
                  onGoto={handleMemoryGoto}
                  onEdit={handleMemoryEdit}
                  onToggleWatchpoint={handleToggleWatchpoint}
                  onClose={() => handlePanelClose("memory")}
                />
              {:else if item.id === "trace"}
                <TraceLog
                  entries={trace}
                  maxDisplay={traceMaxDisplay}
                  onMaxDisplayChange={handleTraceDepthChange}
                  onClear={handleClearTrace}
                  onNavigate={handleTraceNavigate}
                  onClose={() => handlePanelClose("trace")}
                />
              {:else if item.id === "terminal"}
                <TerminalPanel
                  terminal={aciaTerminal}
                  baseAddr={machineState.acia.base_addr}
                  capsLockDefault={machineState.kind === "ms_basic"}
                  onSend={(text) => void handleAciaSend(text)}
                  onClear={handleAciaClear}
                  onClose={() => handlePanelClose("terminal")}
                />
              {/if}
            </section>
          {/each}
          {#if $layout.visible.breakpoints}
            <section class="bottom-cell debug-cell" class:tab-hidden={activeBottomTab !== "breakpoints"}>
              <BreakpointList
                entries={breakpointEntries}
                onRemove={handleToggleBreakpoint}
                onClearAll={handleClearAllBreakpoints}
                onGoto={handleBreakpointGoto}
              />
            </section>
          {/if}
          {#if $layout.visible.watchpoints}
            <section class="bottom-cell debug-cell" class:tab-hidden={activeBottomTab !== "watchpoints"}>
              <WatchpointList
                addresses={[...watchpoints].sort((a, b) => a - b)}
                onRemove={handleToggleWatchpoint}
                onClearAll={handleClearAllWatchpoints}
                onGoto={handleWatchpointGoto}
              />
            </section>
          {/if}
        {/if}
      </div>
    </footer>
  </div>

  <StatusBar
    {running}
    halted={cpu?.halted ?? false}
    waiting={cpu?.waiting ?? false}
    {busy}
    pc={cpu?.pc ?? 0}
    cycles={cpu?.total_cycles ?? 0}
    pending={pendingText}
    trap={trapText}
    {cpuLabel}
    {machineLabel}
    speedIndex={runSpeedIndex}
    speedPresets={api.RUN_SPEED_PRESETS}
    onSpeedChange={handleSpeedChange}
  />
</div>

<VideoModal
  open={showVideoModal}
  vdg={videoFrame}
  vdp={vdpFrame}
  source={videoSource}
  onSource={(source) => (wantedSource = source)}
  keyboardEnabled={hasBoard}
  onClose={() => (showVideoModal = false)}
  onGoto={handleMemoryGoto}
/>

<ShortcutsOverlay open={showShortcuts} onClose={() => (showShortcuts = false)} />

<EpromDialog open={showEpromDialog} source={asmSource} onClose={() => (showEpromDialog = false)} />

<UpdateDialog
  open={showUpdateDialog}
  offer={updateOffer}
  installing={updateInstalling}
  progress={updateProgress}
  onInstall={() => void handleInstallUpdate()}
  onLater={handleUpdateLater}
  onSkip={handleUpdateSkip}
  onClose={handleUpdateLater}
/>

<ConfirmDialog />

<Toast />

<style>
  .app {
    position: relative;
    z-index: 1;
    display: flex;
    flex-direction: column;
    height: 100dvh;
    padding: 8px;
    gap: 8px;
    min-height: 0;
  }

  .content-split {
    display: grid;
    grid-template-rows: minmax(300px, var(--main-pct)) var(--splitter-w) minmax(200px, 1fr);
    flex: 1;
    min-height: 0;
  }

  .content-split.compact {
    display: flex;
    flex-direction: column;
  }

  .content-split.resizing {
    user-select: none;
    cursor: default;
  }

  .workspace {
    display: grid;
    grid-template-columns: var(--splitter-w) minmax(0, 1fr);
    gap: 0;
    min-height: 0;
    min-width: 0;
  }

  .workspace.has-sidebar {
    grid-template-columns: minmax(240px, var(--sidebar-px)) var(--splitter-w) minmax(0, 1fr);
  }

  .workspace.has-sidebar.has-video {
    grid-template-columns: minmax(240px, var(--sidebar-px)) var(--splitter-w) minmax(0, 1fr) var(--splitter-w) var(--video-px);
  }

  .workspace:not(.has-sidebar).has-video {
    grid-template-columns: minmax(0, 1fr) var(--splitter-w) var(--video-px);
  }

  .sidebar {
    display: flex;
    flex-direction: column;
    gap: 0;
    min-height: 0;
    min-width: 0;
    overflow: hidden auto;
  }

  .side-gap {
    flex: none;
    height: 8px;
  }

  .side-section {
    min-height: 0;
    min-width: 0;
    display: flex;
    flex-direction: column;
  }

  /* The registers stay in view while the panels below them scroll. */
  .side-section[data-panel="registers"] {
    position: sticky;
    top: 0;
    z-index: 3;
    background: var(--bg-0);
    border-radius: var(--radius);
  }

  .side-section :global(.panel) {
    flex: 1;
    height: auto;
    min-height: 0;
  }

  .main-columns {
    display: grid;
    grid-template-columns: minmax(280px, var(--disasm-pct)) var(--splitter-w) minmax(280px, 1fr);
    min-height: 0;
    min-width: 0;
  }

  .main-columns.only-disasm {
    grid-template-columns: 1fr;
  }

  .main-columns.only-asm {
    grid-template-columns: 1fr;
  }

  .center,
  .right,
  .bottom-cell,
  .video-dock {
    min-height: 0;
    min-width: 0;
  }

  .center,
  .right,
  .video-dock {
    display: flex;
    flex-direction: column;
  }

  .center,
  .right {
    padding: 0;
  }

  .center.hidden,
  .right.hidden {
    display: none;
  }

  .video-dock {
    min-width: var(--video-px);
  }

  .workspace.compact {
    display: flex;
    flex: 3 1 0;
    flex-direction: column;
    min-height: 0;
    gap: 6px;
  }

  .workspace.compact .main-columns,
  .workspace.compact .video-dock,
  .workspace.compact .compact-panel {
    flex: 1;
    min-height: 0;
    padding: 0;
  }

  .workspace.compact .video-dock {
    min-width: 0;
  }

  .workspace.compact .main-columns {
    display: flex;
    flex-direction: column;
  }

  .workspace.compact .center,
  .workspace.compact .right {
    flex: 1;
    padding: 0;
  }

  .tab-hidden {
    display: none !important;
  }

  .bottom {
    display: flex;
    flex-direction: column;
    gap: 6px;
    min-height: 0;
  }

  .bottom-panels {
    display: flex;
    flex-direction: row;
    gap: 0;
    flex: 1;
    min-height: 0;
    min-width: 0;
  }

  .bottom-cell {
    display: flex;
    flex-direction: column;
    min-height: 0;
    min-width: 0;
    overflow: hidden;
  }

  .bottom-cell + .bottom-cell {
    padding-left: 0;
  }

  .bottom.compact {
    flex: 2 1 0;
  }

  .bottom.compact .bottom-panels {
    display: flex;
    flex-direction: column;
  }

  .bottom.compact .bottom-cell {
    flex: 1;
    min-height: 0;
  }

  @media (max-width: 700px) {
    .app {
      padding: 6px;
      gap: 6px;
    }
  }
</style>
