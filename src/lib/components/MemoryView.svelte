<script lang="ts">
  import { tick } from "svelte";
  import { t } from "../i18n";
  import Icon from "./Icon.svelte";
  import { toHex } from "../format";

  let {
    address,
    bytes,
    followPc = $bindable(false),
    watchpoints,
    onGoto,
    onEdit,
    onToggleWatchpoint,
    onClose,
  }: {
    address: number;
    bytes: number[];
    followPc?: boolean;
    watchpoints: Set<number>;
    onGoto: (addr: number) => void;
    onEdit: (addr: number, value: number) => void;
    onToggleWatchpoint: (addr: number) => void;
    onClose?: () => void;
  } = $props();

  let gotoInput = $state("0100");
  let gotoEl: HTMLInputElement | undefined = $state();
  let gridEl: HTMLDivElement | undefined = $state();
  let colsPerRow = $state(16);

  let changedAddrs = $state<Set<number>>(new Set());
  let prevBytes: Record<number, number> = {};
  const clearTimers = new Map<number, ReturnType<typeof setTimeout>>();

  $effect(() => {
    gotoInput = toHex(address, 4);
  });

  $effect(() => {
    address;
    prevBytes = {};
    changedAddrs = new Set();
    for (const t of clearTimers.values()) clearTimeout(t);
    clearTimers.clear();
  });

  $effect(() => {
    address;
    bytes;
    let dirty = false;
    const next = new Set(changedAddrs);
    for (let i = 0; i < bytes.length; i++) {
      const addr = address + i;
      const v = bytes[i];
      if (addr in prevBytes && prevBytes[addr] !== v) {
        next.add(addr);
        dirty = true;
        const prev = clearTimers.get(addr);
        if (prev) clearTimeout(prev);
        clearTimers.set(
          addr,
          setTimeout(() => {
            changedAddrs = new Set([...changedAddrs].filter((a) => a !== addr));
            clearTimers.delete(addr);
          }, 600),
        );
      }
      prevBytes[addr] = v;
    }
    if (dirty) changedAddrs = next;
  });

  $effect(() => {
    if (!gridEl) return;
    const ro = new ResizeObserver((entries) => {
      const w = entries[0]?.contentRect.width ?? 640;
      colsPerRow = w < 500 ? 8 : 16;
    });
    ro.observe(gridEl);
    return () => ro.disconnect();
  });

  $effect(() => () => {
    for (const t of clearTimers.values()) clearTimeout(t);
    clearTimers.clear();
  });

  /** Last address a full 256-byte page can start at. */
  const LAST_PAGE = 0xff00;

  function handleGoto() {
    const text = gotoInput.trim().replace(/^\$/, "");
    const parsed = /^[0-9a-f]{1,4}$/i.test(text) ? parseInt(text, 16) : NaN;
    gotoInput = toHex(Number.isNaN(parsed) ? address : parsed, 4);
    if (!Number.isNaN(parsed) && parsed !== address) onGoto(parsed);
    // Still focused after Enter: select the text so the next address replaces it.
    void tick().then(() => {
      if (document.activeElement === gotoEl) gotoEl?.select();
    });
  }

  function page(delta: number) {
    onGoto(Math.min(LAST_PAGE, Math.max(0, address + delta)));
  }

  function handleEdit(addr: number, old: number, event: Event) {
    const input = event.target as HTMLInputElement;
    if (/^[0-9a-f]{1,2}$/i.test(input.value.trim())) {
      onEdit(addr, parseInt(input.value, 16));
    } else {
      input.value = toHex(old, 2);
    }
  }

  function handleContextMenu(addr: number, e: MouseEvent) {
    e.preventDefault();
    onToggleWatchpoint(addr);
  }

  function isChanged(addr: number): boolean {
    return changedAddrs.has(addr);
  }

  const rows = $derived.by(() => {
    const cols = colsPerRow;
    const result: { addr: number; cells: number[]; ascii: string }[] = [];
    for (let i = 0; i < bytes.length; i += cols) {
      const cells = bytes.slice(i, i + cols);
      const ascii = cells
        .map((b) => {
          const c = b & 0x7f;
          return c >= 0x20 && c < 0x7f ? String.fromCharCode(c) : "·";
        })
        .join("");
      result.push({ addr: address + i, cells, ascii });
    }
    return result;
  });

  const colIndices = $derived(Array.from({ length: colsPerRow }, (_, i) => i));
  const bytesGridStyle = $derived(`grid-template-columns: repeat(${colsPerRow}, minmax(0, 1fr))`);
</script>

