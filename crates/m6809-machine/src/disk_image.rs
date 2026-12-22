//! Floppy disk images: JVC / DSK, VDK and DMK files as tracks of sectors.
//!
//! - JVC (`.dsk`, `.jvc`, `.os9`): plain sectors, optionally preceded by up to
//!   five header bytes (file size modulo 256): sectors per track (18), sides
//!   (1), sector size code (1 = 256 bytes), first sector number (1), sector
//!   attribute flag (0). Without a header the geometry of an OS-9 disk comes
//!   from its identification sector; anything else is 18 sectors, single-sided.
//! - VDK (`.vdk`, Dragon): "dk" header, 18 sectors of 256 bytes per track.
//! - DMK (`.dmk`): raw track contents with a table of ID address marks; keeps
//!   mixed densities, odd sector numbers, deleted data and CRC errors.
//!
//! All formats store both sides of a cylinder one after the other. Sector
//! images carry no rotational order, so the usual interleave is applied: on a
//! real disk, software needs that time between two sectors.
//!
//! Positions on a track are counted in cells of 32 us (one MFM byte at
//! 250 kbit/s, half an FM byte): 6250 cells per turn at 300 rpm.

use serde::{Deserialize, Serialize};

/// 32 us cells per revolution at 300 rpm.
pub const CELLS_PER_TURN: usize = 6250;
/// Cylinders a drive can reach.
pub const MAX_CYLINDERS: usize = 84;
/// Largest accepted image file.
const MAX_FILE_BYTES: usize = 4 * 1024 * 1024;

const DMK_HEADER: usize = 16;
const DMK_IDAMS: usize = 64;
const DMK_TABLE: usize = DMK_IDAMS * 2;
/// VDK header length written for new files.
const VDK_HEADER: usize = 12;

/// Physical distance between consecutive sectors in sector images.
const INTERLEAVE_RSDOS: usize = 5;
const INTERLEAVE_OS9: usize = 3;

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum ImageFormat {
    Jvc,
    Vdk,
    Dmk,
}

impl ImageFormat {
    pub fn extension(self) -> &'static str {
        match self {
            Self::Jvc => "dsk",
            Self::Vdk => "vdk",
            Self::Dmk => "dmk",
        }
    }
}

/// One sector as recorded on the disk.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Sector {
    /// ID field: cylinder, head, sector number, size code.
    pub c: u8,
    pub h: u8,
    pub r: u8,
    pub n: u8,
    /// Single density (FM).
    pub fm: bool,
    /// Deleted data address mark.
    pub deleted: bool,
    pub id_crc_ok: bool,
    /// `None`: the ID field is not followed by a data field.
    pub data: Option<Vec<u8>>,
    pub data_crc_ok: bool,
}

impl Sector {
    fn plain(c: u8, h: u8, r: u8, n: u8, data: Vec<u8>) -> Self {
        Self {
            c,
            h,
            r,
            n,
            fm: false,
            deleted: false,
            id_crc_ok: true,
            data: Some(data),
            data_crc_ok: true,
        }
    }

    /// CRC of the ID field as recorded (inverted when it is bad).
    pub fn id_crc(&self) -> u16 {
        let mut crc = crc_start(self.fm);
        for b in [0xFE, self.c, self.h, self.r, self.n] {
            crc = crc_byte(crc, b);
        }
        if self.id_crc_ok {
            crc
        } else {
            !crc
        }
    }

    fn mark(&self) -> u8 {
        if self.deleted {
            0xF8
        } else {
            0xFB
        }
    }

    fn data_crc(&self) -> u16 {
        let mut crc = crc_byte(crc_start(self.fm), self.mark());
        for &b in self.data.as_deref().unwrap_or(&[]) {
            crc = crc_byte(crc, b);
        }
        if self.data_crc_ok {
            crc
        } else {
            !crc
        }
    }

    /// Cells per byte of this sector.
    pub fn cells_per_byte(&self) -> usize {
        1 + usize::from(self.fm)
    }
}

/// Bytes in a sector with IBM size code `n`.
pub fn sector_len(n: u8) -> usize {
    128 << (n & 3)
}

/// CRC-16 (CCITT) as the controller computes it.
fn crc_byte(mut crc: u16, byte: u8) -> u16 {
    crc ^= u16::from(byte) << 8;
    for _ in 0..8 {
        crc = if crc & 0x8000 != 0 {
            (crc << 1) ^ 0x1021
        } else {
            crc << 1
        };
    }
    crc
}

/// CRC before the address mark: preset, plus the three $A1 sync bytes in MFM.
fn crc_start(fm: bool) -> u16 {
    if fm {
        0xFFFF
    } else {
        0xCDB4
    }
}

/// Where a sector lies on the track (cell numbers).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct SectorPos {
    /// The $FE address mark.
    pub id_mark: usize,
    /// First cell after the CRC of the ID field.
    pub id_end: usize,
    /// First data byte.
    pub data: usize,
}

