//! What the end-to-end tests of TaskDOS have in common.
#![allow(dead_code)]

use m6809_core::Emulator;
use m6809_machine::*;

pub const SECOND: u64 = 894_886;
pub const TRACK: usize = 18 * 256;

pub fn run_cycles(emu: &mut Emulator, n: u64) {
    let start = emu.cpu.total_cycles;
    while emu.cpu.total_cycles - start < n {
        emu.step();
    }
}

pub fn screen(emu: &Emulator) -> String {
    machine_video_frame(emu).expect("frame").rows_text.join("\n")
}

/// Text lines without the cursor and empty lines.
pub fn lines(emu: &Emulator) -> Vec<String> {
    screen(emu)
        .lines()
        .map(|l| l.trim_end_matches(|c: char| c == ' ' || !c.is_ascii()).to_string())
        .filter(|l| !l.is_empty())
        .collect()
}

pub fn wait_until(emu: &mut Emulator, seconds: u64, what: &str, done: impl Fn(&Emulator) -> bool) {
    for _ in 0..seconds * 20 {
        if done(emu) {
            return;
        }
        run_cycles(emu, SECOND / 20);
    }
    panic!("{what} not reached within {seconds} s:\n{}", screen(emu));
}

pub fn wait_for(emu: &mut Emulator, needle: &str, seconds: u64) {
    wait_until(emu, seconds, needle, |emu| screen(emu).contains(needle));
}

/// The last line is an empty command line: screen number, drive and `:>`.
pub fn at_prompt(emu: &Emulator) -> bool {
    lines(emu).last().is_some_and(|l| l.len() == 5 && l.ends_with(":>"))
}

pub fn press(emu: &mut Emulator, code: &str, key: &str) {
    for down in [true, false] {
        machine_host_key_event(emu, code, Some(key), down);
        run_cycles(emu, 40_000);
    }
}

pub fn type_text(emu: &mut Emulator, text: &str) {
    for key in text.chars() {
        press(emu, "Typed", &key.to_string());
    }
}

pub fn type_line(emu: &mut Emulator, text: &str) {
    type_text(emu, text);
    press(emu, "Enter", "Enter");
}

/// CLEAR together with another key.
pub fn clear_with(emu: &mut Emulator, key: &str) {
    machine_host_key_event(emu, "Home", Some("Home"), true);
    run_cycles(emu, 40_000);
    press(emu, "Typed", key);
    machine_host_key_event(emu, "Home", Some("Home"), false);
    run_cycles(emu, 40_000);
}

/// Run a command to its end and return what it printed.
pub fn command(emu: &mut Emulator, text: &str, seconds: u64) -> Vec<String> {
    type_line(emu, "CLS");
    wait_until(emu, 5, "CLS", |emu| {
        // CLOCK may be at work in the upper right corner.
        let lines = lines(emu);
        lines.len() == 1 && lines[0][..lines[0].len().min(24)].trim_end().len() == 5
    });
    type_line(emu, text);
    wait_until(emu, seconds, text, at_prompt);
    let all = lines(emu);
    all[1..all.len() - 1].to_vec()
}

pub fn boot() -> Emulator {
    let mut emu = Emulator::new();
    apply_machine(&mut emu, MachineKind::Coco2);
    disk_start_taskdos(&mut emu).unwrap();
    wait_until(&mut emu, 20, "TaskDOS", at_prompt);
    assert_eq!(lines(&emu), ["TASKDOS 1.4 - TRY HELP OR MC", "1 0:>"]);
    emu
}

/// A file of the disk in `drive`, read by the rules of Disk BASIC.
pub fn file(emu: &Emulator, drive: usize, name: &str) -> Option<Vec<u8>> {
    let disk = disk_export(emu, drive).unwrap().file;
    let table = &disk[17 * TRACK + 256..];
    let (stem, kind) = name.split_once('.').unwrap();
    let entry = disk[17 * TRACK + 512..18 * TRACK]
        .chunks(32)
        .find(|e| e[..11] == *format!("{stem:<8}{kind:<3}").as_bytes())?;
    let mut data = Vec::new();
    let mut granule = usize::from(entry[13]);
    loop {
        let track = granule / 2 + usize::from(granule >= 34);
        let part = &disk[track * TRACK + granule % 2 * 2304..];
        let next = usize::from(table[granule]);
        if next >= 0xC0 {
            data.extend(&part[..(next - 0xC0) * 256]);
            break;
        }
        data.extend(&part[..2304]);
        granule = next;
        assert!(data.len() < 200_000, "loop in the granule table");
    }
    data.truncate(data.len() - 256 + usize::from(entry[14]) * 256 + usize::from(entry[15]));
    Some(data)
}

pub fn text(emu: &Emulator, drive: usize, name: &str) -> String {
    let data = file(emu, drive, name).unwrap_or_else(|| panic!("{name} is missing"));
    String::from_utf8(data).unwrap().replace('\r', "\n")
}

pub fn vdp(emu: &Emulator) -> &Vdp {
    machine_container(emu).unwrap().vdp()
}
