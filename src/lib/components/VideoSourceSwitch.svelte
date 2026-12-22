<script lang="ts">
  import { t } from "../i18n";
  import type { VideoSource } from "../types";

  // Picture of the board (MC6847) or of the plugged-in TMS9918A. Used by VideoPanel and VideoModal.
  let { source, onChange }: { source: VideoSource; onChange: (source: VideoSource) => void } = $props();

  const OPTIONS = [
    { id: "vdg", label: "VDG", hint: "video.sourceVdg" },
    { id: "vdp", label: "VDP", hint: "video.sourceVdp" },
  ] as const;
</script>

<div class="source" role="group" aria-label={$t("video.source")}>
  {#each OPTIONS as option (option.id)}
    <button
      class="mono"
      class:active={source === option.id}
      aria-pressed={source === option.id}
      title={$t(option.hint)}
      onclick={() => onChange(option.id)}>{option.label}</button
    >
  {/each}
</div>

<style>
  .source {
    display: inline-flex;
    flex: none;
    border: 1px solid var(--border);
    border-radius: 5px;
    overflow: hidden;
  }

  button {
    padding: 2px 7px;
    border: none;
    border-radius: 0;
    background: none;
    color: var(--text-dim);
    font-size: 10.5px;
    line-height: 1.4;
  }

  button + button {
    border-left: 1px solid var(--border);
  }

  button:hover {
    color: var(--text);
  }

  button.active {
    color: var(--accent);
    background: var(--accent-soft);
  }

  button:focus-visible {
    outline: 1px solid var(--accent);
    outline-offset: -1px;
  }
</style>