/// One side of a cylinder: its sectors in rotational order. No sectors means
/// an unformatted track.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct Track {
    pub sectors: Vec<Sector>,
}

/// Gap lengths in bytes: after the index hole, sync before the ID field, after
/// the ID field, sync before the data field, after the data field.
struct Gaps {
    index: usize,
    id_sync: usize,
    after_id: usize,
    data_sync: usize,
    after_data: usize,
}

const MFM_GAPS: Gaps = Gaps {
    index: 32,
    id_sync: 8,
    after_id: 22,
    data_sync: 12,
    after_data: 24,
};
const FM_GAPS: Gaps = Gaps {
    index: 16,
    id_sync: 6,
    after_id: 11,
    data_sync: 6,
    after_data: 12,
};

fn gaps(fm: bool) -> &'static Gaps {
    if fm {
        &FM_GAPS
    } else {
        &MFM_GAPS
    }
}

impl Track {
    /// Gap 3 in bytes: shortened when the sectors would not fit into one turn.
    fn gap3(&self, fm: bool) -> usize {
        let fixed: usize = self
            .sectors
            .iter()
            .map(|s| {
                let g = gaps(s.fm);
                let marks = if s.fm { 2 } else { 8 };
                let data = s.data.as_ref().map_or(0, |d| d.len() + 2);
                (g.id_sync + marks + 6 + g.after_id + g.data_sync + data) * s.cells_per_byte()
            })
            .sum();
        let lead = self.sectors.first().map_or(0, |s| gaps(s.fm).index * s.cells_per_byte());
        let free = CELLS_PER_TURN.saturating_sub(fixed + lead);
        let per_sector = free / self.sectors.len().max(1) / (1 + usize::from(fm));
        per_sector.clamp(1, gaps(fm).after_data)
    }

    /// Record the track. FM bytes are stored twice, as in a DMK file.
    /// Returns the cells and the position of every sector.
    pub fn record(&self) -> (Vec<u8>, Vec<SectorPos>) {
        struct Tape {
            cells: Vec<u8>,
            fm: bool,
        }
        impl Tape {
            fn put(&mut self, byte: u8) {
                self.cells.push(byte);
                if self.fm {
                    self.cells.push(byte);
                }
            }
            fn fill(&mut self, byte: u8, count: usize) {
                for _ in 0..count {
                    self.put(byte);
                }
            }
            fn crc(&mut self, crc: u16) {
                self.put((crc >> 8) as u8);
                self.put(crc as u8);
            }
        }
        let first_fm = self.sectors.first().is_some_and(|s| s.fm);
        let filler = |fm: bool| if fm { 0xFF } else { 0x4E };
        let mut tape = Tape {
            cells: Vec::with_capacity(CELLS_PER_TURN),
            fm: first_fm,
        };
        let mut positions = Vec::with_capacity(self.sectors.len());
        tape.fill(filler(first_fm), gaps(first_fm).index);
        for s in &self.sectors {
            tape.fm = s.fm;
            let g = gaps(s.fm);
            tape.fill(0x00, g.id_sync);
            if !s.fm {
                tape.fill(0xA1, 3);
            }
            let id_mark = tape.cells.len();
            for b in [0xFE, s.c, s.h, s.r, s.n] {
                tape.put(b);
            }
            tape.crc(s.id_crc());
            let id_end = tape.cells.len();
            tape.fill(filler(s.fm), g.after_id);
            tape.fill(0x00, g.data_sync);
            let mut data = tape.cells.len();
            if let Some(bytes) = &s.data {
                if !s.fm {
                    tape.fill(0xA1, 3);
                }
                tape.put(s.mark());
                data = tape.cells.len();
                for &b in bytes {
                    tape.put(b);
                }
                tape.crc(s.data_crc());
            }
            tape.fill(filler(s.fm), self.gap3(s.fm));
            positions.push(SectorPos {
                id_mark,
                id_end,
                data,
            });
        }
        while tape.cells.len() < CELLS_PER_TURN {
            tape.cells.push(filler(tape.fm));
        }
        (tape.cells, positions)
    }

