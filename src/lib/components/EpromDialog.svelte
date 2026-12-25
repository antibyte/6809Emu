<script lang="ts">
  import { untrack } from "svelte";
  import { fade, scale } from "svelte/transition";
  import * as api from "../api";
  import { confirmRequest } from "../confirm";
  import { fmtAddr } from "../format";
  import { locale, t } from "../i18n";
  import { isReloadKey } from "../shortcuts";
  import type { EpromError, EpromPort, EpromPreview, EpromProgress, EpromRequest } from "../types";
  import Icon from "./Icon.svelte";

  let {
    open,
    source,
    onClose,
  }: {
    open: boolean;
    /** Text of the assembler editor. */
    source: string;
    onClose: () => void;
  } = $props();

  /** Types and sizes as in the crate `eprom-emu`. */
  const EPROMS: [name: string, size: number][] = [
    ["2716", 0x0800],
    ["2732", 0x1000],
    ["2764", 0x2000],
    ["28C64", 0x2000],
    ["27128", 0x4000],
    ["27256", 0x8000],
    ["28C256", 0x8000],
    ["27512", 0x10000],
  ];
  const STORAGE_KEY = "epromUpload";
  const sizeOf = (name: string) => EPROMS.find(([n]) => n === name)?.[1] ?? 0;

  /** The choices of the last upload; whatever does not fit falls back to the default. */
  function loadSettings() {
    let saved: Record<string, unknown> = {};
    try {
      saved = JSON.parse(localStorage.getItem(STORAGE_KEY) ?? "{}") ?? {};
    } catch {
      // Unreadable: start with the defaults.
    }
    const eprom = sizeOf(String(saved.eprom)) ? String(saved.eprom) : "27256";
    const highest = 0x10000 - sizeOf(eprom);
    const base = Number(saved.base ?? NaN);
    return {
      port: typeof saved.port === "string" ? saved.port : "",
      eprom,
      base: Number.isInteger(base) && base >= 0 && base <= highest ? base : highest,
      from: saved.from === "program" ? ("program" as const) : ("memory" as const),
      save: saved.save === true,
      autoload: saved.autoload !== false,
    };
  }

  let settings = $state(loadSettings());
  let baseText = $state("");
  let ports = $state.raw<EpromPort[]>([]);
  let portsLoaded = $state(false);
  let preview = $state.raw<EpromPreview | null>(null);
  let previewError = $state.raw<EpromError | null>(null);
  let sending = $state(false);
  let cancelling = $state(false);
  let progress = $state.raw<EpromProgress | null>(null);
  let result = $state.raw<{ firmware: string } | { error: EpromError } | null>(null);
  let panel: HTMLDivElement | undefined = $state();

  const size = $derived(sizeOf(settings.eprom));
  const request = $derived<EpromRequest>({
    eprom: settings.eprom,
    base: settings.base,
    source: settings.from === "program" ? source : null,
  });
  const noArduino = $derived(portsLoaded && !ports.some((p) => p.likely));
  const percent = $derived(
    progress?.step === "sending" && progress.total ? Math.round((100 * progress.done) / progress.total) : null,
  );
  const number = (n: number) => n.toLocaleString($locale);

  function fill(key: string, values: Record<string, string>): string {
    return Object.entries(values).reduce((text, [name, value]) => text.replace(`{${name}}`, value), $t(key));
  }

  function asError(e: unknown): EpromError {
    return typeof e === "object" && e !== null && "code" in e
      ? (e as EpromError)
      : { code: "io", detail: String(e) };
  }

  const errorText = (e: EpromError) => fill(`eprom.error.${e.code}`, { detail: e.detail });

  async function refreshPorts() {
    try {
      ports = await api.epromPorts();
    } catch {
      ports = [];
    }
    portsLoaded = true;
    if (ports.some((p) => p.name === settings.port)) return;
    // Only an obvious candidate is chosen; other devices must not get data by accident.
    const likely = ports.filter((p) => p.likely);
    settings.port = likely.length === 1 ? likely[0].name : "";
  }

  function changeEprom() {
    settings.base = 0x10000 - size;
    showBase();
  }

  function changeBase() {
    const text = baseText.trim().replace(/^(\$|0x)/i, "");
    const value = /^[0-9a-f]+$/i.test(text) ? parseInt(text, 16) : NaN;
    if (value + size <= 0x10000) settings.base = value;
    showBase();
  }

  function showBase() {
    baseText = fmtAddr(settings.base);
  }

  function close() {
    if (!sending) onClose();
  }

  async function send() {
    if (sending || !settings.port || !preview) return;
    localStorage.setItem(STORAGE_KEY, JSON.stringify(settings));
    sending = true;
    cancelling = false;
    progress = null;
    result = null;
    let stopListening = () => {};
    try {
      stopListening = await api.onEpromProgress((p) => (progress = p));
      const firmware = await api.epromUpload(settings.port, request, settings.save, settings.autoload);
      result = { firmware };
    } catch (e) {
      result = { error: asError(e) };
    } finally {
      stopListening();
      sending = false;
    }
  }

  function cancel() {
    cancelling = true;
    void api.epromCancel();
  }

  function onWindowKeydown(e: KeyboardEvent) {
    if (!open || $confirmRequest) return;
    if (isReloadKey(e)) e.preventDefault();
    if (e.key === "Escape") {
      e.preventDefault();
      close();
    }
    if (e.key === "Tab") keepFocus(e);
    // Neither the app shortcuts nor the emulated keyboard react meanwhile.
    e.stopPropagation();
  }

  function keepFocus(e: KeyboardEvent) {
    const items = panel?.querySelectorAll<HTMLElement>("button:enabled, input:enabled, select:enabled");
    if (!items?.length) return;
    const first = items[0];
    const last = items[items.length - 1];
    const inside = panel?.contains(document.activeElement) && document.activeElement !== panel;
    if (e.shiftKey && (!inside || document.activeElement === first)) {
      e.preventDefault();
      last.focus();
    } else if (!e.shiftKey && (!inside || document.activeElement === last)) {
      e.preventDefault();
      first.focus();
    }
  }

  $effect(() => {
    if (!open) return;
    const before = document.activeElement as HTMLElement | null;
    portsLoaded = false;
    untrack(showBase);
    untrack(() => void refreshPorts());
    const id = window.setTimeout(() => panel?.focus(), 0);
    return () => {
      window.clearTimeout(id);
      before?.focus?.();
    };
  });

  // What would be sent, again after every change.
  $effect(() => {
    if (!open) return;
    let current = true;
    result = null;
    api.epromPreview(request).then(
      (p) => {
        if (current) [preview, previewError] = [p, null];
      },
      (e) => {
        if (current) [preview, previewError] = [null, asError(e)];
      },
    );
    return () => {
      current = false;
    };
  });
