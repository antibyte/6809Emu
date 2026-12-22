//! TMS9918A video display processor: 16 KiB of video memory of its own, eight
//! write-only registers, 15 colours and 32 sprites.
//!
//! Two ports: `base` moves data from and to the video memory, `base + 1` takes
//! two bytes that set the address or a register, and returns the status.
//!
//! The chip runs on its own clock (342 pixel clocks per line, 262 lines). Every
//! line is drawn when the beam gets there, with the registers and the memory of
//! that moment, so changes in the middle of the picture show where they should.
//! Sprites are evaluated in the same way: at most four per line, the fifth is
//! reported in the status register, and so are overlapping sprite pixels.
//!
//! The four modes and the undocumented combinations of the mode bits are drawn.
//! Not modelled: external video, 4K memory chips (register 1 bit 7), and the
//! loss of bytes that the CPU transfers faster than the chip can take them;
//! those are counted in [`VdpFrame::fast_accesses`].

use std::cell::RefCell;

use m6809_core::IoRegisterView;
use serde::{Deserialize, Serialize};

pub const VDP_DEFAULT_BASE: u16 = 0xFF70;
pub const VRAM_SIZE: usize = 0x4000;

/// Pixel clock: 10.738635 MHz / 2. It is six times the E clock of the CoCo.
const DOT_HZ: u64 = 5_369_318;
const DOTS_PER_LINE: u64 = 342;
const LINES: u16 = 262;
pub const ACTIVE_WIDTH: usize = 256;
pub const ACTIVE_LINES: u16 = 192;

/// Frame with border, the same size as that of the VDG.
pub const FRAME_WIDTH: usize = 320;
pub const FRAME_HEIGHT: usize = 240;
pub const BORDER_X: usize = 32;
pub const BORDER_Y: u16 = 24;

/// Interrupt at the end of the picture, fifth sprite, coincidence.
const ST_FRAME: u8 = 0x80;
const ST_FIFTH: u8 = 0x40;
const ST_COINC: u8 = 0x20;

const R1_DISPLAY: u8 = 0x40;
const R1_IRQ: u8 = 0x20;
const R1_TEXT: u8 = 0x10;
const R1_MULTI: u8 = 0x08;
const R1_SIZE: u8 = 0x02;
const R1_MAG: u8 = 0x01;
const R0_BITMAP: u8 = 0x02;

/// Y coordinate that ends the sprite list.
const SPRITE_END: u8 = 208;
const SPRITES_PER_LINE: usize = 4;

/// Colours 0-15 as Y, R-Y and B-Y in hundredths of the video signal, from the
/// data sheet. The colour difference signals rest at 0.47.
const COLOURS: [[i32; 3]; 16] = [
    [0, 47, 47],    // transparent: black without external video
    [0, 47, 47],    // black
    [53, 7, 20],    // medium green
    [67, 17, 27],   // light green
    [40, 40, 100],  // dark blue
    [53, 43, 93],   // light blue
    [47, 83, 30],   // dark red
    [73, 0, 70],    // cyan
    [53, 93, 27],   // medium red
    [67, 93, 27],   // light red
    [73, 57, 7],    // dark yellow
    [80, 57, 17],   // light yellow
    [46, 13, 23],   // dark green
    [53, 73, 67],   // magenta
    [80, 47, 47],   // grey
    [100, 47, 47],  // white
];

/// RGB of the 16 colours.
pub fn palette() -> [[u8; 3]; 16] {
    COLOURS.map(|[y, ry, by]| {
        let (r, b) = (y + ry - 47, y + by - 47);
        // Y = 0.30 R + 0.59 G + 0.11 B
        let g = (100 * y - 30 * r - 11 * b) / 59;
        [r, g, b].map(|v| (v.clamp(0, 100) * 255 / 100) as u8)
    })
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct VdpConfig {
    pub enabled: bool,
    pub base_addr: u16,
}

impl Default for VdpConfig {
    fn default() -> Self {
        Self {
            enabled: false,
            base_addr: VDP_DEFAULT_BASE,
        }
    }
}

/// A complete picture and the registers at its end.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct VdpFrame {
    /// Colour numbers, [`FRAME_WIDTH`] × [`FRAME_HEIGHT`].
    pub pixels: Vec<u8>,
    pub registers: [u8; 8],
    pub status: u8,
    /// Accesses to the video memory that came too fast for a real chip.
    pub fast_accesses: u32,
}

impl VdpFrame {
    /// The picture is switched on (otherwise only the backdrop shows).
    pub fn display_on(&self) -> bool {
        self.registers[1] & R1_DISPLAY != 0
    }