    /// Track produced by the controller's Write Track command from the bytes
    /// the CPU supplied: `$F5` = sync, `$F6` = index sync, `$F7` = two CRC
    /// bytes, `$FE` and `$F8`-`$FB` = address marks.
    pub fn from_format_stream(bytes: &[u8], fm: bool) -> Self {
        let mut sectors: Vec<Sector> = Vec::new();
        let mut i = 0;
        let mut synced = fm;
        while i < bytes.len() {
            let b = bytes[i];
            i += 1;
            match b {
                0xF5 if !fm => synced = true,
                0xFE if synced && i + 4 <= bytes.len() => {
                    let id = &bytes[i..i + 4];
                    i += 4;
                    sectors.push(Sector {
                        c: id[0],
                        h: id[1],
                        r: id[2],
                        n: id[3],
                        fm,
                        deleted: false,
                        id_crc_ok: bytes.get(i) == Some(&0xF7),
                        data: None,
                        data_crc_ok: true,
                    });
                    synced = fm;
                }
                0xF8..=0xFB if synced => {
                    if let Some(s) = sectors.last_mut().filter(|s| s.data.is_none()) {
                        let len = sector_len(s.n);
                        let end = (i + len).min(bytes.len());
                        let mut data = bytes[i..end].to_vec();
                        data.resize(len, 0);
                        i = end;
                        s.deleted = b < 0xFA;
                        s.data = Some(data);
                        s.data_crc_ok = bytes.get(i) == Some(&0xF7);
                    }
                    synced = fm;
                }
                _ => {
                    if !fm {
                        synced = false;
                    }
                }
            }
        }
        Self { sectors }
    }
}

/// Uniform sector layout of a whole disk.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Geometry {
    pub cylinders: usize,
    pub heads: usize,
    pub sectors: usize,
    /// IBM size code.
    pub size_code: u8,
    pub first_sector: u8,
}

impl Geometry {
    fn track_bytes(&self) -> usize {
        self.sectors * sector_len(self.size_code)
    }
}

/// A disk in memory. Writes change this copy only, never the source file.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(into = "StoredDisk", try_from = "StoredDisk")]
pub struct DiskImage {
    pub name: String,
    format: ImageFormat,
    heads: usize,
    cylinders: Vec<[Track; 2]>,
    /// VDK header, kept for export.
    vdk_header: Vec<u8>,
    pub write_protected: bool,
    /// Number of changes, and that number when the disk was last saved.
    changes: u64,
    saved: u64,
    /// That number when the disk was last stored in a session file.
    in_session: u64,
}

/// Session format: the exported image file.
#[derive(Serialize, Deserialize)]
struct StoredDisk {
    name: String,
    #[serde(with = "crate::peripherals::hex_bytes")]
    file: Vec<u8>,
    write_protected: bool,
    modified: bool,
}

impl From<DiskImage> for StoredDisk {
    fn from(disk: DiskImage) -> Self {
        Self {
            file: disk.export().0,
            write_protected: disk.write_protected,
            modified: disk.modified(),
            name: disk.name,
        }
    }
}

impl TryFrom<StoredDisk> for DiskImage {
    type Error = String;

    fn try_from(stored: StoredDisk) -> Result<Self, String> {
        let mut disk = DiskImage::load(stored.name, &stored.file)?;
        disk.write_protected = stored.write_protected;
        disk.changes = u64::from(stored.modified);
        Ok(disk)
    }
}

impl DiskImage {
    /// Recognise and load an image file.
    pub fn load(name: String, file: &[u8]) -> Result<Self, String> {
        if file.len() < 256 {
            return Err("The file is too small for a disk image".into());
        }
        if file.len() > MAX_FILE_BYTES {
            return Err("The file is too large for a floppy disk image".into());
        }
        if let Some(disk) = Self::load_vdk(&name, file)? {
            return Ok(disk);
        }
        if let Some(disk) = Self::load_dmk(&name, file)? {
            return Ok(disk);
        }
        Self::load_jvc(name, file)
    }

    /// Empty formatted disk (Disk BASIC: 35 tracks, one side, all bytes $FF).
    pub fn blank_formatted(name: String) -> Self {
        let geometry = Geometry {
            cylinders: 35,
            heads: 1,
            sectors: 18,
            size_code: 1,
            first_sector: 1,
        };
        Self::from_sectors(name, ImageFormat::Jvc, geometry, INTERLEAVE_RSDOS, &[])
    }

    /// Unformatted disk (to be formatted by DSKINI, DSKINIT or FORMAT).
    pub fn unformatted(name: String) -> Self {
        Self {
            name,
            format: ImageFormat::Jvc,
            heads: 1,
            cylinders: Vec::new(),
            vdk_header: Vec::new(),
            write_protected: false,
            changes: 0,
            saved: 0,
            in_session: 0,
        }
    }

    pub fn format(&self) -> ImageFormat {
        self.format
    }

    pub fn heads(&self) -> usize {
        self.heads
    }

    pub fn cylinders(&self) -> usize {
        self.cylinders.len()
    }

    /// Written to since it was loaded or last saved.
    pub fn modified(&self) -> bool {
        self.changes != self.saved
    }

    /// Modified, and the changes are in no session file either.
    pub fn unsaved(&self) -> bool {
        self.modified() && self.changes != self.in_session
    }

    /// Version of the contents, for [`DiskImage::mark_saved`].
    pub fn revision(&self) -> u64 {
        self.changes
    }