</script>

<svelte:window onkeydowncapture={onWindowKeydown} />

{#if open}
  <!-- svelte-ignore a11y_click_events_have_key_events -->
  <div class="backdrop" role="presentation" transition:fade={{ duration: 120 }} onclick={close}>
    <div
      class="overlay"
      role="dialog"
      aria-modal="true"
      aria-labelledby="eprom-title"
      tabindex="-1"
      bind:this={panel}
      transition:scale={{ duration: 160, start: 0.96 }}
      onclick={(e) => e.stopPropagation()}
    >
      <header>
        <h2 id="eprom-title"><Icon name="chip" size={15} /> {$t("eprom.title")}</h2>
        <button class="icon-btn" onclick={close} disabled={sending} aria-label={$t("eprom.close")} title={$t("eprom.close")}>
          <Icon name="close" size={14} />
        </button>
      </header>

      <div class="body">
        <p class="intro">{$t("eprom.intro")}</p>

        <fieldset disabled={sending}>
          <label for="eprom-port">{$t("eprom.port")}</label>
          <div class="row">
            <select id="eprom-port" bind:value={settings.port}>
              <option value="" disabled>{$t(ports.length ? "eprom.choosePort" : "eprom.noPort")}</option>
              {#each ports as port (port.name)}
                <option value={port.name}>{port.label ? `${port.name} – ${port.label}` : port.name}</option>
              {/each}
            </select>
            <button class="icon-btn" onclick={refreshPorts} aria-label={$t("eprom.refresh")} title={$t("eprom.refresh")}>
              <Icon name="reset" size={13} />
            </button>
          </div>
          {#if noArduino}<p class="hint wide">{$t("eprom.noArduino")}</p>{/if}

          <span class="label" id="eprom-from">{$t("eprom.data")}</span>
          <div class="choices" role="radiogroup" aria-labelledby="eprom-from">
            <label><input type="radio" value="memory" bind:group={settings.from} /> {$t("eprom.fromMemory")}</label>
            <label><input type="radio" value="program" bind:group={settings.from} /> {$t("eprom.fromProgram")}</label>
          </div>

          <label for="eprom-type">{$t("eprom.type")}</label>
          <select id="eprom-type" bind:value={settings.eprom} onchange={changeEprom}>
            {#each EPROMS as [name, bytes] (name)}
              <option value={name}>{name} – {bytes / 1024} KB</option>
            {/each}
          </select>

          <label for="eprom-base">{$t("eprom.base")}</label>
          <div class="row">
            <input id="eprom-base" class="mono" bind:value={baseText} onchange={changeBase} maxlength="6" spellcheck="false" disabled={size === 0x10000} />
            <span class="until mono">– {fmtAddr(settings.base + size - 1)}</span>
          </div>

          <span class="label">{$t("eprom.device")}</span>
          <div class="choices">
            <label><input type="checkbox" bind:checked={settings.save} /> {$t("eprom.save")}</label>
            <label class:off={!settings.save}>
              <input type="checkbox" bind:checked={settings.autoload} disabled={!settings.save} /> {$t("eprom.autoload")}
            </label>
          </div>
        </fieldset>

        <div class="status" aria-live="polite">
          {#if sending}
            <p>
              {cancelling ? $t("eprom.cancelling") : $t(`eprom.step.${progress?.step ?? "connecting"}`)}
              {#if percent !== null}<span class="mono">{percent} %</span>{/if}
            </p>
            <div class="bar" role="progressbar" aria-label={$t("eprom.title")} aria-valuemin="0" aria-valuemax="100" aria-valuenow={percent ?? undefined}>
              <div class="fill" class:waiting={percent === null} style:width={percent === null ? undefined : `${percent}%`}></div>
            </div>
          {:else if result && "error" in result}
            <p class="error" role="alert">{errorText(result.error)}</p>
          {:else if result}
            <p class="ok"><Icon name="check" size={13} /> {fill("eprom.done", { firmware: result.firmware })}</p>
            <p class="hint">{$t("eprom.doneHint")}</p>
          {:else if previewError}
            <p class="error" role="alert">{errorText(previewError)}</p>
          {:else if preview}
            <p>
              {#if settings.from === "program"}
                {fill("eprom.used", { used: number(preview.used), size: number(preview.size) })}
              {:else}
                {fill("eprom.all", { size: number(preview.size) })}
              {/if}
              {#if preview.reset_vector !== null}
                {fill("eprom.resetVector", { address: fmtAddr(preview.reset_vector) })}
              {/if}
            </p>
            {#if preview.first_outside !== null}
              <p class="warn">
                {fill("eprom.outside", { count: number(preview.outside), address: fmtAddr(preview.first_outside) })}
              </p>
            {/if}
            {#if preview.reset_vector === 0xffff || preview.reset_vector === 0}
              <p class="warn">{$t("eprom.noResetVector")}</p>
            {/if}
          {/if}
        </div>
      </div>

      <footer>
        {#if sending}
          <button onclick={cancel} disabled={cancelling}>{$t("eprom.cancel")}</button>
        {:else}
          <button onclick={close}>{$t("eprom.close")}</button>
        {/if}
        <button class="primary" onclick={send} disabled={sending || !settings.port || !preview}>
          <Icon name="export" size={13} />
          {$t("eprom.send")}
        </button>
      </footer>
    </div>
  </div>
{/if}

<style>
  .backdrop {
    position: fixed;
    inset: 0;
    z-index: 4100;
    display: flex;
    align-items: center;
    justify-content: center;
    padding: 24px;
    background: rgba(4, 8, 12, 0.66);
    backdrop-filter: blur(6px);
  }

  .overlay {
    width: min(540px, 96vw);
    max-height: 100%;
    display: flex;
    flex-direction: column;
    background: var(--bg-1);
    border: 1px solid var(--border-strong);
    border-radius: var(--radius-lg);
    box-shadow: var(--shadow-pop);
    overflow: hidden;
    outline: none;
  }

  header,
  footer {
    flex: none;
    display: flex;
    align-items: center;
    padding: 12px 16px;
    background: var(--bg-2);
  }

  header {
    justify-content: space-between;
    border-bottom: 1px solid var(--border);
  }

  footer {
    justify-content: flex-end;
    gap: 8px;
    border-top: 1px solid var(--border);
  }

  h2 {
    display: inline-flex;
    align-items: center;
    gap: 8px;
    font-size: 13px;
    font-weight: 600;
    text-transform: uppercase;
    letter-spacing: 0.08em;
  }

  h2 :global(.icon) {
    color: var(--accent);
  }

  .icon-btn {
    flex: none;
    display: inline-flex;
    align-items: center;
    justify-content: center;
    width: 28px;
    height: 28px;
    padding: 0;
  }

  .body {
    padding: 16px;
    display: flex;
    flex-direction: column;
    gap: 14px;
    overflow-y: auto;
    font-size: 12.5px;
    line-height: 1.5;
  }

  .intro,
  .hint {
    color: var(--text-dim);
  }

  .hint {
    font-size: 11.5px;
  }

  fieldset {
    display: grid;
    grid-template-columns: max-content minmax(0, 1fr);
    gap: 10px 14px;
    align-items: center;
    margin: 0;
    padding: 0;
    border: 0;
  }

  fieldset > label,
  .label {
    color: var(--text-dim);
  }

  .label {
    align-self: start;
  }

  .wide {
    grid-column: 2;
    margin-top: -4px;
  }

  .row {
    display: flex;
    align-items: center;
    gap: 8px;
  }

  select {
    width: 100%;
    min-width: 0;
  }

  #eprom-base {
    width: 72px;
  }

  .until {
    color: var(--text-dim);
  }

  .choices {
    display: flex;
    flex-direction: column;
    gap: 6px;
  }

  .choices label {
    display: flex;
    align-items: center;
    gap: 8px;
    cursor: pointer;
  }

  .choices label.off {
    color: var(--text-faint);
    cursor: default;
  }

  /* Like the checkboxes in app.css. */
  input[type="radio"] {
    appearance: none;
    flex: none;
    width: 15px;
    height: 15px;
    margin: 0;
    padding: 0;
    border-color: var(--text-faint);
    border-radius: 50%;
    cursor: pointer;
  }

  input[type="radio"]:hover:enabled {
    border-color: var(--accent);
  }

  input[type="radio"]:checked {
    border-color: var(--accent);
    background-image: radial-gradient(circle, var(--accent) 3.5px, transparent 4px);
  }

  input[type="radio"]:disabled {
    opacity: 0.45;
    cursor: not-allowed;
  }

  .status {
    display: flex;
    flex-direction: column;
    gap: 6px;
    min-height: 62px;
    padding: 10px 12px;
    background: var(--bg-0);
    border: 1px solid var(--border);
    border-radius: var(--radius);
  }

  .ok {
    display: flex;
    align-items: center;
    gap: 6px;
    color: var(--accent);
  }

  .warn {
    color: var(--amber);
  }

  .error {
    color: var(--danger);
    overflow-wrap: anywhere;
  }

  .bar {
    height: 6px;
    background: var(--bg-2);
    border-radius: 99px;
    overflow: hidden;
  }

  .fill {
    height: 100%;
    background: var(--accent);
    border-radius: 99px;
    transition: width 0.1s linear;
  }

  .fill.waiting {
    width: 40%;
    animation: waiting 1.2s ease-in-out infinite;
  }

  @keyframes waiting {
    from { transform: translateX(-100%); }
    to { transform: translateX(350%); }
  }
</style>
