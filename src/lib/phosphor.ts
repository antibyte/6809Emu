import type { ScreenFrame, VideoSource } from "./types";

const LITTLE_ENDIAN = new Uint8Array(new Uint32Array([0x0a0b0c0d]).buffer)[0] === 0x0d;

/** Opaque black as a pixel word. */
const BLACK = pixelWord("#000000");

/** Text on the CRT look: a green tube, and an amber one for the orange character set. */
const GREEN = "#3dff7a";
const AMBER = "#ffb43c";

/** Colour numbers of the MC6847 (order of `PALETTE` in vdg.rs) that look different on the CRT. */
const VDG_GREEN = 0;
const VDG_CRT: Record<number, string> = {
  8: "#000000", // black and the border
  9: GREEN, // text: dark green on ...
  10: "#000000", // ... bright green
  11: AMBER, // text: dark orange on ...
  12: "#000000", // ... bright orange
};

/** Time in ms in which the light of a pixel falls to 37 %: long for text, short for moving pictures. */
const TEXT_DECAY = 140;
const PICTURE_DECAY = 45;

/** "#rrggbb" → opaque pixel word for an ImageData Uint32 view. */
function pixelWord(hex: string): number {
  const v = Number.parseInt(hex.replace("#", ""), 16) || 0;
  const r = (v >> 16) & 0xff;
  const g = (v >> 8) & 0xff;
  const b = v & 0xff;
  return LITTLE_ENDIAN
    ? (0xff000000 | (b << 16) | (g << 8) | r) >>> 0
    : ((r << 24) | (g << 16) | (b << 8) | 0xff) >>> 0;
}

/** Light `word` dimmed to `keep`/256, but in no channel darker than `target`. Alpha stays 255. */
function dim(word: number, target: number, keep: number): number {
  let out = 0;
  for (let shift = 0; shift < 32; shift += 8) {
    const old = (((word >>> shift) & 0xff) * keep) >> 8;
    const now = (target >>> shift) & 0xff;
    out |= (old > now ? old : now) << shift;
  }
  return out >>> 0;
}

/**
 * Paints palette-indexed frames onto a canvas; unchanged frames (same hash) are skipped. With the
 * CRT look, text is green on black and pixels that go dark fade out like the phosphor of a tube.
 */
export class ScreenPainter {
  #canvas: HTMLCanvasElement | null = null;
  #glow: HTMLCanvasElement | null = null;
  #image: ImageData | null = null;
  /** What the canvas shows, and what it shows once all has faded out. */
  #words = new Uint32Array(0);
  #target = new Uint32Array(0);
  #lut = new Uint32Array(256);
  #lutKey = "";
  #hash = "";
  #look = "";
  #decay = TEXT_DECAY;
  #raf = 0;
  #last = 0;

  /** `glow` is a second canvas that gets the same picture. */
  paint(
    canvas: HTMLCanvasElement,
    glow: HTMLCanvasElement | null,
    frame: ScreenFrame,
    source: VideoSource,
    crt: boolean,
  ): void {
    const { width, height } = frame;
    if (!frame.pixels || !(width > 0) || !(height > 0)) return;
    const look = `${source}|${crt}`;
    const same = canvas === this.#canvas && look === this.#look && canvas.width === width && canvas.height === height;
    if (same && glow === this.#glow && frame.hash === this.#hash) return;

    let indices: string;
    try {
      indices = atob(frame.pixels);
    } catch {
      return;
    }
    if (!this.#image || this.#image.width !== width || this.#image.height !== height) {
      this.#image = new ImageData(width, height);
      this.#words = new Uint32Array(this.#image.data.buffer);
      this.#target = new Uint32Array(this.#words.length);
    }
    const text = source === "vdg" && frame.mode.startsWith("Text");
    this.#setPalette(frame.palette, source, crt, text);
    this.#decay = text ? TEXT_DECAY : PICTURE_DECAY;

    const target = this.#target;
    const lut = this.#lut;
    const count = Math.min(indices.length, target.length);
    for (let i = 0; i < count; i++) target[i] = lut[indices.charCodeAt(i)];

    this.#canvas = canvas;
    this.#glow = glow;
    this.#hash = frame.hash;
    this.#look = look;
    for (const c of [canvas, glow]) {
      if (c && c.width !== width) c.width = width;
      if (c && c.height !== height) c.height = height;
    }
    if (!crt || !same) {
      this.dispose();
      this.#words.set(target);
      this.#show();
      return;
    }
    // New light is there at once, the old one goes out in the next animation frames.
    const fading = this.#fade(256);
    this.#show();
    if (fading && !this.#raf) {
      this.#last = performance.now();
      this.#raf = requestAnimationFrame(this.#tick);
    }
  }

  dispose(): void {
    if (this.#raf) cancelAnimationFrame(this.#raf);
    this.#raf = 0;
  }

  #setPalette(palette: string[], source: VideoSource, crt: boolean, text: boolean): void {
    const key = `${source}|${crt}|${text}|${palette.join(",")}`;
    if (key === this.#lutKey) return;
    this.#lutKey = key;
    this.#lut.fill(BLACK);
    palette.slice(0, 256).forEach((colour, i) => {
      let shown = colour;
      if (crt && source === "vdg") {
        shown = VDG_CRT[i] ?? colour;
        // Green blocks between text have the colour of the text.
        if (text && i === VDG_GREEN) shown = GREEN;
      }
      this.#lut[i] = pixelWord(shown);
    });
  }

  #tick = (now: number): void => {
    this.#raf = 0;
    const elapsed = Math.max(0, now - this.#last);
    this.#last = now;
    const keep = Math.min(255, Math.round(256 * Math.exp(-elapsed / this.#decay)));
    const fading = this.#fade(keep);
    this.#show();
    if (fading) this.#raf = requestAnimationFrame(this.#tick);
  };

  /** Bring every pixel nearer to its new colour. False: all are there. */
  #fade(keep: number): boolean {
    const words = this.#words;
    const target = this.#target;
    let fading = false;
    for (let i = 0; i < words.length; i++) {
      const now = target[i];
      if (words[i] === now) continue;
      words[i] = dim(words[i], now, keep);
      if (words[i] !== now) fading = true;
    }
    return fading;
  }

  #show(): void {
    if (!this.#image || !this.#canvas) return;
    this.#canvas.getContext("2d", { alpha: false })?.putImageData(this.#image, 0, 0);
    this.#glow?.getContext("2d", { alpha: false })?.drawImage(this.#canvas, 0, 0);
  }
}

/**
 * Draws the dark gaps between the lines of a tube, one device pixel wide and more. `canvas` lies
 * over the picture, is one pixel wide and as high as the picture on the display.
 */
export function drawScanlines(canvas: HTMLCanvasElement, lines: number, cssHeight: number): void {
  const dpr = window.devicePixelRatio > 0 ? window.devicePixelRatio : 1;
  const height = Math.round(cssHeight * dpr);
  const step = height / lines;
  canvas.width = 1;
  canvas.height = Math.max(1, height);
  const ctx = canvas.getContext("2d");
  // With less than two display lines per line of the picture, there is no room for gaps.
  if (!ctx || step < 1.95) return;
  ctx.fillStyle = `rgba(0, 0, 0, ${step < 2.95 ? 0.32 : 0.42})`;
  for (let y = 0; y < lines; y++) {
    const end = Math.round((y + 1) * step);
    const gap = Math.max(1, Math.round((end - Math.round(y * step)) * 0.3));
    ctx.fillRect(0, end - gap, 1, gap);
  }
}