    /// The contents of `revision` are stored in a file. Later changes keep
    /// the disk marked as modified.
    pub fn mark_saved(&mut self, revision: u64) {
        self.saved = revision;
    }

    /// The disk is stored in a session file. The image file it came from is
    /// still the old one, so it stays marked as modified.
    pub fn mark_session_saved(&mut self) {
        self.in_session = self.changes;
    }

    /// Sectors on all tracks.
    pub fn sector_count(&self) -> usize {
        self.cylinders
            .iter()
            .flat_map(|c| c.iter())
            .map(|t| t.sectors.len())
            .sum()
    }

    /// `None`: the head is outside the recorded area (unformatted).
    pub fn track(&self, cylinder: usize, head: usize) -> Option<&Track> {
        self.cylinders.get(cylinder)?.get(head)
    }

    /// Store the data field of a sector (Write Sector).
    pub fn write_sector(
        &mut self,
        cylinder: usize,
        head: usize,
        index: usize,
        data: Vec<u8>,
        deleted: bool,
    ) {
        let sector = self
            .cylinders
            .get_mut(cylinder)
            .and_then(|c| c.get_mut(head))
            .and_then(|t| t.sectors.get_mut(index));
        if let Some(s) = sector {
            s.data = Some(data);
            s.deleted = deleted;
            s.data_crc_ok = true;
            self.changes += 1;
        }
    }

    /// Replace a whole track (Write Track).
    pub fn write_track(&mut self, cylinder: usize, head: usize, track: Track) {
        if cylinder >= MAX_CYLINDERS || head > 1 {
            return;
        }
        while self.cylinders.len() <= cylinder {
            self.cylinders.push(Default::default());
        }
        self.cylinders[cylinder][head] = track;
        self.heads = self.heads.max(head + 1);
        self.changes += 1;
    }

    // ---- sector images ------------------------------------------------------

    fn from_sectors(
        name: String,
        format: ImageFormat,
        g: Geometry,
        interleave: usize,
        body: &[u8],
    ) -> Self {
        let len = sector_len(g.size_code);
        let order = interleave_order(g.sectors, interleave);
        let track = |cylinder: usize, head: usize| Track {
            sectors: order
                .iter()
                .map(|&logical| {
                    let start = ((cylinder * g.heads + head) * g.sectors + logical) * len;
                    // Short images: the missing end reads as a formatted, empty disk.
                    let mut data: Vec<u8> = body
                        .get(start.min(body.len())..(start + len).min(body.len()))
                        .unwrap_or(&[])
                        .to_vec();
                    data.resize(len, 0xFF);
                    Sector::plain(
                        cylinder as u8,
                        head as u8,
                        g.first_sector.wrapping_add(logical as u8),
                        g.size_code,
                        data,
                    )
                })
                .collect(),
        };
        let cylinders = (0..g.cylinders)
            .map(|c| {
                let second = if g.heads > 1 { track(c, 1) } else { Track::default() };
                [track(c, 0), second]
            })
            .collect();
        Self {
            name,
            format,
            heads: g.heads,
            cylinders,
            vdk_header: Vec::new(),
            write_protected: false,
            changes: 0,
            saved: 0,
            in_session: 0,
        }
    }

    fn load_jvc(name: String, file: &[u8]) -> Result<Self, String> {
        let (geometry, header, interleave) = jvc_geometry(file)?;
        Ok(Self::from_sectors(
            name,
            ImageFormat::Jvc,
            geometry,
            interleave,
            &file[header..],
        ))
    }

    fn load_vdk(name: &str, file: &[u8]) -> Result<Option<Self>, String> {
        if !file.starts_with(b"dk") {
            return Ok(None);
        }
        let header = usize::from(u16::from_le_bytes([file[2], file[3]]));
        let (cylinders, heads) = (usize::from(file[8]), usize::from(file[9]));
        if !(VDK_HEADER..=file.len()).contains(&header)
            || !(1..=2).contains(&heads)
            || !(1..=MAX_CYLINDERS).contains(&cylinders)
        {
            return Err("Damaged VDK header".into());
        }
        let geometry = Geometry {
            cylinders,
            heads,
            sectors: 18,
            size_code: 1,
            first_sector: 1,
        };
        let mut disk = Self::from_sectors(
            name.to_string(),
            ImageFormat::Vdk,
            geometry,
            INTERLEAVE_RSDOS,
            &file[header..],
        );
        disk.write_protected = file[10] & 1 != 0;
        disk.vdk_header = file[..header].to_vec();
        Ok(Some(disk))
    }

