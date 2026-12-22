//! Western Digital WD1793 / WD2797 floppy disk controller at 1 MHz (5.25").
//!
//! Registers (A1 A0): 0 status / command, 1 track, 2 sector, 3 data.
//!
//! The chip is modelled on the time axis of the disk: the position under the
//! head follows from the time and the 200 ms per turn, so seeking, waiting for
//! a sector and the 32 us per byte (64 us in single density) take as long as
//! on the hardware. A byte that is not fetched or supplied in time sets Lost
//! Data. READY is tied high, as on the CoCo and Dragon controllers; with no
//! disk or a stopped motor there are simply no index pulses, so a search waits
//! until the software gives up and forces an interrupt.
//!
//! Differences of the WD2797: bit 1 of Type II / III commands drives the side
//! select output (WD1793: enables the side comparison with bit 3), and bit 3
//! of Type II commands selects the sector length table.

use serde::{Deserialize, Serialize};

use crate::disk_image::{sector_len, DiskImage, SectorPos, Track, CELLS_PER_TURN, MAX_CYLINDERS};

const MS: u64 = 1_000_000;
/// One cell: 32 us.
const CELL_NS: u64 = 32_000;
/// Index pulse width.
const INDEX_NS: u64 = 4 * MS;
/// Head settling time (E flag, verify) at 1 MHz.
const SETTLE_NS: u64 = 30 * MS;
/// Command overhead when nothing mechanical happens.
const OVERHEAD_NS: u64 = 100_000;
/// Stepping rates r1 r0 at 1 MHz.
const STEP_NS: [u64; 4] = [6 * MS, 12 * MS, 20 * MS, 30 * MS];
/// Turns without the wanted ID field before Record Not Found.
const SEARCH_TURNS: u64 = 5;
/// How often a search looks again while no disk is turning.
const NO_DISK_POLL_NS: u64 = 10 * MS;
/// DR must be loaded this many cells after the first DRQ of Write Sector.
const WRITE_DEADLINE_CELLS: u64 = 9;

const ST_BUSY: u8 = 0x01;
const ST_INDEX_DRQ: u8 = 0x02;
const ST_TRACK0_LOST: u8 = 0x04;
const ST_CRC: u8 = 0x08;
const ST_SEEK_RNF: u8 = 0x10;
const ST_HEAD_TYPE: u8 = 0x20;
const ST_PROTECT: u8 = 0x40;

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum FdcModel {
    Wd1793,
    Wd2797,
}

/// A drive: the disk in it and the head position.
#[derive(Debug, Clone, Default, Serialize, Deserialize)]
pub struct Drive {
    pub disk: Option<DiskImage>,
    pub cylinder: usize,
}

/// What the controller is connected to right now.
pub struct Bus<'a> {
    /// Selected drive.
    pub drive: Option<&'a mut Drive>,
    pub head: usize,
    pub motor: bool,
}

