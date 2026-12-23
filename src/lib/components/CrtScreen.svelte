<script module lang="ts">
  import { writable } from "svelte/store";

  const CRT_KEY = "videoCrt";

  function loadCrt(): boolean {
    try {
      return localStorage.getItem(CRT_KEY) !== "false";
    } catch {
      return true;
    }
  }

  /** Look of a monochrome monitor instead of the plain colours of the chip (on by default, persisted). */
  export const crtEnabled = writable(loadCrt());

  crtEnabled.subscribe((on) => {
    try {
      localStorage.setItem(CRT_KEY, String(on));
    } catch {
      /* storage unavailable */
    }
  });
</script>

<script lang="ts">
  import { onDestroy } from "svelte";
  import { t } from "../i18n";
  import { ScreenPainter, drawScanlines } from "../phosphor";
  import type { ScreenFrame, VideoSource } from "../types";

  // The picture itself, used by VideoPanel and VideoModal.
  let {
    frame,
    source,
    width,
    height,
    canvas = $bindable(),
  }: {
    frame: ScreenFrame;
    source: VideoSource;
    /** Size in CSS pixels. */
    width: number;
    height: number;
    canvas?: HTMLCanvasElement;
  } = $props();

  let glowEl: HTMLCanvasElement | undefined = $state();
  let linesEl: HTMLCanvasElement | undefined = $state();
  const painter = new ScreenPainter();

  $effect(() => {
    if (canvas) painter.paint(canvas, glowEl ?? null, frame, source, $crtEnabled);
  });

  $effect(() => {
    if (linesEl && height > 0) drawScanlines(linesEl, frame.height, height);
  });

  onDestroy(() => painter.dispose());
</script>

<div class="tube" class:crt={$crtEnabled} style:width="{width}px" style:height="{height}px">
  <canvas class="picture" bind:this={canvas} aria-label={$t("video.screen")}></canvas>
  {#if $crtEnabled}
    <canvas class="lines" bind:this={linesEl} aria-hidden="true"></canvas>
    <canvas class="glow" bind:this={glowEl} style:filter="blur({Math.max(1.5, (width / frame.width) * 1.6)}px)" aria-hidden="true"></canvas>
    <div class="glass" aria-hidden="true"></div>
  {/if}
</div>

<style>
  .tube {
    position: relative;
    flex: none;
    box-sizing: content-box;
    border: 1px solid var(--crt-border);
    border-radius: 4px;
    box-shadow: 0 0 20px color-mix(in srgb, var(--crt-glow) 35%, transparent);
    overflow: hidden;
    isolation: isolate;
    user-select: none;
  }

  .tube.crt {
    border-radius: 12px;
  }

  canvas,
  .glass {
    position: absolute;
    inset: 0;
    display: block;
    width: 100%;
    height: 100%;
  }

  .picture,
  .lines {
    image-rendering: crisp-edges;
    image-rendering: pixelated;
  }

  .lines,
  .glow,
  .glass {
    pointer-events: none;
  }

  /* Light that spreads in the glass around bright pixels. More of it makes inverse text pale. */
  .glow {
    mix-blend-mode: screen;
    opacity: 0.35;
  }

  /* Darker towards the corners, outside of the text, with a faint reflection at the top. */
  .glass {
    border-radius: inherit;
    background:
      radial-gradient(ellipse at 50% -20%, rgba(255, 255, 255, 0.05), transparent 55%),
      radial-gradient(ellipse at center, transparent 78%, rgba(0, 0, 0, 0.35) 100%);
    box-shadow: inset 0 0 22px rgba(0, 0, 0, 0.55);
  }
</style>