<div class="panel memory-panel panel-primary">
  <div class="panel-header">
    <span class="ph-title"><span class="accent-dot"></span>{$t("memory.title")}</span>
    <div class="header-right">
      <label class="follow-toggle" title={$t("memory.followPcHint")}>
        <input type="checkbox" bind:checked={followPc} />
        {$t("memory.followPc")}
      </label>
      <div class="goto">
        <button class="hdr-btn" onclick={() => page(-256)} disabled={address === 0} title={$t("memory.prevPage")} aria-label={$t("memory.prevPage")}>
          <Icon name="chevron-left" size={13} />
        </button>
        <input
          bind:this={gotoEl}
          bind:value={gotoInput}
          class="mono"
          onchange={handleGoto}
          onfocus={(e) => e.currentTarget.select()}
          title={$t("memory.gotoHint")}
          aria-label={$t("memory.goto")}
          maxlength="5"
          spellcheck="false"
        />
        <button class="hdr-btn" onclick={() => page(256)} disabled={address >= LAST_PAGE} title={$t("memory.nextPage")} aria-label={$t("memory.nextPage")}>
          <Icon name="chevron-right" size={13} />
        </button>
      </div>
      {#if onClose}
        <button class="hdr-btn" onclick={onClose} title={$t("panels.close")} aria-label={$t("panels.close")}>
          <Icon name="close" size={13} />
        </button>
      {/if}
    </div>
  </div>
  <div class="panel-body hex-grid" bind:this={gridEl} style:--cols={colsPerRow}>
    <div class="row header">
      <span class="addr-col">{$t("memory.address")}</span>
      <span class="bytes-hdr" style={bytesGridStyle}>
        {#each colIndices as i}
          <span class="col-hdr">{i.toString(16).toUpperCase()}</span>
        {/each}
      </span>
      <span class="ascii-hdr">{$t("memory.ascii")}</span>
    </div>
    {#each rows as row}
      <div class="row">
        <span class="addr-col mono">{toHex(row.addr, 4)}</span>
        <span class="bytes" style={bytesGridStyle}>
          {#each row.cells as byte, i}
            {@const cellAddr = row.addr + i}
            <input
              class="cell mono"
              class:has-wp={watchpoints.has(cellAddr)}
              class:changed={isChanged(cellAddr)}
              value={toHex(byte, 2)}
              onchange={(e) => handleEdit(cellAddr, byte, e)}
              onfocus={(e) => e.currentTarget.select()}
              oncontextmenu={(e) => handleContextMenu(cellAddr, e)}
              title={`$${toHex(cellAddr, 4)} · ${$t("memory.watchpointHint")}`}
              aria-label={`$${toHex(cellAddr, 4)}`}
              maxlength="2"
              spellcheck="false"
            />
          {/each}
        </span>
        <span class="ascii mono">{row.ascii}</span>
      </div>
    {/each}
  </div>
</div>

<style>
  .memory-panel {
    height: 100%;
    min-height: 0;
  }

  .header-right {
    display: flex;
    align-items: center;
    gap: 10px;
  }

  .follow-toggle {
    display: flex;
    align-items: center;
    gap: 6px;
    font-size: 11px;
    font-weight: 400;
    text-transform: none;
    letter-spacing: 0;
    white-space: nowrap;
    color: var(--text-dim);
    cursor: pointer;
  }

  .goto {
    display: flex;
    align-items: center;
    gap: 2px;
  }

  .goto input {
    width: 52px;
    padding: 3px 6px;
    font-size: 11px;
    text-align: center;
  }

  .hex-grid {
    padding: 6px 8px;
    overflow: auto;
    font-size: 12px;
  }

  .row {
    display: grid;
    /* The ASCII column is exactly as wide as its characters (1px letter spacing). */
    grid-template-columns: 34px minmax(0, 1fr) calc(var(--cols) * (1ch + 1px));
    gap: 10px;
    font-family: var(--font-mono);
    font-size: 11px;
    align-items: center;
    height: var(--row-h);
  }

  .row.header {
    position: sticky;
    top: -6px;
    z-index: 1;
    background: var(--bg-1);
    height: auto;
    margin-bottom: 4px;
    padding: 6px 0 4px;
    margin-top: -6px;
    border-bottom: 1px solid var(--border);
  }

  .bytes-hdr,
  .bytes {
    display: grid;
    gap: 2px;
    min-width: 0;
  }

  .addr-col {
    color: var(--text-faint);
    font-size: 11px;
  }

  .row.header > * {
    font-family: var(--font-ui);
    font-size: 10px;
  }

  .col-hdr {
    font-size: 10px;
    color: var(--text-faint);
    text-align: center;
  }

  .ascii-hdr {
    font-size: 10px;
    color: var(--text-faint);
    text-transform: uppercase;
    letter-spacing: 0.06em;
  }

  .cell {
    width: 100%;
    min-width: 0;
    padding: 1px 0;
    text-align: center;
    font-size: 11px;
    border: 1px solid transparent;
    background: transparent;
    color: var(--text);
    transition:
      background var(--motion-fast) ease,
      border-color var(--motion-fast) ease,
      color var(--motion-fast) ease;
  }

  .cell.has-wp {
    border-color: var(--amber);
    background: color-mix(in srgb, var(--amber) 12%, transparent);
    color: var(--amber);
  }

  .cell.changed {
    border-color: var(--changed);
    background: var(--changed-soft);
    color: var(--changed);
  }

  .cell:hover {
    border-color: var(--border);
  }

  .cell:focus {
    border-color: var(--accent-dim);
    color: var(--accent);
    background: var(--accent-soft);
  }

  .ascii {
    color: var(--text-dim);
    font-size: 11px;
    letter-spacing: 1px;
    white-space: pre;
    overflow: hidden;
  }
</style>
