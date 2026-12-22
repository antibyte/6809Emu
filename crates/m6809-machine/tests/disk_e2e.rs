//! End-to-end tests of the floppy disk controllers running the real firmware:
//! Disk Extended Color BASIC 1.1, DragonDOS 1.0 and NitrOS-9 Level 1.

use m6809_core::{Emulator, EmulatorSnapshot};
use m6809_machine::*;

const SECOND: u64 = 894_886;

fn run_cycles(emu: &mut Emulator, n: u64) {
    let start = emu.cpu.total_cycles;
    while emu.cpu.total_cycles - start < n {
        emu.step();
    }
}

fn screen(emu: &Emulator) -> String {
    machine_video_frame(emu).expect("frame").rows_text.join("\n")
}

/// Text lines without the cursor and empty lines.
fn lines(emu: &Emulator) -> Vec<String> {
    screen(emu)
        .lines()
        .map(|l| l.trim_matches(|c: char| c == ' ' || !c.is_ascii()).to_string())
        .filter(|l| !l.is_empty())
        .collect()
}

fn wait_until(emu: &mut Emulator, seconds: u64, what: &str, done: impl Fn(&Emulator) -> bool) {
    for _ in 0..seconds * 20 {
        if done(emu) {
            return;
        }
        run_cycles(emu, SECOND / 20);
    }
    panic!("{what} not reached within {seconds} s:\n{}", screen(emu));
}

fn wait_for(emu: &mut Emulator, needle: &str, seconds: u64) {
    wait_until(emu, seconds, needle, |emu| screen(emu).contains(needle));
}

/// The last line on the screen is `line` (BASIC or OS-9 prompt).
fn at_prompt(emu: &Emulator, line: &str) -> bool {
    lines(emu).last().is_some_and(|l| l == line)
}

fn type_line(emu: &mut Emulator, text: &str) {
    for key in text.chars().map(Some).chain([None]) {
        let key = key.map(String::from);
        let code = if key.is_some() { "Typed" } else { "Enter" };
        for down in [true, false] {
            machine_host_key_event(emu, code, key.as_deref(), down);
            run_cycles(emu, 45_000);
        }
    }
}

/// Type a program line (BASIC answers nothing).
fn program_line(emu: &mut Emulator, line: &str) {
    type_line(emu, line);
    run_cycles(emu, SECOND / 5);
}

/// Type a BASIC command and wait until BASIC is ready again.
fn basic(emu: &mut Emulator, command: &str, seconds: u64) {
    type_line(emu, command);
    wait_until(emu, seconds, command, |emu| at_prompt(emu, "OK"));
}

/// Machine with a disk in drive 0, waiting at the BASIC prompt.
fn boot(kind: MachineKind, insert: impl FnOnce(&mut Emulator)) -> Emulator {
    let mut emu = Emulator::new();
    apply_machine(&mut emu, kind);
    insert(&mut emu);
    wait_until(&mut emu, 5, "BASIC", |emu| at_prompt(emu, "OK"));
    run_cycles(&mut emu, SECOND / 2);
    emu
}

fn drive0(emu: &Emulator) -> DriveStateDto {
    disk_state(emu).expect("disk state").drives[0].clone()
}

#[test]
fn coco_disk_basic_saves_and_loads_a_program() {
    let mut emu = boot(MachineKind::Coco2, |emu| {
        let state = disk_insert_blank(emu, 0, "new.dsk".into(), true).unwrap();
        assert!(state.controller, "inserting a disk plugs the controller in");
    });
    assert_eq!(lines(&emu)[0], "DISK EXTENDED COLOR BASIC 1.1");
    program_line(&mut emu, "10 PRINT\"HALLO\"");
    basic(&mut emu, "SAVE\"TEST\"", 20);
    assert!(drive0(&emu).modified && drive0(&emu).unsaved);
    // In a session file the changes are safe; the image file is still old.
    mark_session_saved(&emu);
    assert!(drive0(&emu).modified && !drive0(&emu).unsaved);
    basic(&mut emu, "DIR", 10);
    assert!(screen(&emu).contains("TEST     BAS  0 B 1"), "{}", screen(&emu));

    // The exported file works in another machine.
    let export = disk_export(&emu, 0).unwrap();
    assert_eq!((export.format.as_str(), export.file.len()), ("dsk", 35 * 18 * 256));
    assert!(!disk_mark_saved(&emu, 0, export.revision).unwrap().drives[0].modified);
    let mut other = boot(MachineKind::Coco2, |emu| {
        disk_insert(emu, 0, "copy.dsk".into(), &export.file).unwrap();
    });
    basic(&mut other, "RUN\"TEST\"", 20);
    assert!(lines(&other).contains(&"HALLO".to_string()), "{}", screen(&other));
}