    /// Name of the mode, and its size in characters or pixels.
    pub fn mode(&self) -> (&'static str, u16, u16) {
        let text = self.registers[1] & R1_TEXT != 0;
        let multi = self.registers[1] & R1_MULTI != 0;
        let bitmap = self.registers[0] & R0_BITMAP != 0;
        match (text, multi, bitmap) {
            _ if !self.display_on() => ("off", 256, 192),
            (false, false, false) => ("Graphics 1", 256, 192),
            (false, false, true) => ("Graphics 2", 256, 192),
            (true, false, false) => ("Text", 40, 24),
            (false, true, false) => ("Multicolour", 64, 48),
            // Two mode bits at once: not in the data sheet.
            (true, false, true) => ("Text + bitmap", 40, 24),
            (false, true, true) => ("Multicolour + bitmap", 64, 48),
            (true, true, _) => ("Bars", 40, 24),
        }
    }
}

#[derive(Debug, Clone, Serialize, Deserialize)]
struct State {
    registers: [u8; 8],
    vram: Vec<u8>,
    address: u16,
    /// The next byte for the control port is the second one.
    second: bool,
    read_ahead: u8,
    status: u8,
    line: u16,
    /// Pixel clocks into the line, and what is left of the clock conversion.
    dot: u64,
    remainder: u64,
    /// Pixel clocks since the last access to the video memory, up to a line.
    since_access: u64,
    fast_accesses: u32,
    #[serde(skip)]
    drawing: Vec<u8>,
    #[serde(skip)]
    picture: Vec<u8>,
}

impl Default for State {
    fn default() -> Self {
        Self {
            registers: [0; 8],
            vram: vec![0; VRAM_SIZE],
            address: 0,
            second: false,
            read_ahead: 0,
            status: 0,
            line: 0,
            dot: 0,
            remainder: 0,
            since_access: DOTS_PER_LINE,
            fast_accesses: 0,
            drawing: Vec::new(),
            picture: Vec::new(),
        }
    }
}

#[derive(Debug, Clone, Default, Serialize, Deserialize)]
pub struct Vdp {
    config: VdpConfig,
    /// Created when the chip is plugged in.
    #[serde(default)]
    state: RefCell<Option<Box<State>>>,
}

impl Vdp {
    pub fn config(&self) -> VdpConfig {
        self.config.clone()
    }

    /// Plug the chip in or out. A new one starts with empty memory.
    pub fn set_config(&mut self, config: VdpConfig) {
        if config.enabled != self.state.get_mut().is_some() {
            *self.state.get_mut() = config.enabled.then(Box::default);
        }
        self.config = config;
    }

    pub fn enabled(&self) -> bool {
        self.config.enabled
    }

    pub fn handles(&self, addr: u16) -> bool {
        self.config.enabled && addr.wrapping_sub(self.config.base_addr) < 2
    }

    /// RESET clears registers 0 and 1 (picture and interrupt off). The memory
    /// keeps its contents.
    pub fn reset(&mut self) {
        if let Some(s) = self.state.get_mut() {
            s.registers[0] = 0;
            s.registers[1] = 0;
            s.status = 0;
            s.second = false;
        }
    }

    pub fn read(&self, addr: u16) -> u8 {
        match self.state.borrow_mut().as_mut() {
            Some(s) if addr == self.config.base_addr => s.read_data(),
            Some(s) => s.read_status(),
            None => 0xFF,
        }
    }

    /// What a read would return, without its side effects.
    pub fn peek(&self, addr: u16) -> u8 {
        match self.state.borrow().as_ref() {
            Some(s) if addr == self.config.base_addr => s.read_ahead,
            Some(s) => s.status,
            None => 0xFF,
        }
    }

    pub fn write(&mut self, addr: u16, value: u8) {
        let data = addr == self.config.base_addr;
        if let Some(s) = self.state.get_mut() {
            if data {
                s.write_data(value);
            } else {
                s.write_control(value);
            }
        }
    }

    /// Advance by `cycles` of a clock with `hz` cycles per second.
    pub fn tick(&mut self, cycles: u32, hz: u32) {
        if let (Some(s), true) = (self.state.get_mut(), hz > 0) {
            s.advance(cycles, hz);
        }
    }

    /// The interrupt output is active.
    pub fn irq(&self) -> bool {
        self.state
            .borrow()
            .as_ref()
            .is_some_and(|s| s.status & ST_FRAME != 0 && s.registers[1] & R1_IRQ != 0)
    }

