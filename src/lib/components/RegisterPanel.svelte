<script lang="ts">
  import type { CpuState } from "../types";
  import { t } from "../i18n";
  import CollapseButton from "./CollapseButton.svelte";
  import { fmtAddr, fmtByte, toHex } from "../format";

  type RegCell = { label: string; value: number; bits: 8 | 16; highlight?: boolean };

  let {
    cpu,
    collapsed = false,
    onToggleCollapse,
    onSetRegister,
    onToggleFlag,
  }: {
    cpu: CpuState | null;
    collapsed?: boolean;
    onToggleCollapse?: () => void;
    onSetRegister: (register: string, value: number) => void;
    onToggleFlag: (flag: string) => void;
  } = $props();

  let editing: { name: string; bits: 8 | 16; raw: string } | null = $state(null);
  let editInput: HTMLInputElement | undefined = $state();

  $effect(() => {
    if (editing && editInput) {
      editInput.focus();
      editInput.select();
    }
  });

  const isHd6309 = $derived(cpu?.variant === "hd6309");

  // Rows of three: accumulators, then the 16-bit registers, PC last.
  const regs: RegCell[] = $derived.by(() => {
    if (!cpu) return [];
    const r8 = (label: string, value: number): RegCell => ({ label, value, bits: 8 });
    const r16 = (label: string, value: number): RegCell => ({ label, value, bits: 16 });
    const w = cpu.w ?? 0;
    return [
      r8("A", cpu.a),
      r8("B", cpu.b),
      r8("DP", cpu.dp),
      ...(isHd6309 ? [r8("E", w >> 8), r8("F", w & 0xff), r8("MD", cpu.mode_reg ?? 0)] : []),
      r16("D", cpu.d),
      ...(isHd6309 ? [r16("W", w), r16("V", cpu.v ?? 0)] : []),
      r16("X", cpu.x),
      r16("Y", cpu.y),
      r16("U", cpu.u),
      r16("S", cpu.s),
      { ...r16("PC", cpu.pc), highlight: true },
    ];
  });

  // Bit order of the CC register (bit 7 first), as in the 6809 documentation.
  const flags = $derived(
    cpu
      ? [
          { label: "E", on: cpu.flags.e },
          { label: "F", on: cpu.flags.f },
          { label: "H", on: cpu.flags.h },
          { label: "I", on: cpu.flags.i },
          { label: "N", on: cpu.flags.n },
          { label: "Z", on: cpu.flags.z },
          { label: "V", on: cpu.flags.v },
          { label: "C", on: cpu.flags.c },
        ]
      : []
  );

  function startEdit(name: string, value: number, bits: 8 | 16) {
    const raw = toHex(value, bits === 8 ? 2 : 4);
    editing = { name, bits, raw };
  }

  function commitEdit() {
    if (!editing) return;
    const parsed = parseInt(editing.raw.replace(/^\$/, ""), 16);
    const max = editing.bits === 8 ? 0xff : 0xffff;
    if (!isNaN(parsed) && parsed >= 0 && parsed <= max) {
      onSetRegister(editing.name, parsed);
    }
    editing = null;
  }

  function cancelEdit() {
    editing = null;
  }

  function handleEditKeydown(e: KeyboardEvent) {
    if (e.key === "Enter") {
      e.preventDefault();
      commitEdit();
    } else if (e.key === "Escape") {
      cancelEdit();
    }
  }

  // Change-highlighting: flash registers whose value changed.
  let changed = $state<Set<string>>(new Set());
  let prevValues: Record<string, number> = {};
  let clearTimers: Record<string, ReturnType<typeof setTimeout>> = {};

  $effect(() => {
    if (!cpu) return;
    const cur: Record<string, number> = {
      A: cpu.a, B: cpu.b, DP: cpu.dp, D: cpu.d, X: cpu.x, Y: cpu.y, U: cpu.u, S: cpu.s, PC: cpu.pc,
    };
    if (isHd6309) {
      cur.W = cpu.w ?? 0; cur.V = cpu.v ?? 0; cur.E = (cpu.w ?? 0) >> 8; cur.F = (cpu.w ?? 0) & 0xff; cur.MD = cpu.mode_reg ?? 0;
    }
    let dirty = false;
    const next = new Set(changed);
    for (const [k, v] of Object.entries(cur)) {
      if (k in prevValues && prevValues[k] !== v) {
        next.add(k);
        dirty = true;
        if (clearTimers[k]) clearTimeout(clearTimers[k]);
        clearTimers[k] = setTimeout(() => {
          changed = new Set([...changed].filter((c) => c !== k));
          delete clearTimers[k];
        }, 600);
      }
      prevValues[k] = v;
    }
    if (dirty) changed = next;
  });

  $effect(() => () => {
    for (const t of Object.values(clearTimers)) clearTimeout(t);
  });

  function isChanged(label: string): boolean {
    return changed.has(label);
  }
</script>