impl Bus<'_> {
    fn turning(&self) -> bool {
        self.motor && self.drive.as_ref().is_some_and(|d| d.disk.is_some())
    }

    fn at_track0(&self) -> bool {
        self.drive.as_ref().is_some_and(|d| d.cylinder == 0)
    }

    fn protected(&self) -> bool {
        self.drive
            .as_ref()
            .and_then(|d| d.disk.as_ref())
            .is_some_and(|d| d.write_protected)
    }

    fn track(&self) -> Option<&Track> {
        let drive = self.drive.as_ref()?;
        drive.disk.as_ref()?.track(drive.cylinder, self.head)
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
enum State {
    Idle,
    /// Type I: next step (or the end of stepping) at `due`.
    Step { single: bool },
    /// Type I: settle, then compare the track number.
    Settle,
    /// Search for an ID field; `until` = 0: not started. `Search::index` is
    /// the sector found, evaluated at `due`.
    Search { purpose: Purpose, until: u64, found: Option<usize> },
    /// Read Sector: byte `pos` arrives at `due`.
    Read { index: usize, pos: usize, len: usize },
    /// Write Sector: DRQ raised, waiting for the first byte.
    WriteFirst { index: usize, len: usize },
    Write { index: usize, len: usize, start: u64 },
    /// Read Address: byte `pos` of the ID field.
    ReadId { bytes: [u8; 6], pos: usize },
    /// Read / Write Track: wait for the index hole.
    AwaitIndex { write: bool },
    ReadTrack { pos: usize },
    WriteTrack { until: u64 },
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
enum Purpose {
    Verify,
    Read,
    Write,
    Address,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Wd179x {
    model: FdcModel,
    command: u8,
    track: u8,
    sector: u8,
    data: u8,
    /// Latched status bits (live inputs are merged on read).
    status: u8,
    /// Status bits have the Type I meaning.
    type1: bool,
    drq: bool,
    intrq: bool,
    /// INTRQ held by an immediate Force Interrupt ($D8).
    held: bool,
    /// Force Interrupt on the next index pulse ($D4).
    on_index: bool,
    step_in: bool,
    double_density: bool,
    /// WD2797 side select output.
    side: bool,
    state: State,
    /// Time (ns) since power-up and of the next event.
    now: u64,
    due: u64,
    /// Bytes collected by Write Sector / Write Track, or the raw track that
    /// Read Track returns.
    buffer: Vec<u8>,
    /// There was a step pulse since the last [`Self::take_step`].
    #[serde(skip)]
    stepped: bool,
}

impl Wd179x {
    pub fn new(model: FdcModel) -> Self {
        Self {
            model,
            command: 0,
            track: 0,
            sector: 1,
            data: 0,
            status: 0,
            type1: true,
            drq: false,
            intrq: false,
            held: false,
            on_index: false,
            step_in: false,
            double_density: true,
            side: false,
            state: State::Idle,
            now: 0,
            due: u64::MAX,
            buffer: Vec::new(),
            stepped: false,
        }
    }

    /// /MR: idle, sector register 1. The disk keeps turning.
    pub fn reset(&mut self) {
        let now = self.now;
        *self = Self::new(self.model);
        self.now = now;
    }

    pub fn drq(&self) -> bool {
        self.drq
    }

    pub fn intrq(&self) -> bool {
        self.intrq
    }

    pub fn side(&self) -> bool {
        self.side
    }

    /// True once after a step pulse.
    pub fn take_step(&mut self) -> bool {
        std::mem::take(&mut self.stepped)
    }

    pub fn busy(&self) -> bool {
        self.status & ST_BUSY != 0
    }

    pub fn track_register(&self) -> u8 {
        self.track
    }

    pub fn sector_register(&self) -> u8 {
        self.sector
    }

    pub fn data_register(&self) -> u8 {
        self.data
    }

    /// DDEN input: true = double density (MFM).
    pub fn set_double_density(&mut self, on: bool) {
        self.double_density = on;
    }

    // ---- registers ----------------------------------------------------------

    pub fn read(&mut self, reg: u8, bus: &Bus) -> u8 {
        let value = self.peek(reg, bus);
        match reg & 3 {
            0 => self.intrq = self.held,
            3 => self.drq = false,
            _ => {}
        }
        value
    }

    /// Register value without side effects.
    pub fn peek(&self, reg: u8, bus: &Bus) -> u8 {
        match reg & 3 {
            0 => self.status(bus),
            1 => self.track,
            2 => self.sector,
            _ => self.data,
        }
    }

    pub fn write(&mut self, reg: u8, value: u8, bus: &mut Bus) {
        match reg & 3 {
            0 => self.start(value, bus),
            1 => self.track = value,
            2 => self.sector = value,
            _ => {
                self.data = value;
                self.drq = false;
            }
        }
    }

    fn status(&self, bus: &Bus) -> u8 {
        let mut st = self.status;
        if self.type1 {
            if bus.turning() && self.now % turn_ns() < INDEX_NS {
                st |= ST_INDEX_DRQ;
            }
            if bus.at_track0() {
                st |= ST_TRACK0_LOST;
            }
            if bus.protected() {
                st |= ST_PROTECT;
            }
        } else if self.drq {
            st |= ST_INDEX_DRQ;
        }
        st
    }

    // ---- commands -----------------------------------------------------------

    fn start(&mut self, command: u8, bus: &mut Bus) {
        if command & 0xF0 == 0xD0 {
            self.force_interrupt(command);
            return;
        }
        if self.busy() {
            return;
        }
        self.command = command;
        self.intrq = false;
        self.held = false;
        self.on_index = false;
        self.drq = false;
        self.status = ST_BUSY;
        self.type1 = command & 0x80 == 0;
        if self.type1 {
            self.start_type1(command);
            return;
        }
        if self.model == FdcModel::Wd2797 {
            self.side = command & 0x02 != 0;
        }
        let settle = if command & 0x04 != 0 { SETTLE_NS } else { OVERHEAD_NS };
        let writes = matches!(command & 0xF0, 0xA0 | 0xB0 | 0xF0);
        if writes && bus.protected() {
            self.status |= ST_PROTECT;
            self.finish();
            return;
        }
        match command & 0xF0 {
            0x80 | 0x90 => self.search(Purpose::Read, settle),
            0xA0 | 0xB0 => self.search(Purpose::Write, settle),
            0xC0 => self.search(Purpose::Address, settle),
            _ => {
                let write = command & 0xF0 == 0xF0;
                // Write Track asks for its first byte before the index hole.
                self.drq = write;
                self.buffer.clear();
                self.state = State::AwaitIndex { write };
                self.due = self.next_index(self.now + settle);
            }
        }
    }

    fn start_type1(&mut self, command: u8) {
        if command & 0x08 != 0 {
            self.status |= ST_HEAD_TYPE;
        }
        let restore = command & 0xF0 == 0;
        let single = command & 0xE0 != 0;
        if restore {
            self.track = 0xFF;
            self.data = 0;
        }
        match command & 0x60 {
            0x40 => self.step_in = true,
            0x60 => self.step_in = false,
            _ => {}
        }
        self.state = State::Step { single };
        self.due = self.now + OVERHEAD_NS;
    }

    fn force_interrupt(&mut self, command: u8) {
        if self.busy() {
            self.status &= !ST_BUSY;
            self.drq = false;
        } else {
            self.status = 0;
            self.type1 = true;
        }
        self.state = State::Idle;
        self.due = u64::MAX;
        self.on_index = command & 0x04 != 0;
        self.held = command & 0x08 != 0;
        if self.on_index {
            self.due = self.next_index(self.now);
        }
        if self.held {
            self.intrq = true;
        }
    }

    fn finish(&mut self) {
        self.status &= !ST_BUSY;
        self.state = State::Idle;
        self.due = u64::MAX;
        self.intrq = true;
    }

    fn fail(&mut self, status: u8) {
        self.status |= status;
        self.finish();
    }

    // ---- time ---------------------------------------------------------------

    /// Next time the index hole passes at or after `from`.
    fn next_index(&self, from: u64) -> u64 {
        from.div_ceil(turn_ns()) * turn_ns()
    }

    pub fn advance(&mut self, ns: u64, bus: &mut Bus) {
        let target = self.now + ns;
        while self.due <= target {
            self.now = self.due.max(self.now);
            self.event(bus);
        }
        self.now = target;
    }

    fn event(&mut self, bus: &mut Bus) {
        match self.state.clone() {
            State::Idle => {
                self.due = u64::MAX;
                if self.on_index {
                    if bus.turning() {
                        self.intrq = true;
                    }
                    self.due = self.next_index(self.now + 1);
                }
            }
            State::Step { single } => self.step_event(single, bus),
            State::Settle => self.search(Purpose::Verify, 0),
            State::Search { purpose, until, found } => {
                self.search_event(purpose, until, found, bus);
            }
            State::Read { index, pos, len } => self.read_event(index, pos, len, bus),
            State::WriteFirst { index, len } => {
                if !self.drq && self.buffer.is_empty() {
                    // Loaded in time: writing starts with the data field.
                    let gap = if self.double_density { 38 } else { 2 * 18 };
                    let start = self.now - WRITE_DEADLINE_CELLS * CELL_NS - 2 * CELL_NS;
                    self.state = State::Write { index, len, start };
                    self.due = start + gap * CELL_NS;
                } else {
                    self.drq = false;
                    self.fail(ST_TRACK0_LOST);
                }
            }
            State::Write { index, len, .. } => self.write_event(index, len, bus),
            State::ReadId { bytes, pos } => {
                if pos == bytes.len() {
                    self.finish();
                    return;
                }
                self.deliver(bytes[pos]);
                self.state = State::ReadId { bytes, pos: pos + 1 };
                self.due = self.now + self.byte_ns();
            }
            State::AwaitIndex { write } => {
                if !bus.turning() {
                    self.due = self.now + turn_ns();
                } else if write {
                    if self.drq {
                        self.drq = false;
                        self.fail(ST_TRACK0_LOST);
                    } else {
                        self.state = State::WriteTrack {
                            until: self.now + turn_ns(),
                        };
                        self.due = self.now;
                    }
                } else {
                    self.buffer = bus.track().map(|t| t.record().0).unwrap_or_default();
                    self.state = State::ReadTrack { pos: 0 };
                    self.due = self.now + self.byte_ns();
                }
            }
            State::ReadTrack { pos } => {
                let step = if self.double_density { 1 } else { 2 };
                if pos >= CELLS_PER_TURN {
                    self.finish();
                    return;
                }
                self.deliver(self.buffer.get(pos).copied().unwrap_or(0));
                self.state = State::ReadTrack { pos: pos + step };
                self.due = self.now + self.byte_ns();
            }
            State::WriteTrack { until } => self.write_track_event(until, bus),
        }
    }

    fn byte_ns(&self) -> u64 {
        if self.double_density {
            CELL_NS
        } else {
            2 * CELL_NS
        }
    }

    /// A byte from the disk reaches the data register.
    fn deliver(&mut self, byte: u8) {
        if self.drq {
            self.status |= ST_TRACK0_LOST;
        }
        self.data = byte;
        self.drq = true;
    }

    /// The disk needs the next byte from the data register.
    fn fetch(&mut self) -> u8 {
        if self.drq {
            self.status |= ST_TRACK0_LOST;
            return 0;
        }
        self.drq = true;
        self.data
    }

    // ---- Type I -------------------------------------------------------------

    /// One turn of the loop in the data sheet's Type I flow chart.
    fn step_event(&mut self, single: bool, bus: &mut Bus) {
        if !single {
            if self.track == self.data {
                self.end_of_steps(OVERHEAD_NS);
                return;
            }
            self.step_in = self.data > self.track;
        }
        if !single || self.command & 0x10 != 0 {
            self.track = if self.step_in {
                self.track.wrapping_add(1)
            } else {
                self.track.wrapping_sub(1)
            };
        }
        if !self.step_in && bus.at_track0() {
            // No command steps out beyond track 0. This ends Restore, and also a
            // Seek from a made-up track number, which boot loaders use instead.
            self.track = 0;
            self.end_of_steps(OVERHEAD_NS);
            return;
        }
        self.move_head(bus);
        let rate = STEP_NS[usize::from(self.command & 3)];
        if single {
            self.end_of_steps(rate);
        } else {
            self.due = self.now + rate;
        }
    }

    fn move_head(&mut self, bus: &mut Bus) {
        if let Some(drive) = bus.drive.as_deref_mut() {
            drive.cylinder = if self.step_in {
                (drive.cylinder + 1).min(MAX_CYLINDERS - 1)
            } else {
                drive.cylinder.saturating_sub(1)
            };
            self.stepped = true;
        }
    }

    fn end_of_steps(&mut self, after: u64) {
        if self.command & 0x04 != 0 {
            self.status |= ST_HEAD_TYPE;
            self.state = State::Settle;
            self.due = self.now + after + SETTLE_NS;
        } else {
            // `Settle` without the verify flag would search: finish directly.
            self.state = State::Search {
                purpose: Purpose::Verify,
                until: u64::MAX,
                found: None,
            };
            self.due = self.now + after;
        }
    }

    // ---- ID field search ----------------------------------------------------

    fn search(&mut self, purpose: Purpose, delay: u64) {
        self.state = State::Search {
            purpose,
            until: 0,
            found: None,
        };
        self.due = self.now + delay;
    }

    fn search_event(&mut self, purpose: Purpose, until: u64, found: Option<usize>, bus: &mut Bus) {
        if until == u64::MAX {
            // Type I without verify.
            self.finish();
            return;
        }
        if !bus.turning() {
            self.due = self.now + NO_DISK_POLL_NS;
            self.state = State::Search {
                purpose,
                until: 0,
                found: None,
            };
            return;
        }
        if let Some(index) = found {
            let sector = bus.track().and_then(|t| t.sectors.get(index)).cloned();
            if let Some(sector) = sector {
                match purpose {
                    Purpose::Verify => {
                        self.status &= !ST_CRC;
                        self.finish();
                    }
                    Purpose::Address => {
                        let crc = sector.id_crc();
                        if !sector.id_crc_ok {
                            self.status |= ST_CRC;
                        }
                        self.sector = sector.c;
                        let bytes = [
                            sector.c,
                            sector.h,
                            sector.r,
                            sector.n,
                            (crc >> 8) as u8,
                            crc as u8,
                        ];
                        self.state = State::ReadId { bytes, pos: 0 };
                    }
                    Purpose::Read => {
                        self.status &= !ST_CRC;
                        let len = self.transfer_len(sector.n);
                        self.state = State::Read { index, pos: 0, len };
                        let (_, positions) = bus.track().expect("track").record();
                        let pos = positions[index];
                        self.due = self.now
                            + (pos.data - pos.id_end) as u64 * CELL_NS
                            + self.byte_ns();
                    }
                    Purpose::Write => {
                        self.status &= !ST_CRC;
                        self.buffer.clear();
                        self.drq = true;
                        let len = self.transfer_len(sector.n);
                        self.state = State::WriteFirst { index, len };
                        // DRQ comes two bytes after the ID field; folding that
                        // into the deadline gives the CPU the same time.
                        self.due = self.now + (2 + WRITE_DEADLINE_CELLS) * CELL_NS;
                    }
                }
                return;
            }
        }
        // First look, or the previous target vanished with a disk change.
        let until = if until == 0 {
            self.now + SEARCH_TURNS * turn_ns()
        } else {
            until
        };
        match self.next_id(purpose, bus) {
            Some((index, at)) if at <= until => {
                self.state = State::Search {
                    purpose,
                    until,
                    found: Some(index),
                };
                self.due = at;
            }
            _ if self.now >= until => self.fail(ST_SEEK_RNF),
            _ => {
                self.state = State::Search {
                    purpose,
                    until,
                    found: None,
                };
                self.due = until;
            }
        }
    }

    /// The matching ID field that ends next, and when.
    fn next_id(&mut self, purpose: Purpose, bus: &Bus) -> Option<(usize, u64)> {
        let track = bus.track()?;
        let positions: Vec<SectorPos> = track.record().1;
        let turn_start = self.now - self.now % turn_ns();
        let mut bad_crc = false;
        let mut best: Option<(usize, u64)> = None;
        for (index, (s, pos)) in track.sectors.iter().zip(&positions).enumerate() {
            if s.fm == self.double_density {
                continue;
            }
            let wanted = match purpose {
                Purpose::Address => true,
                Purpose::Verify => s.c == self.track,
                Purpose::Read | Purpose::Write => {
                    let compare_side =
                        self.model == FdcModel::Wd1793 && self.command & 0x02 != 0;
                    s.c == self.track
                        && s.r == self.sector
                        && (!compare_side || s.h & 1 == (self.command >> 3) & 1)
                        && (purpose == Purpose::Write || s.data.is_some())
                }
            };
            if !wanted {
                continue;
            }
            if !s.id_crc_ok && purpose != Purpose::Address {
                bad_crc = true;
                continue;
            }
            let mut at = turn_start + pos.id_end as u64 * CELL_NS;
            if at <= self.now {
                at += turn_ns();
            }
            if best.is_none_or(|(_, t)| at < t) {
                best = Some((index, at));
            }
        }
        if bad_crc {
            self.status |= ST_CRC;
        }
        best
    }

    /// Bytes transferred for a sector with size code `n`.
    fn transfer_len(&self, n: u8) -> usize {
        if self.model == FdcModel::Wd2797 && self.command & 0x08 == 0 {
            [256, 512, 1024, 128][usize::from(n & 3)]
        } else {
            sector_len(n)
        }
    }

    // ---- Type II ------------------------------------------------------------

    fn read_event(&mut self, index: usize, pos: usize, len: usize, bus: &mut Bus) {
        let Some(sector) = bus.track().and_then(|t| t.sectors.get(index)) else {
            // The disk was removed while reading.
            self.fail(ST_SEEK_RNF);
            return;
        };
        let deleted = sector.deleted;
        let crc_ok = sector.data_crc_ok && sector.data.as_ref().is_some_and(|d| d.len() == len);
        if pos < len {
            let byte = sector.data.as_ref().and_then(|d| d.get(pos).copied());
            self.deliver(byte.unwrap_or(0x4E));
            self.state = State::Read {
                index,
                pos: pos + 1,
                len,
            };
            // After the last byte the two CRC bytes pass the head.
            let bytes = if pos + 1 == len { 2 } else { 1 };
            self.due = self.now + bytes * self.byte_ns();
            return;
        }
        if deleted {
            self.status |= ST_HEAD_TYPE;
        }
        if !crc_ok {
            self.fail(ST_CRC);
        } else {
            self.sector_done(Purpose::Read);
        }
    }

    fn write_event(&mut self, index: usize, len: usize, bus: &mut Bus) {
        if self.buffer.len() < len {
            // The last byte raises no further request.
            let last = self.buffer.len() + 1 == len;
            let byte = self.fetch();
            if last {
                self.drq = false;
            }
            self.buffer.push(byte);
            let bytes = if last { 4 } else { 1 };
            self.due = self.now + bytes * self.byte_ns();
            return;
        }
        let data = std::mem::take(&mut self.buffer);
        let deleted = self.command & 0x01 != 0;
        let head = bus.head;
        if let Some(drive) = bus.drive.as_deref_mut() {
            let cylinder = drive.cylinder;
            if let Some(disk) = drive.disk.as_mut() {
                disk.write_sector(cylinder, head, index, data, deleted);
            }
        }
        self.sector_done(Purpose::Write);
    }

    fn sector_done(&mut self, purpose: Purpose) {
        if self.command & 0x10 != 0 {
            // Multiple records: go on until a sector is not found.
            self.sector = self.sector.wrapping_add(1);
            self.search(purpose, 0);
        } else {
            self.finish();
        }
    }

    // ---- Type III -----------------------------------------------------------

    fn write_track_event(&mut self, until: u64, bus: &mut Bus) {
        if self.now < until {
            let byte = self.fetch();
            self.buffer.push(byte);
            // $F7 writes two CRC bytes.
            let bytes = if byte == 0xF7 { 2 } else { 1 };
            self.due = (self.now + bytes * self.byte_ns()).min(until);
            return;
        }
        self.drq = false;
        let bytes = std::mem::take(&mut self.buffer);
        let head = bus.head;
        let fm = !self.double_density;
        if let Some(drive) = bus.drive.as_deref_mut() {
            let cylinder = drive.cylinder;
            if let Some(disk) = drive.disk.as_mut() {
                disk.write_track(cylinder, head, Track::from_format_stream(&bytes, fm));
            }
        }
        self.finish();
    }
}

fn turn_ns() -> u64 {
    CELLS_PER_TURN as u64 * CELL_NS
}

#[cfg(test)]
mod tests {
    use super::*;

    struct Rig {
        fdc: Wd179x,
        drive: Drive,
        head: usize,
        motor: bool,
    }

    impl Rig {
        fn new(model: FdcModel) -> Self {
            let file: Vec<u8> = (0..40 * 18usize)
                .flat_map(|lsn| (0..256usize).map(move |i| (lsn * 7 + i) as u8))
                .collect();
            Self {
                fdc: Wd179x::new(model),
                drive: Drive {
                    disk: Some(DiskImage::load("t.dsk".into(), &file).unwrap()),
                    cylinder: 3,
                },
                head: 0,
                motor: true,
            }
        }

        fn with<R>(&mut self, f: impl FnOnce(&mut Wd179x, &mut Bus) -> R) -> R {
            let mut bus = Bus {
                drive: Some(&mut self.drive),
                head: self.head,
                motor: self.motor,
            };
            f(&mut self.fdc, &mut bus)
        }

        fn write(&mut self, reg: u8, value: u8) {
            self.with(|f, b| f.write(reg, value, b));
        }

        fn read(&mut self, reg: u8) -> u8 {
            self.with(|f, b| f.read(reg, b))
        }

        fn run(&mut self, ns: u64) {
            self.with(|f, b| f.advance(ns, b));
        }

        /// Run until INTRQ, serving data requests; returns the bytes read and
        /// the elapsed time.
        fn transfer(&mut self, output: &[u8], limit_ms: u64) -> (Vec<u8>, u64) {
            let mut input = Vec::new();
            let mut out = output.iter();
            let start = self.fdc.now;
            while !self.fdc.intrq() && self.fdc.now - start < limit_ms * MS {
                self.run(8_000);
                if self.fdc.drq() {
                    if output.is_empty() {
                        input.push(self.read(3));
                    } else if let Some(&b) = out.next() {
                        self.write(3, b);
                    }
                }
            }
            (input, self.fdc.now - start)
        }

        fn seek(&mut self, track: u8) {
            self.write(3, track);
            self.write(0, 0x14);
            self.transfer(&[], 3_000);
        }
    }

    #[test]
    fn restore_steps_to_track_0() {
        let mut rig = Rig::new(FdcModel::Wd1793);
        rig.write(0, 0x03);
        assert_eq!(rig.read(0) & ST_BUSY, ST_BUSY);
        let (_, ns) = rig.transfer(&[], 1_000);
        assert!((85 * MS..100 * MS).contains(&ns), "3 steps of 30 ms: {ns}");
        assert_eq!(rig.drive.cylinder, 0);
        assert_eq!(rig.read(1), 0);
        assert_eq!(rig.read(0) & (ST_BUSY | ST_TRACK0_LOST), ST_TRACK0_LOST);
        assert!(!rig.fdc.intrq(), "reading the status clears INTRQ");
    }

    /// Data sheet, Type I flow: "head at track 0 and direction = 0" loads 0 into
    /// the track register and ends the stepping, whatever the command.
    #[test]
    fn no_command_steps_out_beyond_track_0() {
        let mut rig = Rig::new(FdcModel::Wd1793);
        // The NitrOS-9 boot loader: Seek from 255 to 0 with the head on 3.
        rig.write(1, 0xFF);
        rig.write(3, 0);
        rig.write(0, 0x10);
        let (_, ns) = rig.transfer(&[], 3_000);
        assert!((18 * MS..19 * MS).contains(&ns), "3 steps of 6 ms: {ns}");
        assert_eq!((rig.drive.cylinder, rig.read(1)), (0, 0));
        // Step out at track 0, with and without update of the track register.
        for command in [0x60, 0x70] {
            rig.fdc.take_step();
            rig.write(1, 9);
            rig.write(0, command);
            rig.transfer(&[], 100);
            assert_eq!((rig.drive.cylinder, rig.read(1)), (0, 0));
            assert!(!rig.fdc.take_step());
        }
    }

    #[test]
    fn seek_verifies_the_track_number() {
        let mut rig = Rig::new(FdcModel::Wd1793);
        rig.write(1, 3);
        rig.seek(20);
        assert_eq!(rig.drive.cylinder, 20);
        assert_eq!(rig.read(0) & (ST_SEEK_RNF | ST_CRC | ST_BUSY), 0);
        // The register claims track 5 while the head is on 20.
        rig.write(1, 5);
        rig.seek(6);
        assert_eq!(rig.drive.cylinder, 21);
        assert_eq!(rig.read(0) & ST_SEEK_RNF, ST_SEEK_RNF);
    }

    #[test]
    fn step_commands_update_the_track_register_on_request() {
        let mut rig = Rig::new(FdcModel::Wd1793);
        rig.write(1, 3);
        rig.write(0, 0x50); // step in, update
        rig.transfer(&[], 100);
        assert_eq!((rig.drive.cylinder, rig.read(1)), (4, 4));
        rig.write(0, 0x60); // step out, no update
        rig.transfer(&[], 100);
        assert_eq!((rig.drive.cylinder, rig.read(1)), (3, 4));
        rig.write(0, 0x30); // same direction, update
        rig.transfer(&[], 100);
        assert_eq!((rig.drive.cylinder, rig.read(1)), (2, 3));
    }

    #[test]
    fn read_sector_delivers_256_bytes_in_real_time() {
        let mut rig = Rig::new(FdcModel::Wd1793);
        rig.write(1, 3);
        rig.write(2, 7);
        rig.write(0, 0x80);
        let (bytes, ns) = rig.transfer(&[], 1_000);
        let lsn = 3 * 18 + 6;
        let expected: Vec<u8> = (0..256usize).map(|i| (lsn * 7 + i) as u8).collect();
        assert_eq!(bytes, expected);
        assert!(ns < 220 * MS, "within one turn: {ns}");
        assert_eq!(rig.read(0), 0);
    }

    #[test]
    fn late_reads_lose_data() {
        let mut rig = Rig::new(FdcModel::Wd1793);
        rig.write(1, 3);
        rig.write(2, 1);
        rig.write(0, 0x80);
        rig.run(400 * MS);
        assert!(rig.fdc.intrq());
        assert_eq!(rig.read(0) & ST_TRACK0_LOST, ST_TRACK0_LOST);
    }

    #[test]
    fn missing_sector_ends_after_five_turns() {
        let mut rig = Rig::new(FdcModel::Wd1793);
        rig.write(1, 3);
        rig.write(2, 19);
        rig.write(0, 0x80);
        let (bytes, ns) = rig.transfer(&[], 2_000);
        assert!(bytes.is_empty());
        assert!((990 * MS..1_050 * MS).contains(&ns), "{ns}");
        assert_eq!(rig.read(0), ST_SEEK_RNF);
        // Single density finds nothing on a double density track either.
        rig.fdc.set_double_density(false);
        rig.write(2, 1);
        rig.write(0, 0x80);
        rig.transfer(&[], 2_000);
        assert_eq!(rig.read(0), ST_SEEK_RNF);
    }

    #[test]
    fn multiple_sectors_until_not_found() {
        let mut rig = Rig::new(FdcModel::Wd1793);
        rig.write(1, 3);
        rig.write(2, 16);
        rig.write(0, 0x90);
        let (bytes, _) = rig.transfer(&[], 5_000);
        assert_eq!(bytes.len(), 3 * 256);
        assert_eq!(rig.read(2), 19);
        assert_eq!(rig.read(0), ST_SEEK_RNF);
    }

    #[test]
    fn write_sector_and_write_protect() {
        let mut rig = Rig::new(FdcModel::Wd1793);
        rig.write(1, 3);
        rig.write(2, 5);
        rig.write(0, 0xA0);
        let data: Vec<u8> = (0..=255u8).rev().collect();
        rig.transfer(&data, 1_000);
        assert_eq!(rig.read(0), 0);
        rig.write(0, 0x80);
        assert_eq!(rig.transfer(&[], 1_000).0, data);
        assert!(rig.drive.disk.as_ref().unwrap().modified());

        rig.drive.disk.as_mut().unwrap().write_protected = true;
        rig.write(0, 0xA0);
        assert!(rig.fdc.intrq(), "ends at once");
        assert_eq!(rig.read(0), ST_PROTECT);
    }

    #[test]
    fn write_sector_without_data_changes_nothing() {
        let mut rig = Rig::new(FdcModel::Wd1793);
        let before = rig.drive.disk.clone();
        rig.write(1, 3);
        rig.write(2, 5);
        rig.write(0, 0xA0);
        rig.run(1_000 * MS);
        assert_eq!(rig.read(0), ST_TRACK0_LOST);
        assert_eq!(rig.drive.disk, before);
    }

    #[test]
    fn read_address_returns_the_next_id_field() {
        let mut rig = Rig::new(FdcModel::Wd1793);
        rig.write(0, 0xC0);
        let (id, _) = rig.transfer(&[], 1_000);
        assert_eq!(id.len(), 6);
        assert_eq!((id[0], id[1], id[3]), (3, 0, 1));
        assert!((1..=18).contains(&id[2]));
        assert_eq!(rig.read(2), 3, "track number goes to the sector register");
    }

    #[test]
    fn write_track_formats_and_read_track_returns_it() {
        let mut rig = Rig::new(FdcModel::Wd1793);
        rig.drive.disk = Some(DiskImage::unformatted("u".into()));
        let mut bytes = vec![0x4E; 32];
        for r in 1..=18u8 {
            bytes.extend([0; 8]);
            bytes.extend([0xF5, 0xF5, 0xF5, 0xFE, 3, 0, r, 1, 0xF7]);
            bytes.extend([0x4E; 22]);
            bytes.extend([0; 12]);
            bytes.extend([0xF5, 0xF5, 0xF5, 0xFB]);
            bytes.extend([0xE5; 256]);
            bytes.push(0xF7);
            bytes.extend([0x4E; 24]);
        }
        bytes.resize(6400, 0x4E);
        rig.write(0, 0xF0);
        let (_, ns) = rig.transfer(&bytes, 1_000);
        assert!(ns <= 401 * MS);
        assert_eq!(rig.read(0), 0);
        let track = rig.drive.disk.as_ref().unwrap().track(3, 0).unwrap().clone();
        assert_eq!(track.sectors.len(), 18);
        assert!(track.sectors.iter().all(|s| s.data.as_deref() == Some(&[0xE5; 256][..])));

        rig.write(0, 0xE0);
        let (raw, _) = rig.transfer(&[], 1_000);
        assert_eq!(raw.len(), CELLS_PER_TURN);
        assert_eq!(raw, track.record().0);
    }

    #[test]
    fn force_interrupt_and_missing_disk() {
        let mut rig = Rig::new(FdcModel::Wd1793);
        rig.drive.disk = None;
        rig.write(1, 3);
        rig.write(2, 1);
        rig.write(0, 0x80);
        rig.run(5_000 * MS);
        assert_eq!(rig.read(0) & ST_BUSY, ST_BUSY, "no index pulses, no timeout");
        rig.write(0, 0xD0);
        assert_eq!(rig.read(0) & ST_BUSY, 0);
        assert!(!rig.fdc.intrq());
        rig.write(0, 0xD8);
        assert!(rig.fdc.intrq());
        rig.read(0);
        assert!(rig.fdc.intrq(), "held until the next command");
        rig.write(0, 0xD0);
        rig.read(0);
        assert!(!rig.fdc.intrq());
    }

    #[test]
    fn index_pulses_need_a_turning_disk() {
        let mut rig = Rig::new(FdcModel::Wd1793);
        rig.run(10 * MS); // Past the pulse at time 0.
        let pulses = |rig: &mut Rig| {
            let mut count = 0;
            let mut last = false;
            for _ in 0..1000 {
                rig.run(MS);
                let index = rig.read(0) & ST_INDEX_DRQ != 0;
                count += u32::from(index && !last);
                last = index;
            }
            count
        };
        assert_eq!(pulses(&mut rig), 5, "300 rpm");
        rig.motor = false;
        assert_eq!(pulses(&mut rig), 0);
    }

    #[test]
    fn wd2797_side_output_and_length_table() {
        let mut rig = Rig::new(FdcModel::Wd2797);
        rig.write(1, 3);
        rig.write(2, 1);
        rig.write(0, 0x88 | 0x02);
        assert!(rig.fdc.side());
        rig.write(0, 0xD0);
        rig.write(0, 0x88);
        assert!(!rig.fdc.side());
        assert_eq!(rig.transfer(&[], 1_000).0.len(), 256);
        rig.write(0, 0x80);
        assert_eq!(rig.transfer(&[], 1_000).0.len(), 512, "L = 0 shifts the table");
    }
}