    /// The last complete picture (`None` without the chip).
    pub fn frame(&self) -> Option<VdpFrame> {
        let mut state = self.state.borrow_mut();
        let s = state.as_mut()?;
        if s.picture.is_empty() {
            s.draw_all();
        }
        Some(VdpFrame {
            pixels: s.picture.clone(),
            registers: s.registers,
            status: s.status,
            fast_accesses: s.fast_accesses,
        })
    }

    /// The chip is there and shows a picture.
    pub fn display_on(&self) -> bool {
        self.state
            .borrow()
            .as_ref()
            .is_some_and(|s| s.registers[1] & R1_DISPLAY != 0)
    }

    /// Contents of the video memory.
    pub fn vram(&self) -> Option<Vec<u8>> {
        self.state.borrow().as_ref().map(|s| s.vram.clone())
    }

    pub fn io_registers(&self) -> Vec<IoRegisterView> {
        const NAMES: [&str; 8] = [
            "Mode 0",
            "Mode 1",
            "Name table",
            "Colour table",
            "Pattern table",
            "Sprite list",
            "Sprite patterns",
            "Text / backdrop",
        ];
        let state = self.state.borrow();
        let Some(s) = state.as_ref() else {
            return Vec::new();
        };
        let (data, control) = (self.config.base_addr, self.config.base_addr.wrapping_add(1));
        let view = |address, name: String, value| IoRegisterView {
            address,
            name,
            value,
        };
        let mut views = vec![
            view(data, format!("VDP data (VRAM ${:04X})", s.address), s.read_ahead),
            view(control, "VDP status".into(), s.status),
        ];
        views.extend(
            NAMES
                .iter()
                .zip(s.registers)
                .enumerate()
                .map(|(i, (name, value))| view(control, format!("VDP R{i}  {name}"), value)),
        );
        views
    }
}

impl State {
    // ---- ports ----------------------------------------------------------------

    fn next_address(&mut self) -> usize {
        let at = usize::from(self.address);
        self.address = (self.address + 1) & 0x3FFF;
        at
    }

    /// The CPU gets at the memory only between the accesses for the picture. If
    /// it is too fast, a real chip loses the byte.
    fn access(&mut self) {
        let drawing = self.line < ACTIVE_LINES && self.registers[1] & R1_DISPLAY != 0;
        // Data sheet: 2 us plus up to 6 us (graphics), 1.1 us (text), 1.5 us
        // (multicolour) of waiting.
        let tenths = match self.registers[1] & (R1_TEXT | R1_MULTI) {
            _ if !drawing => 20,
            0 => 80,
            R1_MULTI => 35,
            _ => 31,
        };
        if self.since_access * 10_000_000 < tenths * DOT_HZ {
            self.fast_accesses = self.fast_accesses.saturating_add(1);
        }
        self.since_access = 0;
    }

    fn prefetch(&mut self) {
        self.access();
        let at = self.next_address();
        self.read_ahead = self.vram[at];
    }

    fn read_data(&mut self) -> u8 {
        self.second = false;
        let value = self.read_ahead;
        self.prefetch();
        value
    }

    fn write_data(&mut self, value: u8) {
        self.second = false;
        self.access();
        let at = self.next_address();
        self.vram[at] = value;
        self.read_ahead = value;
    }

    fn read_status(&mut self) -> u8 {
        self.second = false;
        let value = self.status;
        self.status &= !(ST_FRAME | ST_FIFTH | ST_COINC);
        value
    }

    fn write_control(&mut self, value: u8) {
        if !self.second {
            self.second = true;
            self.address = self.address & 0x3F00 | u16::from(value);
            return;
        }
        self.second = false;
        let first = self.address as u8;
        // The address register takes the second byte in any case.
        self.address = u16::from(value & 0x3F) << 8 | u16::from(first);
        match value & 0xC0 {
            0x00 => self.prefetch(),
            0x40 => {}
            _ => self.registers[usize::from(value & 7)] = first,
        }
    }

    // ---- time -----------------------------------------------------------------

    fn advance(&mut self, cycles: u32, hz: u32) {
        let total = u64::from(cycles) * DOT_HZ + self.remainder;
        self.remainder = total % u64::from(hz);
        let dots = total / u64::from(hz);
        self.since_access = (self.since_access + dots).min(DOTS_PER_LINE);
        self.dot += dots;
        while self.dot >= DOTS_PER_LINE {
            self.dot -= DOTS_PER_LINE;
            self.line = (self.line + 1) % LINES;
            self.start_line();
        }
    }