    /// Layout shared by all tracks, if there is one.
    pub fn geometry(&self) -> Option<Geometry> {
        // Trailing unformatted cylinders do not count.
        let cylinders = self
            .cylinders
            .iter()
            .rposition(|c| c.iter().any(|t| !t.sectors.is_empty()))?
            + 1;
        let model = &self.cylinders[0][0].sectors;
        let first_sector = model.iter().map(|s| s.r).min()?;
        let g = Geometry {
            cylinders,
            heads: self.heads,
            sectors: model.len(),
            size_code: model[0].n,
            first_sector,
        };
        let regular = |t: &Track, cylinder: usize| {
            t.sectors.len() == g.sectors
                && (0..g.sectors).all(|i| {
                    let r = g.first_sector.wrapping_add(i as u8);
                    t.sectors.iter().any(|s| s.r == r)
                })
                && t.sectors.iter().all(|s| {
                    usize::from(s.c) == cylinder
                        && s.n == g.size_code
                        && !s.fm
                        && !s.deleted
                        && s.id_crc_ok
                        && s.data_crc_ok
                        && s.data.as_ref().is_some_and(|d| d.len() == sector_len(s.n))
                })
        };
        self.cylinders[..cylinders]
            .iter()
            .enumerate()
            .all(|(c, sides)| sides[..g.heads].iter().all(|t| regular(t, c)))
            .then_some(g)
    }

    fn sector_bytes(&self, g: &Geometry) -> Vec<u8> {
        let mut out = Vec::with_capacity(g.cylinders * g.heads * g.track_bytes());
        for sides in &self.cylinders[..g.cylinders] {
            for track in &sides[..g.heads] {
                let mut sectors: Vec<&Sector> = track.sectors.iter().collect();
                sectors.sort_by_key(|s| s.r.wrapping_sub(g.first_sector));
                for s in sectors {
                    out.extend_from_slice(s.data.as_deref().unwrap_or(&[]));
                }
            }
        }
        out
    }

    /// Image file and its format. A disk the original format cannot hold
    /// (mixed sector layouts, unformatted tracks) is exported as DMK.
    pub fn export(&self) -> (Vec<u8>, ImageFormat) {
        match (self.format, self.geometry()) {
            (ImageFormat::Jvc, Some(g)) => (self.export_jvc(&g), ImageFormat::Jvc),
            (ImageFormat::Vdk, Some(g)) if g.sectors == 18 && g.size_code == 1 => {
                (self.export_vdk(&g), ImageFormat::Vdk)
            }
            _ => (self.export_dmk(), ImageFormat::Dmk),
        }
    }

    fn export_jvc(&self, g: &Geometry) -> Vec<u8> {
        let body = self.sector_bytes(g);
        // Leave the header out when the image explains itself without one.
        if jvc_geometry(&body).is_ok_and(|(found, header, _)| header == 0 && found == *g) {
            return body;
        }
        let mut out = vec![g.sectors as u8, g.heads as u8, g.size_code, g.first_sector];
        out.extend(body);
        out
    }

    fn export_vdk(&self, g: &Geometry) -> Vec<u8> {
        let mut out = self.vdk_header.clone();
        out[8] = g.cylinders as u8;
        out[9] = g.heads as u8;
        out[10] = (out[10] & !1) | u8::from(self.write_protected);
        out.extend(self.sector_bytes(g));
        out
    }

    // ---- DMK ----------------------------------------------------------------

    fn load_dmk(name: &str, file: &[u8]) -> Result<Option<Self>, String> {
        let track_len = usize::from(u16::from_le_bytes([file[2], file[3]]));
        let cylinders = usize::from(file[1]);
        let heads = if file[4] & 0x10 != 0 { 1 } else { 2 };
        let plausible = matches!(file[0], 0x00 | 0xFF)
            && (1..=MAX_CYLINDERS + 12).contains(&cylinders)
            && (0x0A00..=0x4000).contains(&track_len)
            && file[5..DMK_HEADER].iter().all(|&b| b == 0)
            && file.len() >= DMK_HEADER + track_len
            && (file.len() - DMK_HEADER).is_multiple_of(track_len)
            && file.len() <= DMK_HEADER + cylinders * heads * track_len;
        if !plausible {
            return Ok(None);
        }
        // Flag bit 6: FM bytes are stored once instead of twice.
        let single_fm = file[4] & 0x40 != 0;
        let mut out = Vec::new();
        for c in 0..cylinders.min(MAX_CYLINDERS) {
            let side = |h: usize| {
                let start = DMK_HEADER + (c * heads + h) * track_len;
                file.get(start..start + track_len)
                    .map(|raw| dmk_track(raw, single_fm))
                    .unwrap_or_default()
            };
            out.push([side(0), if heads > 1 { side(1) } else { Track::default() }]);
        }
        Ok(Some(Self {
            name: name.to_string(),
            format: ImageFormat::Dmk,
            heads,
            cylinders: out,
            vdk_header: Vec::new(),
            write_protected: file[0] == 0xFF,
            changes: 0,
            saved: 0,
            in_session: 0,
        }))
    }

