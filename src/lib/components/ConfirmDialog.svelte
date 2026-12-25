<script lang="ts">
  import { fade, scale } from "svelte/transition";
  import { confirmRequest } from "../confirm";
  import { isReloadKey } from "../shortcuts";

  let panel: HTMLDivElement | undefined = $state();
  let cancelButton: HTMLButtonElement | undefined = $state();

  function onWindowKeydown(e: KeyboardEvent) {
    if (!$confirmRequest) return;
    if (isReloadKey(e)) e.preventDefault();
    if (e.key === "Escape") {
      e.preventDefault();
      $confirmRequest.answer(false);
    }
    if (e.key === "Tab") keepFocus(e);
    // Neither the app shortcuts nor the emulated keyboard react meanwhile.
    e.stopPropagation();
  }

  function keepFocus(e: KeyboardEvent) {
    if (!panel) return;
    const buttons = panel.querySelectorAll("button");
    const first = buttons[0];
    const last = buttons[buttons.length - 1];
    if (e.shiftKey && document.activeElement === first) {
      e.preventDefault();
      last.focus();
    } else if (!e.shiftKey && document.activeElement === last) {
      e.preventDefault();
      first.focus();
    }
  }

  $effect(() => {
    if (!cancelButton) return;
    const before = document.activeElement as HTMLElement | null;
    cancelButton.focus();
    return () => before?.focus?.();
  });
</script>

<svelte:window onkeydowncapture={onWindowKeydown} />

{#if $confirmRequest}
  {@const request = $confirmRequest}
  <!-- svelte-ignore a11y_click_events_have_key_events -->
  <div class="backdrop" role="presentation" transition:fade={{ duration: 120 }} onclick={() => request.answer(false)}>
    <div
      class="dialog"
      role="alertdialog"
      aria-modal="true"
      aria-labelledby="confirm-title"
      aria-describedby="confirm-text"
      tabindex="-1"
      bind:this={panel}
      transition:scale={{ duration: 160, start: 0.96 }}
      onclick={(e) => e.stopPropagation()}
    >
      <h2 id="confirm-title">{request.title}</h2>
      <p id="confirm-text">{request.message}</p>
      {#if request.items?.length}
        <ul class="mono">
          {#each request.items as item}
            <li title={item}>{item}</li>
          {/each}
        </ul>
      {/if}
      {#if request.hint}<p class="hint">{request.hint}</p>{/if}
      <div class="actions">
        <button bind:this={cancelButton} onclick={() => request.answer(false)}>{request.cancel}</button>
        <button class="danger" onclick={() => request.answer(true)}>{request.confirm}</button>
      </div>
    </div>
  </div>
{/if}

<style>
  .backdrop {
    position: fixed;
    inset: 0;
    z-index: 4200;
    display: flex;
    align-items: center;
    justify-content: center;
    padding: 24px;
    background: rgba(4, 8, 12, 0.66);
    backdrop-filter: blur(6px);
  }

  .dialog {
    width: min(420px, 96vw);
    padding: 18px;
    display: flex;
    flex-direction: column;
    gap: 12px;
    background: var(--bg-1);
    border: 1px solid var(--border-strong);
    border-radius: var(--radius-lg);
    box-shadow: var(--shadow-pop);
    outline: none;
  }

  h2 {
    font-size: 14px;
    font-weight: 600;
    color: var(--text);
  }

  p {
    font-size: 12.5px;
    line-height: 1.5;
    color: var(--text-dim);
  }

  .hint {
    font-size: 11.5px;
    color: var(--text-faint);
  }

  ul {
    margin: 0;
    padding: 8px 10px;
    list-style: none;
    font-size: 11.5px;
    color: var(--text);
    background: var(--bg-0);
    border: 1px solid var(--border);
    border-radius: var(--radius-sm);
  }

  li {
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
  }

  .actions {
    display: flex;
    justify-content: flex-end;
    gap: 8px;
    margin-top: 4px;
  }

  .actions button {
    padding: 6px 12px;
    font-size: 12.5px;
    color: var(--text);
    background: var(--bg-2);
    border: 1px solid var(--border);
    border-radius: 6px;
    cursor: pointer;
  }

  .actions button:hover {
    border-color: var(--border-strong);
  }

  .actions button.danger {
    color: var(--danger);
    border-color: currentColor;
  }
</style>
