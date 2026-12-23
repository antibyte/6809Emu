//! TaskDOS: a small multitasking DOS for the CoCo 2 that comes with the emulator.
//!
//! Its 6809 sources lie in `taskdos/`. The system disk is assembled from them on
//! first use, so there is no binary that could differ from the sources. It has
//! the file system of Disk BASIC (35 tracks, directory on track 17); the kernel
//! fills tracks 34 and 33, where the DOS command of Disk BASIC finds it.
//!
//! Two more disks hold the sources of the programs and of the games. They also
//! assemble with the assembler of TaskDOS itself, to the same bytes. The fourth
//! disk has example programs for the BASIC interpreter, and its manual.

use std::sync::OnceLock;

use m6809_asm::assemble;

const TRACKS: usize = 35;
const SECTORS: usize = 18;
const SECTOR: usize = 256;
const TRACK: usize = SECTORS * SECTOR;
const GRANULE: usize = 9 * SECTOR;
const GRANULES: usize = 68;
const DIRECTORY_TRACK: usize = 17;
/// Granules of the system tracks 33 and 34.
const SYSTEM_GRANULES: std::ops::Range<usize> = 64..68;

const KERNEL: [&str; 4] = [
    include_str!("../taskdos/kernel.asm"),
    include_str!("../taskdos/files.asm"),
    include_str!("../taskdos/shell.asm"),
    include_str!("../taskdos/video.asm"),
];

/// Files on the source disk: name (type ASM) and text.
const SOURCES: [(&str, &str); 13] = [
    ("HELLO", include_str!("../taskdos/hello.asm")),
    ("PRIMES", include_str!("../taskdos/primes.asm")),
    ("CLOCK", include_str!("../taskdos/clock.asm")),
    ("DUMP", include_str!("../taskdos/dump.asm")),
    ("FIND", include_str!("../taskdos/find.asm")),
    ("FORMAT", include_str!("../taskdos/format.asm")),
    ("BACKUP", include_str!("../taskdos/backup.asm")),
    ("CHECK", include_str!("../taskdos/check.asm")),
    ("MC", include_str!("../taskdos/mc.asm")),
    ("EDIT", include_str!("../taskdos/edit.asm")),
    ("ASM", include_str!("../taskdos/asm.asm")),
    ("DASM", include_str!("../taskdos/dasm.asm")),
    ("OPTAB", include_str!("../taskdos/optab.asm")),
];

/// Files on the disk with the games.
const GAMES: [(&str, &str); 4] = [
    ("MUNCH", include_str!("../taskdos/munch.asm")),
    ("BLOCKS", include_str!("../taskdos/blocks.asm")),
    ("VDP", include_str!("../taskdos/vdp.asm")),
    ("AY", include_str!("../taskdos/ay.asm")),
];

/// The BASIC interpreter. Its text is longer than a disk, so it is not on any.
const BASIC: [(&str, &str); 5] = [
    ("BASIC", include_str!("../taskdos/basic.asm")),
    ("BMATH", include_str!("../taskdos/bmath.asm")),
    ("BTEXT", include_str!("../taskdos/btext.asm")),
    ("BGRAPH", include_str!("../taskdos/bgraph.asm")),
    ("BSOUND", include_str!("../taskdos/bsound.asm")),
];

const BASIC_MANUAL: &str = include_str!("../taskdos/basic.txt");

/// Programs in BASIC (type BAS), on the disk with its manual.
const BASIC_PROGRAMS: [(&str, &str); 14] = [
    ("HELLO", include_str!("../taskdos/basic/hello.bas")),
    ("GUESS", include_str!("../taskdos/basic/guess.bas")),
    ("TALK", include_str!("../taskdos/basic/talk.bas")),
    ("MUSIC", include_str!("../taskdos/basic/music.bas")),
    ("SOUNDS", include_str!("../taskdos/basic/sounds.bas")),
    ("PIANO", include_str!("../taskdos/basic/piano.bas")),
    ("CURVES", include_str!("../taskdos/basic/curves.bas")),
    ("HAT", include_str!("../taskdos/basic/hat.bas")),
    ("MAZE", include_str!("../taskdos/basic/maze.bas")),
    ("CLOCK", include_str!("../taskdos/basic/clock.bas")),
    ("DEMO", include_str!("../taskdos/basic/demo.bas")),
    ("CATCH", include_str!("../taskdos/basic/catch.bas")),
    ("PHONE", include_str!("../taskdos/basic/phone.bas")),
    ("SIEVE", include_str!("../taskdos/basic/sieve.bas")),
];

/// Where TaskDOS looks for the AY-3-8910. Its usual place, $FF40, belongs to the
/// disk controller on the CoCo.
pub const AY_BASE: u16 = 0xFF60;
/// And for the speech synthesizer.
pub const SPEECH_BASE: u16 = 0xFF50;

const README: &str = include_str!("../taskdos/readme.txt");

