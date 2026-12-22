<script lang="ts">
  import { tick } from "svelte";
  import type { DisasmLine } from "../types";
  import { t } from "../i18n";
  import Icon from "./Icon.svelte";
  import { fmtAddr, fmtBytes } from "../format";

  let {
    lines,
    pc,
    running = false,
    focus = null,
    onShowPc,
    onToggleBreakpoint,
    onSetPc,
    onRunTo,
    breakpoints,
  }: {
    lines: DisasmLine[];
    pc: number;
    running?: boolean;
    /** Address to bring into view and mark briefly (a new object each time). */
    focus?: { addr: number } | null;
    onShowPc: () => void;
    breakpoints: Set<number>;
    onToggleBreakpoint: (addr: number) => void;
    onSetPc: (addr: number) => void;
    onRunTo: (addr: number) => void;
  } = $props();

  let scrollContainer: HTMLDivElement | undefined = $state();
  let menu: { x: number; y: number; addr: number } | null = $state(null);
  let menuEl: HTMLDivElement | undefined = $state();
  let marked = $state<number | null>(null);

  function openMenu(addr: number, e: MouseEvent) {
    e.preventDefault();
    const margin = 8;
    const w = 180;
    const h = 120;
    const x = Math.min(e.clientX, window.innerWidth - w - margin);
    const y = Math.min(e.clientY, window.innerHeight - h - margin);
    menu = { x: Math.max(margin, x), y: Math.max(margin, y), addr };
  }

  function closeMenu() {
    menu = null;
  }

  function handleAction(action: "bp" | "pc" | "run") {
    if (!menu) return;
    const addr = menu.addr;
    closeMenu();
    if (action === "bp") onToggleBreakpoint(addr);
    else if (action === "pc") onSetPc(addr);
    else onRunTo(addr);
  }

  function onMenuKeydown(e: KeyboardEvent) {
    if (e.key !== "ArrowDown" && e.key !== "ArrowUp") return;
    e.preventDefault();
    const items = [...(menuEl?.querySelectorAll<HTMLButtonElement>("button:not(:disabled)") ?? [])];
    const at = items.indexOf(document.activeElement as HTMLButtonElement);
    const step = e.key === "ArrowDown" ? 1 : -1;
    items[(at + step + items.length) % items.length]?.focus();
  }

  $effect(() => {
    menuEl?.querySelector("button")?.focus();
  });

  // Follow the PC, also when the lines for it arrive only after the PC itself
  // (machine change, jump out of the listed range). Other refreshes of the same
  // range leave the scroll position alone.
  const firstAddress = $derived(lines[0]?.address);
  let shownFirst: number | undefined;
  $effect(() => {
    pc;
    const newRange = firstAddress !== shownFirst;
    shownFirst = firstAddress;
    if (!scrollContainer) return;
    const el = scrollContainer.querySelector(".line.pc");
    el?.scrollIntoView({ block: "nearest", behavior: running || newRange ? "auto" : "smooth" });
  });

  // Jump target from the breakpoint list or the trace: show it and mark it for a moment.
  $effect(() => {
    const target = focus;
    if (!target) return;
    marked = target.addr;
    void tick().then(() => {
      scrollContainer?.querySelector(".line.marked")?.scrollIntoView({ block: "center" });
    });
    const timer = setTimeout(() => (marked = null), 1500);
    return () => clearTimeout(timer);
  });
</script>

<svelte:window
  onclick={closeMenu}
  onkeydown={(e) => {
    if (menu && e.key === "Escape") closeMenu();
  }}
/>

