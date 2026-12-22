//! Floppy disk controller cartridges with four drives.
//!
//! CoCo (FD-502 and relatives, WD1793, Disk Extended Color BASIC 1.1):
//! - `$FF40-$FF47` write: drive latch. Bits 0-2 drive 0-2, bit 3 motor, bit 4
//!   write precompensation, bit 5 double density and NMI enable, bit 6 drive 3
//!   or, together with another drive bit, side 1, bit 7 HALT enable.
//! - `$FF48-$FF4F` WD1793 registers.
//! - INTRQ raises /NMI while enabled. With HALT enabled the CPU stops until
//!   the controller has a byte (DRQ); INTRQ switches HALT off again.
//!
//! Dragon (DragonDOS cartridge, WD2797):
//! - `$FF40-$FF43` WD2797 registers.
//! - `$FF48` write: bits 0-1 drive, bit 2 motor, bit 3 single density, bit 4
//!   write precompensation, bit 5 NMI enable.
//! - INTRQ raises /NMI while enabled, DRQ drives CART* (PIA1 CB1, /FIRQ). The
//!   side comes from the WD2797's side select output.
//!
//! The controller occupies the cartridge slot, so it is either plugged in or a
//! ROM cartridge is. Only `$FF40-$FF4F` is decoded here.

use serde::{Deserialize, Serialize};

use crate::disk_image::DiskImage;
use crate::floppy_sound::FloppySound;
use crate::peripherals::BoardKind;
use crate::wd179x::{Bus, Drive, FdcModel, Wd179x};
use m6809_core::IoRegisterView;

/// Disk Extended Color BASIC 1.1 (8 KiB at `$C000`).
pub const COCO_DISK_BASIC: &[u8] = include_bytes!("../roms/disk11.rom");
/// DragonDOS 1.0 (8 KiB at `$C000`).
pub const DRAGON_DOS: &[u8] = include_bytes!("../roms/ddos10.rom");

pub const DRIVES: usize = 4;

/// NitrOS-9 6809 Level 1 3.3.0 for a 64K CoCo 2: system disk and commands.
const NITROS9_DISK_1: &[u8] = include_bytes!("../disks/nos96809l1v030300coco2_40d_1.dsk");
const NITROS9_DISK_2: &[u8] = include_bytes!("../disks/nos96809l1v030300coco2_40d_2.dsk");

/// Disks that come with the emulator: id, file name, contents.
const BUILTIN_DISKS: [(&str, &str, &[u8]); 2] = [
    ("nitros9-1", "NitrOS-9 L1 Disk 1.dsk", NITROS9_DISK_1),
    ("nitros9-2", "NitrOS-9 L1 Disk 2.dsk", NITROS9_DISK_2),
];

/// A fresh copy of a disk that comes with the emulator.
pub fn builtin_disk(id: &str) -> Option<DiskImage> {
    let (_, name, file) = BUILTIN_DISKS.iter().find(|(i, _, _)| *i == id)?;
    DiskImage::load((*name).to_string(), file).ok()
}

#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct DriveStateDto {
    pub loaded: bool,
    pub name: Option<String>,
    /// File type of the image ("dsk", "vdk", "dmk").
    pub format: Option<String>,
    pub cylinders: usize,
    pub heads: usize,
    pub sectors: usize,
    pub write_protected: bool,
    /// Written to since it was inserted or last saved.
    pub modified: bool,
    /// Modified, and the changes are in no session file either.
    pub unsaved: bool,
    /// Head position.
    pub cylinder: usize,
    /// Selected with the motor running.
    pub active: bool,
}

#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct DiskStateDto {
    /// The controller is plugged into the cartridge slot.
    pub controller: bool,
    /// Firmware on the controller.
    pub dos: String,
    pub motor: bool,
    pub drives: Vec<DriveStateDto>,
    /// The enabled AY-3-8910 lies in the controller's I/O range and is hidden.
    #[serde(default)]
    pub hides_ay: bool,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct DiskController {
    kind: BoardKind,
    pub plugged: bool,
    fdc: Wd179x,
    drives: Vec<Drive>,
    latch: u8,
    /// CoCo: HALT enable flip-flop (latch bit 7 until INTRQ).
    halt_enable: bool,
    nmi_level: bool,
    /// An /NMI edge the CPU has not seen yet.
    nmi_edge: bool,
    /// Remainder of the tick to nanosecond conversion.
    #[serde(default)]
    remainder: u64,
    /// What the drives sound like.
    #[serde(skip)]
    sound: FloppySound,
}