    fn export_dmk(&self) -> Vec<u8> {
        let recorded: Vec<(Vec<u8>, Vec<u8>)> = self
            .cylinders
            .iter()
            .flat_map(|sides| sides[..self.heads].iter())
            .map(|track| {
                let (cells, positions) = track.record();
                let mut table = vec![0u8; DMK_TABLE];
                for (i, (pos, s)) in positions.iter().zip(&track.sectors).enumerate() {
                    if i >= DMK_IDAMS {
                        break;
                    }
                    let density = if s.fm { 0 } else { 0x8000 };
                    let pointer = (DMK_TABLE + pos.id_mark) as u16 | density;
                    table[i * 2..i * 2 + 2].copy_from_slice(&pointer.to_le_bytes());
                }
                (table, cells)
            })
            .collect();
        let cells = recorded
            .iter()
            .map(|(_, c)| c.len())
            .max()
            .unwrap_or(CELLS_PER_TURN);
        let mut out = vec![0u8; DMK_HEADER];
        out[0] = if self.write_protected { 0xFF } else { 0x00 };
        out[1] = self.cylinders.len().max(1) as u8;
        out[2..4].copy_from_slice(&((DMK_TABLE + cells) as u16).to_le_bytes());
        out[4] = if self.heads == 1 { 0x10 } else { 0x00 };
        if recorded.is_empty() {
            // Unformatted disk: one empty track keeps the file recognisable.
            out.resize(DMK_HEADER + (DMK_TABLE + cells) * self.heads, 0);
        }
        for (table, mut track) in recorded {
            track.resize(cells, 0x4E);
            out.extend(table);
            out.extend(track);
        }
        out
    }
}

/// Logical sector at every physical position for the given distance.
fn interleave_order(sectors: usize, distance: usize) -> Vec<usize> {
    let mut order = vec![usize::MAX; sectors];
    let mut slot = 0;
    for logical in 0..sectors {
        while order[slot] != usize::MAX {
            slot = (slot + 1) % sectors;
        }
        order[slot] = logical;
        slot = (slot + distance) % sectors;
    }
    order
}

/// Geometry from the identification sector (LSN 0) of an OS-9 disk.
fn os9_geometry(body: &[u8]) -> Option<(usize, usize)> {
    let total = usize::from(body[0]) << 16 | usize::from(body[1]) << 8 | usize::from(body[2]);
    let sectors = usize::from(u16::from_be_bytes([body[0x11], body[0x12]]));
    let map_bytes = usize::from(u16::from_be_bytes([body[4], body[5]]));
    let cluster = usize::from(u16::from_be_bytes([body[6], body[7]]));
    let valid = (1..=36).contains(&sectors)
        && usize::from(body[3]) == sectors
        && total >= sectors
        && total * 256 <= body.len()
        && cluster.is_power_of_two()
        && map_bytes == total.div_ceil(cluster).div_ceil(8);
    valid.then_some((sectors, 1 + usize::from(body[0x10] & 1)))
}

/// Geometry, header length and interleave of a JVC file.
fn jvc_geometry(file: &[u8]) -> Result<(Geometry, usize, usize), String> {
    let header = file.len() % 256;
    let field = |i: usize, default: u8| if i < header { file[i] } else { default };
    let (mut sectors, mut heads) = (usize::from(field(0, 18)), usize::from(field(1, 1)));
    let size_code = field(2, 1);
    let first_sector = field(3, 1);
    if sectors == 0 || !(1..=2).contains(&heads) || size_code > 3 {
        return Err("Unknown disk image format".into());
    }
    if field(4, 0) != 0 {
        return Err("JVC images with sector attributes are not supported".into());
    }
    let body = &file[header..];
    if body.is_empty() {
        return Err("The disk image contains no sectors".into());
    }
    let mut interleave = INTERLEAVE_RSDOS;
    if let Some((os9_sectors, os9_heads)) = os9_geometry(body) {
        interleave = INTERLEAVE_OS9;
        if header == 0 {
            (sectors, heads) = (os9_sectors, os9_heads);
        }
    }
    let track_bytes = sectors * sector_len(size_code);
    let mut tracks = body.len().div_ceil(track_bytes);
    if header == 0 && tracks > MAX_CYLINDERS && heads == 1 {
        heads = 2;
    }
    tracks = tracks.div_ceil(heads);
    if tracks > MAX_CYLINDERS {
        return Err(format!(
            "The image has {tracks} tracks; a floppy disk has at most {MAX_CYLINDERS}"
        ));
    }
    let geometry = Geometry {
        cylinders: tracks,
        heads,
        sectors,
        size_code,
        first_sector,
    };
    Ok((geometry, header, interleave))
}

