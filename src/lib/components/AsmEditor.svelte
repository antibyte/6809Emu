<script lang="ts">
  import { onMount } from "svelte";
  import type { EditorView } from "@codemirror/view";
  import { t } from "../i18n";
  import { theme } from "../theme";
  import { ASM_EXAMPLES } from "../examples";
  import { createAsmEditor, setAsmEditorDoc, updateBreakpoints, type AsmEditorHandle } from "../codemirror/create-editor";
  import InstructionDocModal from "./InstructionDocModal.svelte";

  let {
    source = $bindable(),
    errors,
    assembling = false,
    onAssemble,
    onLoadExample,
    breakpointLines = $bindable(new Set<number>()),
    hasAddress = () => false,
    onToggleBreakpointLine = () => {},
  }: {
    source: string;
    errors: { line: number; message: string }[];
    assembling?: boolean;
    onAssemble: () => void;
    onLoadExample: (source: string, exampleId?: string) => void;
    breakpointLines?: Set<number>;
    hasAddress?: (line: number) => boolean;
    onToggleBreakpointLine?: (line: number) => void;
  } = $props();

  let editorHost: HTMLDivElement | undefined = $state();
  let editorView: EditorView | undefined = $state();
  let handle: AsmEditorHandle | undefined = $state();
  let helpMnemonic = $state<string | null>(null);

  function handleHelp(mnem: string) {
    helpMnemonic = mnem;
  }

  onMount(() => {
    if (!editorHost) return;
    handle = createAsmEditor({
      parent: editorHost,
      doc: source,
      theme: $theme,
      onChange: (value) => {
        source = value;
      },
      onAssemble: () => onAssemble(),
      onHelpMnemonic: handleHelp,
      hasAddress,
      onToggleBreakpointLine,
    });
    editorView = handle.view;
    return () => handle?.view.destroy();
  });

  $effect(() => {
    $theme;
    handle?.setTheme($theme);
  });

  $effect(() => {
    if (editorView && source !== editorView.state.doc.toString()) {
      setAsmEditorDoc(editorView, source);
    }
  });

  // Keep the reactive handlers and breakpoint markers in sync with props.
  $effect(() => {
    if (handle) {
      handle.handlers.hasAddress = hasAddress;
      handle.handlers.onToggleBreakpointLine = onToggleBreakpointLine;
    }
  });

  $effect(() => {
    if (editorView) {
      updateBreakpoints(editorView, breakpointLines);
    }
  });

  /** Put the cursor on a reported line and show it. */
  function gotoLine(line: number) {
    if (!editorView) return;
    const doc = editorView.state.doc;
    if (line < 1 || line > doc.lines) return;
    editorView.dispatch({ selection: { anchor: doc.line(line).from }, scrollIntoView: true });
    editorView.focus();
  }

  function handleExampleChange(e: Event) {
    const select = e.target as HTMLSelectElement;
    const id = select.value;
    if (!id) return;
    // The list is a command, not a state: the same example can be loaded again.
    select.value = "";
    const example = ASM_EXAMPLES.find((ex) => ex.id === id);
    if (example) {
      onLoadExample(example.source, example.id);
    }
  }
</script>

<div class="panel asm-panel panel-primary">
  <div class="panel-header">
    <span class="ph-title"><span class="accent-dot"></span>{$t("asm.title")}</span>
    <div class="header-actions">
      <select class="examples-select" onchange={handleExampleChange} aria-label={$t("examples.pick")}>
        <option value="">{$t("examples.pick")}</option>
        {#each ASM_EXAMPLES as ex}
          <option value={ex.id}>{$t(ex.labelKey)}</option>
        {/each}
      </select>
      <button class="primary assemble" onclick={onAssemble} disabled={assembling} title={$t("shortcuts.assemble")}>
        {#if assembling}
          <span class="spinner"></span>
        {/if}
        {$t("toolbar.assemble")}
      </button>
    </div>
  </div>
  <div class="panel-body editor-wrap">
    <div class="editor-host" bind:this={editorHost}></div>
    {#if errors.length > 0}
      <div class="errors" role="alert">
        <strong>{$t("asm.errors")} ({errors.length})</strong>
        {#each errors as err}
          <button class="error-line" onclick={() => gotoLine(err.line)} title={$t("asm.gotoLine")}>
            <span class="error-pos">{$t("asm.errorLine")} {err.line}</span>
            <span>{err.message}</span>
          </button>
        {/each}
      </div>
    {/if}
  </div>

  <InstructionDocModal
    open={!!helpMnemonic}
    mnemonic={helpMnemonic}
    onClose={() => (helpMnemonic = null)}
  />
</div>

<style>
  .asm-panel {
    flex: 1;
    min-width: 0;
    height: 100%;
    min-height: 0;
  }

  .header-actions {
    display: flex;
    align-items: center;
    justify-content: flex-end;
    gap: 6px;
    flex: 1;
    min-width: 0;
    text-transform: none;
    letter-spacing: 0;
  }

  .examples-select {
    flex: 0 1 170px;
    min-width: 0;
    height: 24px;
    padding: 0 24px 0 8px;
    font-size: 11.5px;
    text-overflow: ellipsis;
  }

  .assemble {
    flex-shrink: 0;
    height: 24px;
    padding: 0 12px;
    font-size: 11.5px;
  }

  .editor-wrap {
    display: flex;
    flex-direction: column;
    gap: 8px;
    height: 100%;
    padding: 0 !important;
  }

  .editor-host {
    flex: 1;
    min-height: 80px;
    overflow: hidden;
  }

  .editor-host :global(.cm-editor) {
    height: 100%;
  }

  .editor-host :global(.cm-scroller) {
    overflow: auto;
    padding: 8px 0;
  }

  .errors {
    margin: 0 12px 12px;
    background: var(--danger-soft);
    border: 1px solid var(--danger-line);
    border-radius: 6px;
    padding: 8px;
    font-size: 12px;
    color: var(--danger);
    max-height: 40%;
    overflow: auto;
    flex-shrink: 0;
  }

  .errors strong {
    padding: 0 4px;
  }

  .error-line {
    display: flex;
    gap: 10px;
    width: 100%;
    margin-top: 4px;
    padding: 4px;
    background: none;
    border: none;
    text-align: left;
    line-height: 1.35;
    font-family: var(--font-mono);
    font-size: 12px;
    color: var(--text);
  }

  .error-pos {
    flex-shrink: 0;
    color: var(--danger);
  }

  .spinner {
    display: inline-block;
    width: 10px;
    height: 10px;
    border: 2px solid transparent;
    border-top-color: currentColor;
    border-radius: 50%;
    animation: spin 0.6s linear infinite;
    margin-right: 6px;
    vertical-align: -1px;
  }

  @keyframes spin {
    to {
      transform: rotate(360deg);
    }
  }
</style>