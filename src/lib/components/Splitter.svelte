<script lang="ts">
  type SplitterOrientation = "vertical" | "horizontal";

  let {
    orientation,
    label,
    valueNow,
    valueMin = 0,
    valueMax = 100,
    active = false,
    onPointerDown,
    onKeydown,
  }: {
    orientation: SplitterOrientation;
    label: string;
    valueNow: number;
    valueMin?: number;
    valueMax?: number;
    active?: boolean;
    onPointerDown: (event: PointerEvent) => void;
    onKeydown: (event: KeyboardEvent) => void;
  } = $props();
</script>

<!-- svelte-ignore a11y_no_noninteractive_element_interactions -->
<!-- svelte-ignore a11y_no_noninteractive_tabindex -->
<div
  class="splitter"
  class:vertical={orientation === "vertical"}
  class:horizontal={orientation === "horizontal"}
  class:active={active}
  role="separator"
  tabindex="0"
  aria-orientation={orientation}
  aria-label={label}
  aria-valuemin={valueMin}
  aria-valuemax={valueMax}
  aria-valuenow={Math.round(valueNow)}
  onpointerdown={onPointerDown}
  onkeydown={onKeydown}
></div>

<style>
  .splitter {
    display: block;
    position: relative;
    margin: 0;
    padding: 0;
    border: 0;
    background: transparent;
    min-width: 0;
    min-height: 0;
    flex-shrink: 0;
    box-sizing: border-box;
    touch-action: none;
    user-select: none;
    z-index: 2;
  }

  .splitter.vertical {
    width: var(--splitter-w);
    cursor: col-resize;
  }

  .splitter.horizontal {
    height: var(--splitter-w);
    width: 100%;
    cursor: row-resize;
  }

  .splitter::before {
    content: "";
    position: absolute;
    background: var(--border-strong);
    transition:
      background 0.15s,
      inset 0.15s;
  }

  .splitter.vertical::before {
    left: 50%;
    top: calc(50% - 14px);
    bottom: calc(50% - 14px);
    width: 2px;
    border-radius: 1px;
    transform: translateX(-50%);
  }

  .splitter.horizontal::before {
    top: 50%;
    left: calc(50% - 14px);
    right: calc(50% - 14px);
    height: 2px;
    border-radius: 1px;
    transform: translateY(-50%);
  }

  .splitter:hover::before,
  .splitter:focus-visible::before,
  .splitter.active::before {
    background: var(--accent);
  }

  .splitter.vertical:hover::before,
  .splitter.vertical:focus-visible::before,
  .splitter.vertical.active::before {
    top: 0;
    bottom: 0;
  }

  .splitter.horizontal:hover::before,
  .splitter.horizontal:focus-visible::before,
  .splitter.horizontal.active::before {
    left: 0;
    right: 0;
  }

  .splitter:focus-visible {
    outline: none;
  }
</style>