/// Call the sector routine of Disk BASIC (DSKCON) and return its status byte.
fn dskcon(emu: &mut Emulator, op: u8, track: u8, sector: u8, buffer: u16) -> u8 {
    let ram = &mut emu.memory.ram;
    ram[0xEA..0xEE].copy_from_slice(&[op, 0, track, sector]);
    ram[0xEE..0xF0].copy_from_slice(&buffer.to_be_bytes());
    // JSR [$C004]; BRA *
    ram[0x3F00..0x3F06].copy_from_slice(&[0xAD, 0x9F, 0xC0, 0x04, 0x20, 0xFE]);
    emu.cpu.pc = 0x3F00;
    wait_until(emu, 20, "DSKCON", |emu| emu.cpu.pc == 0x3F04);
    emu.memory.ram[0xF0]
}

#[test]
fn coco_transfers_every_byte_of_a_sector() {
    let file: Vec<u8> = (0..35 * 18 * 256usize).map(|i| (i ^ (i >> 8)) as u8).collect();
    let mut emu = boot(MachineKind::Coco2, |emu| {
        disk_insert(emu, 0, "pattern.dsk".into(), &file).unwrap();
    });
    for (track, sector) in [(0u8, 1u8), (17, 9), (34, 18)] {
        assert_eq!(dskcon(&mut emu, 2, track, sector, 0x3000), 0);
        let start = (usize::from(track) * 18 + usize::from(sector) - 1) * 256;
        assert_eq!(emu.memory.ram[0x3000..0x3100], file[start..start + 256]);
    }
    let data: Vec<u8> = (0..=255u8).map(|i| i.wrapping_mul(7) ^ 0x5A).collect();
    emu.memory.ram[0x3100..0x3200].copy_from_slice(&data);
    assert_eq!(dskcon(&mut emu, 3, 20, 4, 0x3100), 0);
    let start = (20 * 18 + 3) * 256;
    let export = disk_export(&emu, 0).unwrap().file;
    assert_eq!(export[start..start + 256], data);
    assert_eq!(export[..start], file[..start], "nothing else changed");
    assert_eq!(export[start + 256..], file[start + 256..]);
}

#[test]
fn coco_dskini_formats_an_unformatted_disk() {
    let mut emu = boot(MachineKind::Coco2, |emu| {
        disk_insert_blank(emu, 0, "raw.dsk".into(), false).unwrap();
    });
    basic(&mut emu, "DSKINI0", 90);
    let drive = drive0(&emu);
    assert_eq!((drive.cylinders, drive.heads, drive.sectors), (35, 1, 35 * 18));
    let export = disk_export(&emu, 0).unwrap();
    assert_eq!((export.format.as_str(), export.file.len()), ("dsk", 35 * 18 * 256));
    assert!(export.file.iter().all(|&b| b == 0xFF));
    basic(&mut emu, "PRINT FREE(0)", 10);
    assert!(lines(&emu).contains(&"68".to_string()), "{}", screen(&emu));
}

#[test]
fn coco_reports_write_protect_and_missing_disks() {
    let mut emu = boot(MachineKind::Coco2, |emu| {
        disk_insert_blank(emu, 0, "wp.dsk".into(), true).unwrap();
        disk_write_protect(emu, 0, true).unwrap();
    });
    program_line(&mut emu, "10 REM");
    basic(&mut emu, "SAVE\"A\"", 20);
    assert!(screen(&emu).contains("?WP ERROR"), "{}", screen(&emu));
    assert!(!drive0(&emu).modified);
    basic(&mut emu, "DIR1", 40);
    assert!(screen(&emu).contains("?IO ERROR"), "{}", screen(&emu));
}

#[test]
fn dragondos_formats_saves_and_loads() {
    let mut emu = boot(MachineKind::Dragon32, |emu| {
        disk_insert_blank(emu, 0, "dragon.vdk".into(), false).unwrap();
    });
    assert_eq!(lines(&emu)[0], "DRAGONDOS 1.0");
    basic(&mut emu, "DSKINIT", 80);
    let drive = drive0(&emu);
    assert_eq!((drive.cylinders, drive.heads, drive.sectors), (40, 1, 720));
    program_line(&mut emu, "10 PRINT\"HALLO\"");
    basic(&mut emu, "SAVE\"TEST\"", 20);
    // DragonDOS writes the directory and its copy after the prompt appears.
    wait_until(&mut emu, 10, "motor off", |emu| !disk_state(emu).unwrap().motor);
    basic(&mut emu, "NEW", 5);
    basic(&mut emu, "DIR", 20);
    assert!(screen(&emu).contains("TEST"), "{}", screen(&emu));
    basic(&mut emu, "RUN\"TEST\"", 20);
    assert!(lines(&emu).contains(&"HALLO".to_string()), "{}", screen(&emu));
}