<div class="panel register-panel panel-primary" class:collapsed>
  <div class="panel-header">
    <span class="ph-title">
      <span class="accent-dot"></span>
      {$t("registers.title")}
    </span>
    {#if onToggleCollapse}
      <CollapseButton {collapsed} onclick={onToggleCollapse} />
    {/if}
  </div>
  <div class="panel-body">
    {#if cpu}
      <div class="reg-grid">
        {#each regs as reg (reg.label)}
          <div
            class="reg-cell"
            class:highlight={reg.highlight}
            class:changed={isChanged(reg.label)}
            class:wide={reg.highlight && isHd6309}
          >
            <span class="label">{reg.label}</span>
            {#if editing?.name === reg.label}
              <input
                class="value mono edit-input"
                bind:this={editInput}
                bind:value={editing.raw}
                onkeydown={handleEditKeydown}
                onblur={commitEdit}
                aria-label={reg.label}
                maxlength={reg.bits === 8 ? 3 : 5}
                spellcheck="false"
              />
            {:else}
              <button
                class="value mono reg-btn"
                onclick={() => startEdit(reg.label, reg.value, reg.bits)}
                title={`${$t("registers.editHint")} · ${$t("registers.dec")}: ${reg.value}`}
              >{reg.bits === 8 ? fmtByte(reg.value) : fmtAddr(reg.value)}</button>
            {/if}
          </div>
        {/each}
      </div>
      <div class="flags">
        <span class="cc" title={$t("registers.cc")}>
          <span class="label">CC</span>
          <span class="mono cc-value">{fmtByte(cpu.cc)}</span>
        </span>
        {#each flags as flag (flag.label)}
          <button
            class="flag"
            class:on={flag.on}
            onclick={() => onToggleFlag(flag.label)}
            aria-pressed={flag.on}
            aria-label={$t(`flags.${flag.label.toLowerCase()}`)}
            title={`${$t(`flags.${flag.label.toLowerCase()}`)} · ${$t("registers.toggleFlag")}`}
          >{flag.label}</button>
        {/each}
      </div>
    {/if}
  </div>
</div>

<style>
  .register-panel {
    min-width: 0;
    height: 100%;
    min-height: 0;
    display: flex;
    flex-direction: column;
  }

  .register-panel.collapsed .panel-body {
    display: none;
  }

  .register-panel .panel-body {
    flex: 1;
    min-height: 0;
    overflow: auto;
    padding: 8px;
  }

  .reg-grid {
    display: grid;
    grid-template-columns: repeat(3, minmax(0, 1fr));
    gap: 4px;
  }

  .reg-cell {
    display: flex;
    align-items: center;
    justify-content: space-between;
    gap: 4px;
    height: 26px;
    padding: 0 7px;
    background: var(--bg-0);
    border: 1px solid var(--border);
    border-radius: var(--radius-sm);
  }

  .reg-cell.wide {
    grid-column: span 2;
  }

  .reg-cell:hover {
    border-color: var(--border-strong);
  }

  .reg-cell.highlight {
    border-color: var(--accent-line);
    background: var(--accent-soft);
  }

  .reg-cell.highlight .value {
    color: var(--accent);
  }

  .reg-cell.changed {
    border-color: var(--changed);
    animation: regFlash var(--motion-slow) var(--ease-exit);
  }

  .reg-cell.changed .value {
    color: var(--changed);
  }

  @keyframes regFlash {
    0% { background: var(--changed-soft); }
    100% { background: var(--bg-0); }
  }

  .label {
    font-size: 10px;
    font-weight: 600;
    color: var(--text-faint);
    letter-spacing: 0.04em;
  }

  .value {
    font-size: 12.5px;
    color: var(--amber);
  }

  .reg-btn {
    flex: 1;
    height: 100%;
    background: none;
    border: none;
    padding: 0;
    text-align: right;
    cursor: text;
    font-family: var(--font-mono);
  }

  .reg-btn:hover:not(:disabled) {
    background: none;
    color: var(--accent);
  }

  .edit-input {
    flex: 1;
    min-width: 0;
    width: 100%;
    padding: 1px 4px;
    font-size: 12px;
    text-align: right;
  }

  .flags {
    display: grid;
    grid-template-columns: auto repeat(8, minmax(0, 1fr));
    align-items: center;
    gap: 3px;
    margin-top: 6px;
  }

  .cc {
    display: flex;
    flex-direction: column;
    gap: 1px;
    padding: 0 6px 0 2px;
    line-height: 1.1;
  }

  .cc-value {
    font-size: 11px;
    color: var(--text-dim);
  }

  .flag {
    height: 24px;
    display: flex;
    align-items: center;
    justify-content: center;
    font-family: var(--font-mono);
    font-size: 11px;
    font-weight: 600;
    border-radius: 4px;
    background: var(--flag-off);
    color: var(--text-faint);
    border: 1px solid var(--border);
    /* No colour transition: while running the flags change faster than a fade
       ends, and the chips would lag behind the CC value next to them. */
    transition: none;
    padding: 0;
    cursor: pointer;
  }

  .flag.on {
    background: var(--accent-soft);
    color: var(--flag-on);
    border-color: var(--accent-line);
  }

  .flag:hover:not(:disabled) {
    border-color: var(--accent-dim);
  }
</style>