/// Sectors of one DMK track (`raw` starts with the ID address mark table).
fn dmk_track(raw: &[u8], single_fm: bool) -> Track {
    let mut sectors = Vec::new();
    for entry in raw[..DMK_TABLE].chunks(2) {
        let pointer = u16::from_le_bytes([entry[0], entry[1]]);
        let at = usize::from(pointer & 0x3FFF);
        if pointer == 0 {
            break;
        }
        if at < DMK_TABLE {
            continue;
        }
        let fm = pointer & 0x8000 == 0;
        let step = if fm && !single_fm { 2 } else { 1 };
        let byte = |i: usize| raw.get(at + i * step).copied();
        let Some(id) = (0..7).map(byte).collect::<Option<Vec<u8>>>() else {
            continue;
        };
        if id[0] != 0xFE {
            continue;
        }
        let crc = |bytes: &mut dyn Iterator<Item = u8>| bytes.fold(crc_start(fm), crc_byte);
        let id_crc_ok = crc(&mut id.iter().copied()) == 0;
        let mut sector = Sector {
            c: id[1],
            h: id[2],
            r: id[3],
            n: id[4],
            fm,
            deleted: false,
            id_crc_ok,
            data: None,
            data_crc_ok: true,
        };
        // The data mark must follow within 43 (MFM) or 30 (FM) bytes.
        let window = if fm { 7..7 + 30 } else { 7..7 + 43 };
        let mark_at = window.clone().find(|&i| {
            let marked = matches!(byte(i), Some(0xF8..=0xFB));
            marked && (fm || (byte(i - 1) == Some(0xA1) && byte(i - 2) == Some(0xA1)))
        });
        if let Some(mark_at) = mark_at {
            let len = sector_len(sector.n);
            let field: Option<Vec<u8>> = (mark_at..mark_at + 1 + len + 2).map(byte).collect();
            if let Some(field) = field {
                sector.deleted = field[0] < 0xFA;
                sector.data_crc_ok = crc(&mut field.iter().copied()) == 0;
                sector.data = Some(field[1..=len].to_vec());
            }
        }
        sectors.push(sector);
    }
    Track { sectors }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn numbered(sectors: usize) -> Vec<u8> {
        (0..sectors)
            .flat_map(|i| std::iter::repeat_n((i % 251) as u8, 256))
            .collect()
    }

    fn sector(disk: &DiskImage, c: usize, h: usize, r: u8) -> &Sector {
        let track = disk.track(c, h).expect("track");
        track.sectors.iter().find(|s| s.r == r).expect("sector")
    }

    #[test]
    fn headerless_image_is_single_sided_with_18_sectors() {
        let file = numbered(35 * 18);
        let disk = DiskImage::load("a.dsk".into(), &file).unwrap();
        assert_eq!((disk.cylinders(), disk.heads()), (35, 1));
        assert_eq!(disk.format(), ImageFormat::Jvc);
        let s = sector(&disk, 17, 0, 3);
        assert_eq!(s.data.as_ref().unwrap()[0], ((17 * 18 + 2) % 251) as u8);
        assert_eq!(disk.export(), (file, ImageFormat::Jvc));
    }

    #[test]
    fn jvc_header_gives_the_geometry_and_survives_export() {
        let mut file = vec![10, 2, 2, 0];
        file.extend((0..40 * 2 * 10).flat_map(|i| std::iter::repeat_n((i % 249) as u8, 512)));
        let disk = DiskImage::load("b.dsk".into(), &file).unwrap();
        let g = disk.geometry().unwrap();
        assert_eq!((g.cylinders, g.heads, g.sectors, g.first_sector), (40, 2, 10, 0));
        let s = sector(&disk, 3, 1, 9);
        assert_eq!(s.data.as_ref().unwrap()[511], 3 * 20 + 19);
        assert_eq!(disk.export().0, file);
    }

    #[test]
    fn short_images_are_padded_and_hard_disks_are_refused() {
        let disk = DiskImage::load("c.dsk".into(), &numbered(20)).unwrap();
        assert_eq!(disk.cylinders(), 2);
        assert_eq!(sector(&disk, 1, 0, 3).data.as_ref().unwrap()[0], 0xFF);
        assert!(DiskImage::load("hd".into(), &numbered(16_000)).is_err());
        assert!(DiskImage::load("tiny".into(), &[0; 100]).is_err());
    }

    #[test]
    fn os9_identification_sector_gives_the_sides() {
        let mut file = numbered(1440);
        file[..256].fill(0);
        file[..8].copy_from_slice(&[0, 0x05, 0xA0, 18, 0, 180, 0, 1]);
        file[0x10..0x13].copy_from_slice(&[3, 0, 18]);
        let disk = DiskImage::load("os9.dsk".into(), &file).unwrap();
        assert_eq!((disk.cylinders(), disk.heads()), (40, 2));
        assert_eq!(disk.export().0, file, "no header is added");
    }

    #[test]
    fn vdk_round_trip() {
        let mut file = b"dk\x0c\x00\x10\x10X\x00\x28\x02\x01\x00".to_vec();
        file.extend(numbered(1440));
        let disk = DiskImage::load("d.vdk".into(), &file).unwrap();
        assert_eq!((disk.cylinders(), disk.heads()), (40, 2));
        assert!(disk.write_protected);
        assert_eq!(disk.export(), (file, ImageFormat::Vdk));
        let mut bad = b"dk\x0c\x00\x10\x10X\x00\x00\x02\x01\x00".to_vec();
        bad.extend(numbered(18));
        assert!(DiskImage::load("bad.vdk".into(), &bad).is_err());
    }

    #[test]
    fn dmk_round_trip_keeps_density_marks_and_errors() {
        let mut disk = DiskImage::load("e.dsk".into(), &numbered(36)).unwrap();
        let mut track = disk.track(1, 0).unwrap().clone();
        track.sectors[2].deleted = true;
        track.sectors[3].data_crc_ok = false;
        track.sectors[4].id_crc_ok = false;
        disk.write_track(1, 0, track);
        let fm = Track {
            sectors: (0..10)
                .map(|i| Sector {
                    fm: true,
                    ..Sector::plain(2, 1, i, 1, vec![i; 256])
                })
                .collect(),
        };
        disk.write_track(2, 1, fm);
        let (file, format) = disk.export();
        assert_eq!(format, ImageFormat::Dmk, "irregular disks need DMK");
        let back = DiskImage::load("e.dmk".into(), &file).unwrap();
        assert_eq!(back.format(), ImageFormat::Dmk);
        for c in 0..3 {
            for h in 0..2 {
                assert_eq!(back.track(c, h), disk.track(c, h), "track {c}/{h}");
            }
        }
        assert_eq!(back.export().0, file);
    }

    #[test]
    fn a_track_fits_into_one_turn() {
        let disk = DiskImage::blank_formatted("n".into());
        let (cells, positions) = disk.track(0, 0).unwrap().record();
        assert_eq!(cells.len(), CELLS_PER_TURN);
        assert_eq!(cells[positions[0].id_mark], 0xFE);
        assert_eq!(positions[0].data - positions[0].id_end, 22 + 12 + 4);
    }

    #[test]
    fn format_stream_becomes_sectors() {
        let mut bytes = vec![0x4E; 32];
        for r in 1..=18u8 {
            bytes.extend([0x00; 8]);
            bytes.extend([0xF5, 0xF5, 0xF5, 0xFE, 7, 0, r, 1, 0xF7]);
            bytes.extend([0x4E; 22]);
            bytes.extend([0x00; 12]);
            bytes.extend([0xF5, 0xF5, 0xF5, 0xFB]);
            bytes.extend([0xFF; 256]);
            bytes.push(0xF7);
            bytes.extend([0x4E; 24]);
        }
        let track = Track::from_format_stream(&bytes, false);
        assert_eq!(track.sectors.len(), 18);
        assert!(track.sectors.iter().all(|s| s.id_crc_ok
            && s.data_crc_ok
            && s.c == 7
            && s.data.as_deref() == Some(&[0xFF; 256][..])));
    }

    #[test]
    fn changes_during_a_save_stay_unsaved() {
        let mut disk = DiskImage::blank_formatted("m".into());
        assert!(!disk.modified());
        disk.write_sector(0, 0, 0, vec![1; 256], false);
        let revision = disk.revision();
        disk.write_sector(0, 0, 1, vec![2; 256], false);
        disk.mark_saved(revision);
        assert!(disk.modified());
        disk.mark_saved(disk.revision());
        assert!(!disk.modified());
    }

    #[test]
    fn a_disk_in_a_session_file_is_modified_but_not_unsaved() {
        let mut disk = DiskImage::blank_formatted("m".into());
        disk.write_sector(0, 0, 0, vec![1; 256], false);
        assert!(disk.modified() && disk.unsaved());
        disk.mark_session_saved();
        assert!(disk.modified() && !disk.unsaved());
        disk.write_sector(0, 0, 1, vec![2; 256], false);
        assert!(disk.unsaved());
        disk.mark_saved(disk.revision());
        assert!(!disk.unsaved());
    }

    #[test]
    fn session_state_round_trip() {
        let mut disk = DiskImage::load("s.dsk".into(), &numbered(630)).unwrap();
        disk.write_sector(5, 0, 1, vec![0xAB; 256], false);
        disk.write_protected = true;
        let json = serde_json::to_value(&disk).unwrap();
        let back: DiskImage = serde_json::from_value(json).unwrap();
        assert_eq!(back, disk);
        let empty = DiskImage::unformatted("u".into());
        let json = serde_json::to_value(&empty).unwrap();
        let back: DiskImage = serde_json::from_value(json).unwrap();
        assert_eq!(back.sector_count(), 0);
    }
}