#[test]
fn nitros9_boots_and_runs_commands_from_both_disks() {
    let mut emu = Emulator::new();
    apply_machine(&mut emu, MachineKind::Coco2);
    let state = disk_start_os9(&mut emu).unwrap();
    assert!(state.controller && state.drives[0].loaded && state.drives[1].loaded);
    // Losing the window focus releases all keys but must not stop the start.
    run_cycles(&mut emu, SECOND);
    machine_clear_keys(&mut emu);

    // A session saved while the system is loading continues.
    wait_for(&mut emu, "NITROS9 BOOT", 10);
    run_cycles(&mut emu, SECOND);
    let json = serde_json::to_string(&emu.snapshot()).unwrap();
    let snapshot: EmulatorSnapshot = serde_json::from_str(&json).unwrap();
    let mut emu = Emulator::new();
    emu.restore(&snapshot).unwrap();
    restore_machine_io(&mut emu, &snapshot.machine_kind, &snapshot.machine_state);

    wait_for(&mut emu, "TIME ?", 40);
    run_cycles(&mut emu, SECOND / 2);
    type_line(&mut emu, "2026/12/22 12:00:00");
    wait_until(&mut emu, 20, "OS-9 prompt", |emu| at_prompt(emu, "OS9:"));
    assert!(screen(&emu).contains("DECEMBER 22, 2026"), "{}", screen(&emu));
    type_line(&mut emu, "DIR /D1");
    wait_until(&mut emu, 30, "directory", |emu| at_prompt(emu, "OS9:"));
    assert!(screen(&emu).contains("CMDS      NITROS9"), "{}", screen(&emu));
}

#[test]
fn os9_and_disks_need_the_right_machine() {
    let mut emu = Emulator::new();
    apply_machine(&mut emu, MachineKind::Dragon32);
    assert!(disk_start_os9(&mut emu).is_err());
    assert!(!disk_state(&emu).unwrap().controller);
    apply_machine(&mut emu, MachineKind::MsBasic);
    assert!(disk_state(&emu).is_none());
    assert!(disk_set_controller(&mut emu, true).is_err());
    assert!(disk_insert_blank(&mut emu, 0, "x".into(), true).is_err());
}

#[test]
fn controller_and_rom_cartridge_share_the_slot() {
    let mut emu = boot(MachineKind::Coco2, |emu| {
        cartridge_insert(emu, "game".into(), vec![0x39; 0x2000], false).unwrap();
    });
    assert_eq!(lines(&emu)[0], "EXTENDED COLOR BASIC 1.1");
    let regs = |emu: &Emulator| {
        machine_state(emu)
            .io_registers
            .iter()
            .filter(|r| (0xFF40..0xFF50).contains(&r.address))
            .count()
    };
    assert_eq!(regs(&emu), 0);

    // Plugging the controller in replaces the cartridge and cold-starts BASIC.
    assert!(disk_set_controller(&mut emu, true).unwrap().controller);
    assert!(!cartridge_state(&emu).unwrap().loaded);
    wait_for(&mut emu, "DISK EXTENDED COLOR BASIC", 5);
    assert_eq!(regs(&emu), 5);
    disk_insert_blank(&mut emu, 2, "stays.dsk".into(), true).unwrap();

    // And the other way round; the disk stays in its drive.
    cartridge_insert(&mut emu, "game".into(), vec![0x39; 0x2000], false).unwrap();
    let state = disk_state(&emu).unwrap();
    assert!(!state.controller && state.drives[2].loaded);
    wait_until(&mut emu, 5, "BASIC", |emu| at_prompt(emu, "OK"));
    assert_eq!(lines(&emu)[0], "EXTENDED COLOR BASIC 1.1");
}

#[test]
fn the_controller_wins_over_an_ay_at_the_same_address() {
    let mut emu = Emulator::new();
    apply_machine(&mut emu, MachineKind::Coco2);
    let mut ay = get_ay_config(&emu);
    ay.enabled = true;
    ay.base_addr = 0xFF40;
    set_ay_config(&mut emu, ay);
    assert!(!disk_state(&emu).unwrap().hides_ay);
    let state = disk_insert_blank(&mut emu, 0, "a.dsk".into(), true).unwrap();
    assert!(state.hides_ay);
    wait_until(&mut emu, 5, "BASIC", |emu| at_prompt(emu, "OK"));
    run_cycles(&mut emu, SECOND / 2);
    basic(&mut emu, "DIR", 10);
    assert!(!screen(&emu).contains("ERROR"), "{}", screen(&emu));
    ay.base_addr = 0xFF60;
    set_ay_config(&mut emu, ay);
    assert!(!disk_state(&emu).unwrap().hides_ay);
}