/// Programs on the disk, assembled from the source of the same name.
const PROGRAMS: [&str; 15] = [
    "MC", "EDIT", "ASM", "DASM", "DUMP", "FIND", "FORMAT", "BACKUP", "CHECK", "CLOCK", "HELLO",
    "PRIMES", "MUNCH", "BLOCKS", "BASIC",
];

/// Short sources to try things out, on the system disk as well.
const EXAMPLES: [&str; 3] = ["HELLO", "PRIMES", "CLOCK"];

/// Contents of the system disk as a `.dsk` image.
pub fn system_disk() -> Result<Vec<u8>, String> {
    static DISK: OnceLock<Result<Vec<u8>, String>> = OnceLock::new();
    DISK.get_or_init(build_system_disk).clone()
}

/// The disk with the sources of the programs.
pub fn source_disk() -> Result<Vec<u8>, String> {
    disk_of_texts(&SOURCES)
}

/// The disk with the sources of the games.
pub fn games_disk() -> Result<Vec<u8>, String> {
    disk_of_texts(&GAMES)
}

/// The disk with the manual of BASIC and the example programs.
pub fn basic_disk() -> Result<Vec<u8>, String> {
    let mut disk = Disk::new();
    disk.add("BASIC", "TXT", &text_file(BASIC_MANUAL))?;
    for (name, text) in BASIC_PROGRAMS {
        disk.add(name, "BAS", &text_file(text))?;
    }
    Ok(disk.finish())
}

fn disk_of_texts(files: &[(&str, &str)]) -> Result<Vec<u8>, String> {
    let mut disk = Disk::new();
    for (name, text) in files {
        disk.add(name, "ASM", &text_file(text))?;
    }
    Ok(disk.finish())
}

fn build_system_disk() -> Result<Vec<u8>, String> {
    let mut disk = Disk::new();
    disk.write_system(&kernel()?);
    disk.add("README", "TXT", &text_file(README))?;
    for name in PROGRAMS {
        disk.add(name, "CMD", &program(name)?)?;
    }
    for name in EXAMPLES {
        let text = source(name).ok_or_else(|| format!("{name}: no source"))?;
        disk.add(name, "ASM", &text_file(text))?;
    }
    Ok(disk.finish())
}

fn assemble_as(name: &str, source: &str) -> Result<Vec<u8>, String> {
    let program = assemble(source).map_err(|e| {
        let line = source.lines().nth(e.line.saturating_sub(1)).unwrap_or("");
        format!("{name}: {e} ({})", line.trim())
    })?;
    Ok(program.bytes)
}

fn kernel() -> Result<Vec<u8>, String> {
    let image = assemble_as("kernel", &KERNEL.concat())?;
    if image.len() > 2 * TRACK {
        return Err(format!("the kernel is {} bytes too long", image.len() - 2 * TRACK));
    }
    Ok(image)
}

/// System calls: name and address, from the jump table of the kernel. The
/// assembler on the disk knows these names, too.
fn system_calls() -> Vec<(&'static str, u16)> {
    const TABLE: u16 = 0xDB10;
    KERNEL[0]
        .lines()
        .skip_while(|l| !l.starts_with("JTAB"))
        .take_while(|l| !l.starts_with("JTEND"))
        .filter_map(|l| l.split_once("JMP ")?.1.split_whitespace().next())
        .zip((TABLE..).step_by(3))
        .collect()
}

fn source(name: &str) -> Option<&'static str> {
    let mut files = SOURCES.iter().chain(&GAMES).chain(&BASIC);
    files.find(|(n, _)| *n == name).map(|(_, text)| *text)
}

/// Source text of a program with its libraries.
fn full_source(name: &str) -> Result<Vec<&'static str>, String> {
    let text = source(name).ok_or_else(|| format!("{name}: no source"))?;
    let mut lines = Vec::new();
    for line in text.lines() {
        match line.trim().strip_prefix("INCLUDE ") {
            Some(file) => {
                let file = file.trim();
                let text = source(file).ok_or_else(|| format!("{name}: {file} is missing"))?;
                lines.extend(text.lines());
            }
            None => lines.push(line),
        }
    }
    Ok(lines)
}

fn program(name: &str) -> Result<Vec<u8>, String> {
    let mut text = full_source(name)?.join("\n");
    for (call, at) in system_calls() {
        text += &format!("\n{call} EQU ${at:04X}");
    }
    assemble_as(name, &text)
}

/// Text as Disk BASIC and TaskDOS store it: lines end with a carriage return.
fn text_file(text: &str) -> Vec<u8> {
    text.lines().flat_map(|l| l.trim_end().bytes().chain(*b"\r")).collect()
}

/// A disk with the file system of Disk BASIC.
struct Disk {
    image: Vec<u8>,
    granules: [u8; GRANULES],
    files: usize,
}

impl Disk {
    fn new() -> Self {
        Self {
            image: vec![0xFF; TRACKS * TRACK],
            granules: [0xFF; GRANULES],
            files: 0,
        }
    }