<div class="panel disasm-panel panel-primary">
  <div class="panel-header">
    <span class="ph-title"><span class="accent-dot"></span>{$t("disasm.title")}</span>
    <button class="hdr-btn" onclick={onShowPc} title={$t("disasm.showPc")} aria-label={$t("disasm.showPc")}>
      <Icon name="target" size={14} />
    </button>
  </div>
  <div class="panel-body lines" bind:this={scrollContainer}>
    {#each lines as line}
      <!-- svelte-ignore a11y_no_static_element_interactions -->
      <div
        class="line"
        class:pc={line.address === pc}
        class:has-bp={breakpoints.has(line.address)}
        class:marked={line.address === marked}
        oncontextmenu={(e) => openMenu(line.address, e)}
      >
        <button
          class="bp"
          onclick={() => onToggleBreakpoint(line.address)}
          title={$t("disasm.breakpoint")}
          aria-label={$t("disasm.breakpoint")}
          aria-pressed={breakpoints.has(line.address)}
        >
          <span class="dot"></span>
        </button>
        <span class="addr mono">{fmtAddr(line.address)}</span>
        <span class="bytes mono">{fmtBytes(line.bytes)}</span>
        <span class="text mono">{line.text}</span>
      </div>
    {/each}
  </div>
</div>

{#if menu}
  <div
    class="ctx-menu"
    style="left: {menu.x}px; top: {menu.y}px;"
    role="menu"
    tabindex="-1"
    bind:this={menuEl}
    onkeydown={onMenuKeydown}
  >
    <button role="menuitem" onclick={() => handleAction("bp")}>
      {$t("disasm.ctxBreakpoint")}
    </button>
    <button role="menuitem" onclick={() => handleAction("pc")}>
      {$t("disasm.ctxSetPc")}
    </button>
    <button role="menuitem" onclick={() => handleAction("run")} disabled={running}>
      {$t("disasm.ctxRunTo")}
    </button>
  </div>
{/if}

<style>
  .disasm-panel {
    flex: 1;
    min-width: 0;
    height: 100%;
    min-height: 0;
  }

  .lines {
    padding: 4px 0;
  }

  .line {
    display: grid;
    grid-template-columns: 22px 54px minmax(64px, 104px) 1fr;
    gap: 8px;
    padding: 1px 12px;
    font-size: 12px;
    align-items: center;
    border-left: 2px solid transparent;
    min-height: var(--row-h);
    /* Keep a few rows of context above and below the PC while stepping. */
    scroll-margin-block: calc(var(--row-h) * 3);
    transition: background var(--motion-fast) ease;
  }

  .line:hover {
    background: var(--bg-hover);
  }

  .line.pc {
    background: var(--pc-highlight);
    border-left-color: var(--pc-border);
  }

  .line.marked {
    background: var(--info-soft);
    border-left-color: var(--info);
  }

  .line.pc .text {
    color: var(--accent);
    font-weight: 600;
  }

  .line.pc .addr {
    color: var(--accent);
  }

  .bp .dot {
    width: 9px;
    height: 9px;
    border: 1.5px solid currentColor;
    border-radius: 50%;
  }

  .line.has-bp .bp {
    color: var(--danger);
  }

  .line.has-bp .bp .dot {
    background: currentColor;
  }

  .bp {
    background: none;
    border: none;
    padding: 0;
    color: var(--text-faint);
    width: 20px;
    height: 20px;
    display: inline-flex;
    align-items: center;
    justify-content: center;
  }

  .bp:hover {
    color: var(--danger);
  }

  .bp:focus-visible {
    outline: 2px solid var(--accent-dim);
    outline-offset: 2px;
  }

  .addr {
    color: var(--text-faint);
  }

  .bytes {
    color: var(--amber);
    opacity: 0.85;
    font-size: 11px;
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
  }

  .text {
    color: var(--text);
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
  }

  .ctx-menu {
    position: fixed;
    z-index: 3000;
    min-width: 180px;
    background: var(--bg-2);
    border: 1px solid var(--border-strong);
    border-radius: var(--radius-sm);
    box-shadow: var(--shadow-pop);
    padding: 4px;
    display: flex;
    flex-direction: column;
    gap: 2px;
    transform-origin: top left;
    animation: ctxIn var(--motion-normal) var(--ease-tactile);
  }

  @keyframes ctxIn {
    from {
      opacity: 0;
      transform: scale(0.94);
    }
    to {
      opacity: 1;
      transform: scale(1);
    }
  }

  .ctx-menu button {
    text-align: left;
    padding: 6px 10px;
    font-size: 12px;
    background: transparent;
    border: none;
    border-radius: 4px;
    color: var(--text);
  }

  .ctx-menu button:hover:not(:disabled) {
    background: var(--bg-hover);
  }
</style>