impl DiskController {
    pub fn new(kind: BoardKind) -> Self {
        let model = match kind {
            BoardKind::Coco2 => FdcModel::Wd1793,
            BoardKind::Dragon32 => FdcModel::Wd2797,
        };
        let mut controller = Self {
            kind,
            plugged: false,
            fdc: Wd179x::new(model),
            drives: vec![Drive::default(); DRIVES],
            latch: 0,
            halt_enable: false,
            nmi_level: false,
            nmi_edge: false,
            remainder: 0,
            sound: FloppySound::default(),
        };
        controller.apply_latch();
        controller
    }

    /// Hardware RESET: the latch is cleared (motor off); disks stay inserted.
    pub fn reset(&mut self) {
        self.fdc.reset();
        self.latch = 0;
        self.halt_enable = false;
        self.nmi_level = false;
        self.nmi_edge = false;
        self.apply_latch();
    }

    /// Whether the controller answers at `addr`.
    pub fn handles(&self, addr: u16) -> bool {
        self.plugged && (0xFF40..=0xFF4F).contains(&addr)
    }

    /// Firmware byte at `$C000-$FEFF` (8 KiB, mirrored).
    pub fn rom_read(&self, addr: u16) -> u8 {
        self.rom()[usize::from(addr & 0x1FFF)]
    }