    fn start_line(&mut self) {
        if self.line == ACTIVE_LINES {
            self.status |= ST_FRAME;
        }
        if self.line == ACTIVE_LINES + BORDER_Y {
            // The visible part is complete.
            if self.drawing.len() == FRAME_WIDTH * FRAME_HEIGHT {
                std::mem::swap(&mut self.drawing, &mut self.picture);
            }
            return;
        }
        // The top border belongs to the picture that follows.
        let row = (self.line + BORDER_Y) % LINES;
        if usize::from(row) < FRAME_HEIGHT {
            self.draw_row(row);
        }
    }

    /// Draw the whole picture at once, for a machine that is not running.
    fn draw_all(&mut self) {
        let status = self.status;
        for row in 0..FRAME_HEIGHT as u16 {
            self.draw_row(row);
        }
        self.status = status;
        self.picture = std::mem::take(&mut self.drawing);
    }

    // ---- picture ----------------------------------------------------------------

    fn draw_row(&mut self, row: u16) {
        self.drawing.resize(FRAME_WIDTH * FRAME_HEIGHT, 0);
        let backdrop = self.registers[7] & 0x0F;
        let mut line = [backdrop; FRAME_WIDTH];
        if (BORDER_Y..BORDER_Y + ACTIVE_LINES).contains(&row) && self.registers[1] & R1_DISPLAY != 0
        {
            let active: &mut [u8] = &mut line[BORDER_X..BORDER_X + ACTIVE_WIDTH];
            self.draw_background(usize::from(row - BORDER_Y), active);
            // There are no sprites in text mode.
            if self.registers[1] & R1_TEXT == 0 {
                self.draw_sprites(i32::from(row - BORDER_Y), active);
            }
        }
        let at = usize::from(row) * FRAME_WIDTH;
        self.drawing[at..at + FRAME_WIDTH].copy_from_slice(&line);
    }

    /// Characters, patterns or blocks of line `y`; colour 0 leaves the backdrop.
    fn draw_background(&self, y: usize, line: &mut [u8]) {
        let r = &self.registers;
        let names = usize::from(r[2] & 0x0F) << 10;
        let bitmap = r[0] & R0_BITMAP != 0;
        let text = r[1] & R1_TEXT != 0;
        let multi = r[1] & R1_MULTI != 0;
        let mut put = |x: usize, colour: u8| {
            if colour != 0 {
                line[x] = colour;
            }
        };

        // In bitmap mode the tables have three parts, one per third of the
        // screen. Register bits that are 0 make parts share their memory.
        let third = if bitmap { y / 64 * 256 } else { 0 };
        let pattern_at = |name: usize, row: usize| {
            if bitmap {
                let mask = (usize::from(r[4] & 3) << 8) | 0xFF;
                (usize::from(r[4] & 4) << 11) + ((third + name) & mask) * 8 + row
            } else {
                (usize::from(r[4] & 7) << 11) + name * 8 + row
            }
        };

        if text {
            let (ink, paper) = (r[7] >> 4, r[7] & 0x0F);
            for column in 0..40 {
                // Both mode bits: no patterns at all, but bars.
                let bits = if multi {
                    0xF0
                } else {
                    let name = usize::from(self.vram[(names + y / 8 * 40 + column) & 0x3FFF]);
                    self.vram[pattern_at(name, y % 8)]
                };
                for x in 0..6 {
                    put(8 + column * 6 + x, if bits << x & 0x80 != 0 { ink } else { paper });
                }
            }
            return;
        }
        for column in 0..32 {
            let name = usize::from(self.vram[names + y / 8 * 32 + column]);
            if multi {
                let colours = self.vram[pattern_at(name, y / 4 % 8)];
                for x in 0..8 {
                    put(column * 8 + x, if x < 4 { colours >> 4 } else { colours & 0x0F });
                }
                continue;
            }
            let bits = self.vram[pattern_at(name, y % 8)];
            let colours = if bitmap {
                let mask = (usize::from(r[3] & 0x7F) << 3) | 7;
                let base = usize::from(r[3] & 0x80) << 6;
                self.vram[base + ((third + name) & mask) * 8 + y % 8]
            } else {
                self.vram[(usize::from(r[3]) << 6) + name / 8]
            };
            for x in 0..8 {
                let ink = bits << x & 0x80 != 0;
                put(column * 8 + x, if ink { colours >> 4 } else { colours & 0x0F });
            }
        }
    }