    fn write_system(&mut self, kernel: &[u8]) {
        let mut image = kernel.to_vec();
        image.resize(2 * TRACK, 0);
        self.image[34 * TRACK..].copy_from_slice(&image[..TRACK]);
        self.image[33 * TRACK..34 * TRACK].copy_from_slice(&image[TRACK..]);
        self.granules[SYSTEM_GRANULES].fill(0xC9);
    }

    fn add(&mut self, name: &str, kind: &str, data: &[u8]) -> Result<(), String> {
        let sectors = data.len().div_ceil(SECTOR).max(1);
        // From the directory outwards, so that the head moves little.
        let free: Vec<usize> = (34..GRANULES)
            .chain((0..34).rev())
            .filter(|&g| self.granules[g] == 0xFF)
            .take(sectors.div_ceil(9))
            .collect();
        if free.len() < sectors.div_ceil(9) || self.files >= 72 {
            return Err(format!("the disk is full: {name}"));
        }
        for (i, (&granule, part)) in free.iter().zip(data.chunks(GRANULE)).enumerate() {
            let track = granule / 2 + usize::from(granule / 2 >= DIRECTORY_TRACK);
            let at = track * TRACK + granule % 2 * GRANULE;
            self.image[at..at + part.len()].copy_from_slice(part);
            self.granules[granule] = match free.get(i + 1) {
                Some(&next) => next as u8,
                None => 0xC0 | (sectors - i * 9) as u8,
            };
        }
        let mut entry = [0u8; 32];
        entry[..11].copy_from_slice(format!("{name:<8}{kind:<3}").as_bytes());
        entry[11..13].copy_from_slice(if kind == "CMD" { &[2, 0] } else { &[3, 0xFF] });
        entry[13] = free[0] as u8;
        let last = data.len() - (sectors - 1) * SECTOR;
        entry[14..16].copy_from_slice(&(last as u16).to_be_bytes());
        let at = DIRECTORY_TRACK * TRACK + 2 * SECTOR + self.files * 32;
        self.image[at..at + 32].copy_from_slice(&entry);
        self.files += 1;
        Ok(())
    }

    fn finish(mut self) -> Vec<u8> {
        let table = DIRECTORY_TRACK * TRACK + SECTOR;
        self.image[table..table + SECTOR].fill(0);
        self.image[table..table + GRANULES].copy_from_slice(&self.granules);
        self.image
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::collections::HashSet;

    #[test]
    fn all_disks_can_be_built() {
        for disk in [system_disk(), source_disk(), games_disk(), basic_disk()] {
            assert_eq!(disk.unwrap().len(), 161_280);
        }
    }

    /// The assembler takes the last definition of a label without a word.
    #[test]
    fn labels_are_defined_once() {
        let calls: HashSet<String> = system_calls().iter().map(|c| c.0.to_string()).collect();
        let mut sources = vec![("kernel", KERNEL.concat(), HashSet::new())];
        for name in PROGRAMS {
            sources.push((name, full_source(name).unwrap().join("\n"), calls.clone()));
        }
        for (name, text, mut seen) in sources {
            for line in text.lines().filter(|l| !l.starts_with([' ', ';'])) {
                if let Some(label) = line.split_whitespace().next() {
                    assert!(seen.insert(label.to_string()), "{name}: {label} twice");
                    assert!(label.len() <= 8, "{name}: {label} is too long");
                }
            }
        }
    }

    /// The keywords of BASIC as its table has them, and the manual.
    #[test]
    fn the_manual_of_basic_has_every_keyword() {
        assert!(BASIC_MANUAL.lines().all(|l| l.len() <= 32));
        let table = source("BASIC").unwrap().split("\nKT_A").nth(1).unwrap();
        let keywords: Vec<&str> = table
            .lines()
            .take_while(|l| !l.starts_with("KT_END"))
            .filter_map(|l| l.split('"').nth(1))
            .collect();
        assert!(keywords.len() > 110);
        let words: HashSet<&str> = BASIC_MANUAL
            .split(|c: char| !c.is_ascii_uppercase() && c != '$')
            .collect();
        for keyword in keywords {
            assert!(words.contains(keyword), "{keyword}");
        }
    }

    /// The screen has 32 columns.
    #[test]
    fn the_manual_fits_the_screen_and_lists_all_system_calls() {
        assert!(README.lines().all(|l| l.len() <= 32));
        for (call, _) in system_calls() {
            assert!(README.split_whitespace().any(|w| w == call), "{call}");
        }
    }

    #[test]
    fn names_of_the_system_calls_match_the_jump_table() {
        let image = kernel().unwrap();
        let calls = system_calls();
        let names: String = calls.iter().map(|(name, _)| format!("{name:<6}")).collect();
        assert!(calls.len() > 30);
        let at = image.windows(names.len()).position(|w| w == names.as_bytes());
        assert!(at.is_some_and(|at| image[at + names.len()] == 0), "SYSNAM differs from JTAB");
        assert!(image[0x10..0x10 + 3 * calls.len()].chunks(3).all(|c| c[0] == 0x7E));
    }
}