    fn rom(&self) -> &'static [u8] {
        match self.kind {
            BoardKind::Coco2 => COCO_DISK_BASIC,
            BoardKind::Dragon32 => DRAGON_DOS,
        }
    }

    // ---- latch ----------------------------------------------------------------

    fn motor(&self) -> bool {
        match self.kind {
            BoardKind::Coco2 => self.latch & 0x08 != 0,
            BoardKind::Dragon32 => self.latch & 0x04 != 0,
        }
    }

    fn selected(&self) -> Option<usize> {
        match self.kind {
            BoardKind::Coco2 => match self.latch & 0x47 {
                0 => None,
                0x40 => Some(3),
                bits => Some((bits & 0x07).trailing_zeros() as usize),
            },
            BoardKind::Dragon32 => Some(usize::from(self.latch & 0x03)),
        }
    }

    fn head(&self) -> usize {
        match self.kind {
            BoardKind::Coco2 => usize::from(self.latch & 0x40 != 0 && self.latch & 0x07 != 0),
            BoardKind::Dragon32 => usize::from(self.fdc.side()),
        }
    }

    fn apply_latch(&mut self) {
        self.fdc.set_double_density(match self.kind {
            BoardKind::Coco2 => self.latch & 0x20 != 0,
            BoardKind::Dragon32 => self.latch & 0x08 == 0,
        });
        self.update_lines();
    }

    fn write_latch(&mut self, value: u8) {
        self.latch = value;
        self.halt_enable =
            self.kind == BoardKind::Coco2 && value & 0x80 != 0 && !self.fdc.intrq();
        self.apply_latch();
    }

    fn update_lines(&mut self) {
        let intrq = self.fdc.intrq();
        if intrq {
            self.halt_enable = false;
        }
        // Latch bit 5 enables the NMI on both controllers.
        let level = intrq && self.latch & 0x20 != 0;
        self.nmi_edge |= level && !self.nmi_level;
        self.nmi_level = level;
    }

    // ---- bus --------------------------------------------------------------------

    /// Run `f` with the drive, side and motor the latch selects.
    fn with_bus<R>(&mut self, f: impl FnOnce(&mut Wd179x, &mut Bus) -> R) -> R {
        let selected = self.selected();
        let mut bus = Bus {
            head: self.head(),
            motor: self.motor(),
            drive: selected.and_then(|i| self.drives.get_mut(i)),
        };
        f(&mut self.fdc, &mut bus)
    }

    /// Controller register at `addr`, if that is one.
    fn register(&self, addr: u16) -> Option<u8> {
        let fdc = match self.kind {
            BoardKind::Coco2 => addr & 0x08 != 0,
            BoardKind::Dragon32 => addr & 0x0C == 0,
        };
        fdc.then_some((addr & 3) as u8)
    }

    pub fn read(&mut self, addr: u16) -> u8 {
        let Some(reg) = self.register(addr) else {
            return 0xFF; // The latch is write-only.
        };
        let value = self.with_bus(|fdc, bus| fdc.read(reg, bus));
        self.update_lines();
        value
    }

    /// Register value without side effects (debugger).
    pub fn peek(&self, addr: u16) -> u8 {
        match self.register(addr) {
            Some(reg) => self.clone_light().with_bus(|fdc, bus| fdc.peek(reg, bus)),
            None => 0xFF,
        }
    }

    /// Copy without the disk contents: enough to compute a register value.
    fn clone_light(&self) -> Self {
        let drives = self
            .drives
            .iter()
            .map(|d| Drive {
                cylinder: d.cylinder,
                disk: d.disk.as_ref().map(|disk| {
                    let mut empty = DiskImage::unformatted(String::new());
                    empty.write_protected = disk.write_protected;
                    empty
                }),
            })
            .collect();
        Self {
            kind: self.kind,
            plugged: self.plugged,
            fdc: self.fdc.clone(),
            drives,
            latch: self.latch,
            halt_enable: self.halt_enable,
            nmi_level: self.nmi_level,
            nmi_edge: self.nmi_edge,
            remainder: self.remainder,
            sound: FloppySound::default(),
        }
    }

    pub fn write(&mut self, addr: u16, value: u8) {
        if let Some(reg) = self.register(addr) {
            self.with_bus(|fdc, bus| fdc.write(reg, value, bus));
            self.update_lines();
        } else if self.kind == BoardKind::Coco2 || addr & 0x08 != 0 {
            self.write_latch(value);
        }
    }

    /// Advance by `ticks` of a clock with `hz` ticks per second.
    pub fn tick(&mut self, ticks: u32, hz: u32) {
        if !self.plugged || hz == 0 {
            return;
        }
        let total = u64::from(ticks) * 1_000_000_000 + self.remainder;
        self.remainder = total % u64::from(hz);
        let ns = total / u64::from(hz);
        self.with_bus(|fdc, bus| fdc.advance(ns, bus));
        if self.fdc.take_step() {
            if let Some((i, drive)) = self.selected().and_then(|i| Some((i, self.drives.get(i)?))) {
                self.sound.step(i, drive.cylinder);
            }
        }
        self.update_lines();
    }

    // ---- sound ------------------------------------------------------------------

    /// Render `samples` samples of what the drives sound like now. The motor
    /// line goes to all drives.
    pub fn render_audio(&mut self, samples: u32) {
        if samples > 0 {
            let disk = self.drives.iter().any(|d| d.disk.is_some());
            self.sound.render(samples, self.plugged && self.motor(), disk);
        }
    }

    pub fn drain_audio(&mut self) -> Vec<f32> {
        self.sound.drain()
    }

    // ---- lines ------------------------------------------------------------------

    /// /HALT asserted (CoCo): waiting for a data byte.
    pub fn halt(&self) -> bool {
        self.plugged && self.halt_enable && !self.fdc.drq()
    }

    /// True once per /NMI edge.
    pub fn take_nmi(&mut self) -> bool {
        std::mem::take(&mut self.nmi_edge) && self.plugged
    }

    /// CART* level: DRQ on the Dragon, not driven on the CoCo.
    pub fn cart_line(&self) -> bool {
        match self.kind {
            BoardKind::Coco2 => true,
            BoardKind::Dragon32 => self.fdc.drq(),
        }
    }

    // ---- host -------------------------------------------------------------------

    pub fn insert(&mut self, drive: usize, disk: Option<DiskImage>) {
        if let Some(d) = self.drives.get_mut(drive) {
            self.sound.lever(drive, disk.is_some());
            d.disk = disk;
        }
    }

    pub fn mark_session_saved(&mut self) {
        for disk in self.drives.iter_mut().filter_map(|d| d.disk.as_mut()) {
            disk.mark_session_saved();
        }
    }

    pub fn disk(&self, drive: usize) -> Option<&DiskImage> {
        self.drives.get(drive)?.disk.as_ref()
    }

    pub fn disk_mut(&mut self, drive: usize) -> Option<&mut DiskImage> {
        self.drives.get_mut(drive)?.disk.as_mut()
    }

    pub fn state(&self) -> DiskStateDto {
        let selected = self.selected();
        let motor = self.plugged && self.motor();
        let drives = self
            .drives
            .iter()
            .enumerate()
            .map(|(i, d)| {
                let base = DriveStateDto {
                    cylinder: d.cylinder,
                    active: motor && selected == Some(i),
                    ..DriveStateDto::default()
                };
                match &d.disk {
                    None => base,
                    Some(disk) => DriveStateDto {
                        loaded: true,
                        name: Some(disk.name.clone()),
                        format: Some(disk.format().extension().to_string()),
                        cylinders: disk.cylinders(),
                        heads: disk.heads(),
                        sectors: disk.sector_count(),
                        write_protected: disk.write_protected,
                        modified: disk.modified(),
                        unsaved: disk.unsaved(),
                        ..base
                    },
                }
            })
            .collect();
        DiskStateDto {
            controller: self.plugged,
            dos: match self.kind {
                BoardKind::Coco2 => "Disk Extended Color BASIC 1.1".into(),
                BoardKind::Dragon32 => "DragonDOS 1.0".into(),
            },
            motor,
            drives,
            hides_ay: false,
        }
    }

    pub fn io_registers(&self) -> Vec<IoRegisterView> {
        if !self.plugged {
            return Vec::new();
        }
        let reg = |address: u16, name: &str, value: u8| IoRegisterView {
            address,
            name: name.into(),
            value,
        };
        let (base, latch) = match self.kind {
            BoardKind::Coco2 => (0xFF48, 0xFF40),
            BoardKind::Dragon32 => (0xFF40, 0xFF48),
        };
        let mut out = vec![
            reg(base, "FDC status", self.peek(base)),
            reg(base + 1, "FDC track", self.fdc.track_register()),
            reg(base + 2, "FDC sector", self.fdc.sector_register()),
            reg(base + 3, "FDC data", self.fdc.data_register()),
            reg(latch, "FDC drive latch", self.latch),
        ];
        out.sort_by_key(|r| r.address);
        out
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    const HZ: u32 = 2 * 894_886;

    fn coco() -> DiskController {
        let mut c = DiskController::new(BoardKind::Coco2);
        c.plugged = true;
        c.insert(0, builtin_disk("nitros9-1"));
        c
    }

    fn run_until(c: &mut DiskController, ticks: u32, done: impl Fn(&DiskController) -> bool) {
        for _ in 0..ticks {
            if done(c) {
                return;
            }
            c.tick(1, HZ);
        }
        panic!("condition not reached");
    }

    #[test]
    fn builtin_disks_are_double_sided_os9_disks() {
        for id in ["nitros9-1", "nitros9-2"] {
            let disk = builtin_disk(id).expect(id);
            assert_eq!((disk.cylinders(), disk.heads(), disk.sector_count()), (40, 2, 1440));
        }
        assert!(builtin_disk("other").is_none());
        // Disk BASIC's DOS command wants "OS" at the start of track 34.
        let disk = builtin_disk("nitros9-1").unwrap();
        let track = disk.track(34, 0).unwrap();
        let first = track.sectors.iter().find(|s| s.r == 1).unwrap();
        assert_eq!(&first.data.as_ref().unwrap()[..2], b"OS");
    }

    #[test]
    fn halt_waits_for_every_byte_and_nmi_ends_the_transfer() {
        let mut c = coco();
        c.write(0xFF40, 0x29); // drive 0, motor, double density
        c.write(0xFF49, 0);
        c.write(0xFF4A, 1);
        c.write(0xFF48, 0x80);
        assert!(!c.halt());
        c.write(0xFF40, 0xA9); // HALT on
        let mut bytes = 0;
        while !c.nmi_level {
            assert!(c.halt());
            run_until(&mut c, 800_000, |c| !c.halt());
            if c.fdc.drq() {
                c.read(0xFF4B);
                bytes += 1;
            }
        }
        assert_eq!(bytes, 256);
        assert!(!c.halt(), "INTRQ releases the CPU");
        assert!(c.take_nmi());
        assert!(!c.take_nmi(), "one edge");
        assert_eq!(c.read(0xFF48) & 0x9D, 0);
    }

    #[test]
    fn latch_selects_drive_and_side() {
        let mut c = coco();
        for (latch, drive, head) in [
            (0x08, None, 0),
            (0x09, Some(0), 0),
            (0x4A, Some(1), 1),
            (0x0C, Some(2), 0),
            (0x48, Some(3), 0),
        ] {
            c.write(0xFF40, latch);
            assert_eq!((c.selected(), c.head()), (drive, head), "latch {latch:02X}");
        }
        c.reset();
        assert!(!c.motor());
    }

    #[test]
    fn dragon_wiring() {
        let mut c = DiskController::new(BoardKind::Dragon32);
        c.plugged = true;
        c.insert(1, Some(DiskImage::blank_formatted("d".into())));
        c.write(0xFF48, 0x25); // drive 1, motor, NMI
        c.write(0xFF42, 3);
        c.write(0xFF40, 0x88);
        assert!(!c.cart_line());
        run_until(&mut c, 800_000, |c| c.cart_line());
        assert_eq!(c.read(0xFF43), 0xFF);
        assert!(!c.cart_line(), "reading the byte clears DRQ");
        assert!(!c.halt(), "no HALT on the Dragon");
        run_until(&mut c, 800_000, |c| c.nmi_level);
        assert!(c.take_nmi());
    }

    /// Every step of a seek is heard at the moment the head moves.
    #[test]
    fn seek_clicks_with_the_head() {
        let mut c = coco();
        c.write(0xFF40, 0x29); // drive 0, motor
        c.render_audio(2 * 44_100);
        c.drain_audio();
        c.write(0xFF4B, 6);
        c.write(0xFF48, 0x13); // seek, 30 ms per track
        // One sample at a time, for 300 ms.
        let (mut moves, mut cylinder) = (Vec::new(), 0);
        for sample in 0..13_230 {
            c.tick(1, 44_100);
            if c.state().drives[0].cylinder != cylinder {
                cylinder = c.state().drives[0].cylinder;
                moves.push(sample);
            }
            c.render_audio(1);
        }
        let audio = c.drain_audio();
        assert_eq!(audio.len(), 13_230);
        assert_eq!(moves.len(), 6);
        let peak = |from: usize, len: usize| {
            audio[from..from + len].iter().fold(0.0f32, |m, s| m.max(s.abs()))
        };
        for &at in &moves {
            // 5 ms from the step on against the 5 ms before the next one.
            assert!(peak(at, 220) > 4.0 * peak(at + 1100, 220), "step at sample {at}");
        }
        assert!(moves.windows(2).all(|m| (m[1] - m[0]).abs_diff(1323) <= 1));
        // Nothing of this is left without the controller.
        c.plugged = false;
        c.render_audio(44_100);
        c.drain_audio();
        c.render_audio(1000);
        assert!(c.drain_audio().iter().all(|s| *s == 0.0));
    }

    #[test]
    fn unplugged_controller_is_invisible() {
        let mut c = coco();
        c.plugged = false;
        assert!(!c.handles(0xFF48));
        assert!(c.io_registers().is_empty());
        c.write(0xFF40, 0xA9);
        assert!(!c.halt());
    }

    #[test]
    fn debugger_reads_have_no_side_effects() {
        let mut c = coco();
        c.write(0xFF40, 0x29);
        c.write(0xFF4A, 1);
        c.write(0xFF48, 0x80);
        run_until(&mut c, 800_000, |c| c.fdc.drq());
        assert_eq!(c.peek(0xFF48) & 0x03, 0x03);
        c.peek(0xFF4B);
        c.io_registers();
        assert!(c.fdc.drq());
    }

    #[test]
    fn state_round_trip() {
        let mut c = coco();
        c.write(0xFF40, 0x29);
        c.tick(12_345, HZ);
        let json = serde_json::to_value(&c).unwrap();
        let back: DiskController = serde_json::from_value(json).unwrap();
        assert_eq!(back.state(), c.state());
        assert_eq!(back.disk(0), c.disk(0));
    }
}