    fn draw_sprites(&mut self, y: i32, line: &mut [u8]) {
        let list = usize::from(self.registers[5] & 0x7F) << 7;
        let patterns = usize::from(self.registers[6] & 7) << 11;
        let large = self.registers[1] & R1_SIZE != 0;
        let zoom = if self.registers[1] & R1_MAG != 0 { 2 } else { 1 };
        let size = if large { 16 } else { 8 };
        // Which pixels a sprite has covered, and the colour that is seen there.
        let mut covered = [false; ACTIVE_WIDTH];
        let mut colours = [0u8; ACTIVE_WIDTH];
        let mut shown = 0;
        let mut last = 31;
        for number in 0..32 {
            let entry = list + number * 4;
            let top = self.vram[entry];
            if top == SPRITE_END {
                last = number;
                break;
            }
            // The picture starts one line below the coordinate; values near 255
            // let a sprite move in from above.
            let top = if top > SPRITE_END { i32::from(top) - 256 } else { i32::from(top) } + 1;
            let row = (y - top) / zoom;
            if y < top || row >= size {
                continue;
            }
            if shown == SPRITES_PER_LINE {
                last = number;
                if self.status & (ST_FIFTH | ST_FRAME) == 0 {
                    self.status |= ST_FIFTH;
                    self.status = self.status & 0xE0 | number as u8;
                }
                break;
            }
            shown += 1;
            let name = usize::from(self.vram[entry + 2]) & if large { 0xFC } else { 0xFF };
            let colour = self.vram[entry + 3];
            let left = i32::from(self.vram[entry + 1]) - if colour & 0x80 != 0 { 32 } else { 0 };
            let at = patterns + name * 8 + row as usize;
            let bits = if large {
                u16::from(self.vram[at]) << 8 | u16::from(self.vram[at + 16])
            } else {
                u16::from(self.vram[at]) << 8
            };
            for dot in 0..size * zoom {
                if bits << (dot / zoom) & 0x8000 == 0 {
                    continue;
                }
                let Ok(x) = usize::try_from(left + dot) else {
                    continue;
                };
                if x >= ACTIVE_WIDTH {
                    break;
                }
                // Transparent sprites collide as well.
                if std::mem::replace(&mut covered[x], true) {
                    self.status |= ST_COINC;
                }
                if colours[x] == 0 {
                    colours[x] = colour & 0x0F;
                }
            }
        }
        if self.status & ST_FIFTH == 0 {
            self.status = self.status & 0xE0 | last as u8;
        }
        for (pixel, colour) in line.iter_mut().zip(colours) {
            if colour != 0 {
                *pixel = colour;
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    const BASE: u16 = VDP_DEFAULT_BASE;
    /// E clock of the CoCo 2, one sixth of the pixel clock.
    const HZ: u32 = 894_886;
    /// 57 cycles per line.
    const FRAME: u32 = 57 * 262;

    fn vdp() -> Vdp {
        let mut vdp = Vdp::default();
        vdp.set_config(VdpConfig {
            enabled: true,
            base_addr: BASE,
        });
        vdp
    }

    fn register(vdp: &mut Vdp, number: u8, value: u8) {
        vdp.write(BASE + 1, value);
        vdp.write(BASE + 1, 0x80 | number);
    }

    fn poke(vdp: &mut Vdp, address: u16, bytes: &[u8]) {
        vdp.write(BASE + 1, address as u8);
        vdp.write(BASE + 1, 0x40 | (address >> 8) as u8);
        for &b in bytes {
            vdp.tick(10, HZ);
            vdp.write(BASE, b);
        }
    }

    /// The tables where TaskDOS and the MSX have them; sprites are off.
    fn screen(mode0: u8, mode1: u8) -> Vdp {
        let mut vdp = vdp();
        let (colours, patterns) = if mode0 & 2 != 0 { (0xFF, 0x03) } else { (0x80, 0x00) };
        for (i, value) in [mode0, 0xC0 | mode1, 0x06, colours, patterns, 0x36, 0x07, 0xF1]
            .into_iter()
            .enumerate()
        {
            register(&mut vdp, i as u8, value);
        }
        poke(&mut vdp, 0x1B00, &[SPRITE_END]);
        vdp
    }

    /// The second complete picture from now on; it shows the present state, and
    /// the status is that of this picture.
    fn picture(vdp: &mut Vdp) -> VdpFrame {
        for _ in 0..2 {
            vdp.read(BASE + 1);
            for _ in 0..262 {
                vdp.tick(57, HZ);
            }
        }
        vdp.frame().unwrap()
    }

    /// Colours of the active area from (x, y) to the right.
    fn pixels(frame: &VdpFrame, x: usize, y: usize, count: usize) -> Vec<u8> {
        let at = (y + 24) * FRAME_WIDTH + 32 + x;
        frame.pixels[at..at + count].to_vec()
    }

    #[test]
    fn colours_match_the_data_sheet() {
        let p = palette();
        assert_eq!(p[1], [0, 0, 0]);
        assert_eq!(p[15], [255, 255, 255]);
        assert_eq!(p[14], [204, 204, 204]);
        // Medium green, dark blue, medium red: green, blue and red dominate.
        assert!(p[2][1] > 190 && p[2][0] < 50 && p[2][2] < 80, "{:?}", p[2]);
        assert!(p[4][2] > 230 && p[4][0] < 100, "{:?}", p[4]);
        assert!(p[8][0] > 245 && p[8][1] < 100, "{:?}", p[8]);
    }

    #[test]
    fn the_address_counts_up_and_wraps() {
        let mut vdp = vdp();
        poke(&mut vdp, 0x3FFE, &[1, 2, 3]);
        let vram = vdp.vram().unwrap();
        assert_eq!((vram[0x3FFE], vram[0x3FFF], vram[0]), (1, 2, 3));
        vdp.write(BASE + 1, 0xFE);
        vdp.write(BASE + 1, 0x3F);
        let read: Vec<u8> = (0..3).map(|_| vdp.read(BASE)).collect();
        assert_eq!(read, [1, 2, 3]);
    }

    /// Setting a read address fetches a byte; writing replaces it.
    #[test]
    fn reads_are_one_byte_ahead() {
        let mut vdp = vdp();
        poke(&mut vdp, 0x0100, &[0x11, 0x22]);
        vdp.write(BASE + 1, 0x00);
        vdp.write(BASE + 1, 0x01);
        poke(&mut vdp, 0x0101, &[0x33]);
        assert_eq!(vdp.read(BASE), 0x33, "the written byte is in the buffer");
        assert_eq!(vdp.peek(BASE), vdp.peek(BASE), "the debugger moves nothing");
    }

    #[test]
    fn any_other_access_restarts_the_byte_pair() {
        for port in [BASE, BASE + 1] {
            let mut vdp = vdp();
            vdp.write(BASE + 1, 0x55);
            vdp.read(port);
            register(&mut vdp, 7, 0x4E);
            assert_eq!(vdp.frame().unwrap().registers[7], 0x4E);
        }
        // Registers 8-15 do not exist: only three bits count.
        let mut vdp = vdp();
        register(&mut vdp, 7 + 8, 0x21);
        assert_eq!(vdp.frame().unwrap().registers[7], 0x21);
    }

    #[test]
    fn frame_interrupt_every_262_lines() {
        let mut vdp = vdp();
        register(&mut vdp, 1, 0xE0);
        let mut times = Vec::new();
        for cycle in 0..5 * FRAME {
            vdp.tick(1, HZ);
            if vdp.irq() {
                times.push(cycle);
                assert_eq!(vdp.read(BASE + 1) & ST_FRAME, ST_FRAME);
                assert!(!vdp.irq(), "reading the status ends the interrupt");
            }
        }
        assert_eq!(times.len(), 5);
        assert!(times[0].abs_diff(57 * 192) <= 1, "{}", times[0]);
        assert!(times.windows(2).all(|t| (t[1] - t[0]).abs_diff(FRAME) <= 1), "{times:?}");
        // Without the enable bit only the flag is set.
        register(&mut vdp, 1, 0xC0);
        vdp.tick(FRAME, HZ);
        assert!(!vdp.irq());
        assert_eq!(vdp.read(BASE + 1) & ST_FRAME, ST_FRAME);
    }

    #[test]
    fn graphics_1_has_colours_per_eight_characters() {
        let mut vdp = screen(0, 0);
        poke(&mut vdp, 0x0041 * 8, &[0xF0, 0, 0, 0, 0, 0, 0, 0x01]);
        poke(&mut vdp, 0x2000 + 0x41 / 8, &[0x94]);
        poke(&mut vdp, 0x1800 + 32 + 2, &[0x41]);
        let frame = picture(&mut vdp);
        assert_eq!(pixels(&frame, 16, 8, 8), [9, 9, 9, 9, 4, 4, 4, 4]);
        assert_eq!(pixels(&frame, 16, 15, 8), [4, 4, 4, 4, 4, 4, 4, 9]);
        // Colour 0 shows the backdrop, as the border does.
        assert_eq!(pixels(&frame, 0, 0, 2), [1, 1]);
        assert_eq!(frame.pixels[0], 1);
    }

    #[test]
    fn graphics_2_has_colours_per_line_and_three_thirds() {
        let mut vdp = screen(2, 0);
        for third in 0..3u16 {
            poke(&mut vdp, third * 0x800 + 8, &[0xAA, 0xFF]);
            poke(&mut vdp, 0x2000 + third * 0x800 + 8, &[0x20 + third as u8 + 1, 0x80]);
            poke(&mut vdp, 0x1800 + third * 256, &[1]);
        }
        let frame = picture(&mut vdp);
        for third in 0..3u8 {
            let y = usize::from(third) * 64;
            assert_eq!(pixels(&frame, 0, y, 4), [2, third + 1, 2, third + 1]);
            assert_eq!(pixels(&frame, 0, y + 1, 2), [8, 8]);
        }
        // Mask bits off: all thirds use the first part of the tables.
        register(&mut vdp, 3, 0x9F);
        register(&mut vdp, 4, 0x00);
        let frame = picture(&mut vdp);
        assert_eq!(pixels(&frame, 0, 128, 4), [2, 1, 2, 1]);
    }

    #[test]
    fn text_mode_has_40_columns_of_six_pixels() {
        let mut vdp = screen(0, R1_TEXT);
        poke(&mut vdp, 0x30 * 8, &[0x84]);
        poke(&mut vdp, 0x1800 + 40 + 39, &[0x30]);
        // A sprite does not show.
        poke(&mut vdp, 0x3800, &[0xFF; 8]);
        poke(&mut vdp, 0x1B00, &[7, 0, 0, 8, SPRITE_END]);
        let frame = picture(&mut vdp);
        assert_eq!(pixels(&frame, 8 + 39 * 6, 8, 6), [15, 1, 1, 1, 1, 15]);
        assert_eq!(pixels(&frame, 0, 8, 8), [1; 8]);
        // Text and multicolour together: bars of four and two pixels.
        register(&mut vdp, 1, 0xC0 | R1_TEXT | R1_MULTI);
        let frame = picture(&mut vdp);
        assert_eq!(pixels(&frame, 8, 100, 7), [15, 15, 15, 15, 1, 1, 15]);
    }

    #[test]
    fn multicolour_has_blocks_of_four_by_four() {
        let mut vdp = screen(0, R1_MULTI);
        poke(&mut vdp, 5 * 8, &[0x23, 0x45, 0x67, 0x89]);
        // Rows 0 and 1 of the screen use different pairs of bytes.
        poke(&mut vdp, 0x1800, &[5]);
        poke(&mut vdp, 0x1800 + 32, &[5]);
        let frame = picture(&mut vdp);
        assert_eq!(pixels(&frame, 0, 3, 8), [2, 2, 2, 2, 3, 3, 3, 3]);
        assert_eq!(pixels(&frame, 0, 4, 8), [4, 4, 4, 4, 5, 5, 5, 5]);
        assert_eq!(pixels(&frame, 0, 8, 5), [6, 6, 6, 6, 7]);
        assert_eq!(pixels(&frame, 0, 12, 5), [8, 8, 8, 8, 9]);
    }

    #[test]
    fn blanking_shows_the_backdrop_only() {
        let mut vdp = screen(0, 0);
        poke(&mut vdp, 0x2000, &[0x55; 32]);
        register(&mut vdp, 7, 0x07);
        assert_eq!(pixels(&picture(&mut vdp), 0, 0, 2), [5, 5]);
        register(&mut vdp, 1, 0x80);
        let frame = picture(&mut vdp);
        assert!(!frame.display_on());
        assert!(frame.pixels.iter().all(|p| *p == 7));
    }

    #[test]
    fn sprites_start_one_line_lower_and_have_priorities() {
        let mut vdp = screen(0, 0);
        poke(&mut vdp, 0x3800, &[0xC0, 0, 0, 0, 0, 0, 0, 0]);
        poke(&mut vdp, 0x1B00, &[9, 20, 0, 6, 9, 21, 0, 2, SPRITE_END]);
        let frame = picture(&mut vdp);
        assert_eq!(pixels(&frame, 19, 9, 5), [1; 5]);
        assert_eq!(pixels(&frame, 19, 10, 5), [1, 6, 6, 2, 1]);
        assert_eq!(frame.status & ST_COINC, ST_COINC, "they overlap in one pixel");
        assert_eq!(frame.status & 0x1F, 2, "the list ends at entry 2");
        // Early clock: 32 pixels to the left. Y = 255 is the top line.
        poke(&mut vdp, 0x1B00, &[255, 31, 0, 0x86, SPRITE_END]);
        let frame = picture(&mut vdp);
        assert_eq!(pixels(&frame, 0, 0, 2), [6, 1]);
    }

    #[test]
    fn large_and_magnified_sprites() {
        let mut vdp = screen(0, R1_SIZE);
        // The quarters: upper left, lower left, upper right, lower right.
        for (quarter, byte) in [0x80u8, 0x40, 0x20, 0x10].into_iter().enumerate() {
            poke(&mut vdp, 0x3800 + 32 + quarter as u16 * 8, &[byte]);
        }
        poke(&mut vdp, 0x1B00, &[255, 0, 7, 9, SPRITE_END]);
        let frame = picture(&mut vdp);
        let dots = |frame: &VdpFrame, y| -> Vec<usize> {
            pixels(frame, 0, y, 40).iter().enumerate().filter(|p| *p.1 == 9).map(|p| p.0).collect()
        };
        assert_eq!(dots(&frame, 0), [0, 10], "the lowest two bits of the name do not count");
        assert_eq!(dots(&frame, 8), [1, 11]);
        register(&mut vdp, 1, 0xC0 | R1_SIZE | R1_MAG);
        let frame = picture(&mut vdp);
        assert_eq!(dots(&frame, 1), [0, 1, 20, 21]);
        assert_eq!(dots(&frame, 17), [2, 3, 22, 23]);
    }

    #[test]
    fn the_fifth_sprite_on_a_line_is_reported() {
        let mut vdp = screen(0, 0);
        poke(&mut vdp, 0x3800, &[0x80; 8]);
        let mut list = Vec::new();
        for i in 0..6u8 {
            list.extend([49, i * 10, 0, 15]);
        }
        list.push(SPRITE_END);
        poke(&mut vdp, 0x1B00, &list);
        vdp.tick(FRAME, HZ);
        vdp.read(BASE + 1);
        // Up to the line that has five of them.
        vdp.tick(FRAME, HZ);
        let status = vdp.read(BASE + 1);
        assert_eq!(status & (ST_FIFTH | ST_COINC), ST_FIFTH);
        assert_eq!(status & 0x1F, 4);
        let frame = picture(&mut vdp);
        assert_eq!(pixels(&frame, 30, 50, 1), [15]);
        assert_eq!(pixels(&frame, 40, 50, 1), [1]);
    }

    /// A register that changes in the middle of the picture splits the screen.
    #[test]
    fn lines_are_drawn_one_by_one() {
        let mut vdp = screen(0, 0);
        picture(&mut vdp);
        vdp.read(BASE + 1);
        while vdp.read(BASE + 1) & ST_FRAME == 0 {
            vdp.tick(1, HZ);
        }
        vdp.tick(57 * (70 + 100), HZ);
        register(&mut vdp, 7, 0x0D);
        vdp.tick(57 * 120, HZ);
        let frame = vdp.frame().unwrap();
        assert_eq!(pixels(&frame, 0, 98, 1), [1]);
        assert_eq!(pixels(&frame, 0, 102, 1), [13]);
    }

    #[test]
    fn accesses_that_a_real_chip_would_miss_are_counted() {
        let mut vdp = screen(0, 0);
        while vdp.read(BASE + 1) & ST_FRAME == 0 {
            vdp.tick(1, HZ);
        }
        let count = |vdp: &mut Vdp, cycles: u32| {
            let before = vdp.frame().unwrap().fast_accesses;
            for _ in 0..10 {
                vdp.tick(cycles, HZ);
                vdp.write(BASE, 0);
            }
            vdp.frame().unwrap().fast_accesses - before
        };
        // Below the picture 2 us are enough, inside it takes up to 8 us.
        assert_eq!(count(&mut vdp, 5), 0);
        vdp.tick(57 * 75, HZ);
        assert_eq!(count(&mut vdp, 5), 9, "all but the first");
        assert_eq!(count(&mut vdp, 8), 0);
    }

    #[test]
    fn state_survives_a_session_and_unplugging_clears_it() {
        let mut vdp = screen(0, 0);
        poke(&mut vdp, 0x2000, &[0x33; 32]);
        let json = serde_json::to_value(&vdp).unwrap();
        let back: Vdp = serde_json::from_value(json).unwrap();
        assert_eq!(back.vram(), vdp.vram());
        assert_eq!(pixels(&back.frame().unwrap(), 5, 5, 1), [3], "drawn without running");
        vdp.reset();
        assert_eq!(vdp.vram(), back.vram(), "RESET keeps the memory");
        assert!(!vdp.frame().unwrap().display_on());
        vdp.set_config(VdpConfig::default());
        assert!(vdp.frame().is_none() && vdp.io_registers().is_empty());
        assert!(!vdp.handles(BASE));
    }
}
