//! End-to-end tests of TaskDOS on the emulated CoCo 2: the boot sequence, the
//! shell, multitasking and the tools, all through keyboard and screen.

use m6809_core::Emulator;
use m6809_machine::*;

const SECOND: u64 = 894_886;
const TRACK: usize = 18 * 256;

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
        .map(|l| l.trim_end_matches(|c: char| c == ' ' || !c.is_ascii()).to_string())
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

/// The last line is an empty command line: screen number, drive and `:>`.
fn at_prompt(emu: &Emulator) -> bool {
    lines(emu).last().is_some_and(|l| l.len() == 5 && l.ends_with(":>"))
}

fn press(emu: &mut Emulator, code: &str, key: &str) {
    for down in [true, false] {
        machine_host_key_event(emu, code, Some(key), down);
        run_cycles(emu, 40_000);
    }
}

fn type_text(emu: &mut Emulator, text: &str) {
    for key in text.chars() {
        press(emu, "Typed", &key.to_string());
    }
}

fn type_line(emu: &mut Emulator, text: &str) {
    type_text(emu, text);
    press(emu, "Enter", "Enter");
}

/// CLEAR together with another key.
fn clear_with(emu: &mut Emulator, key: &str) {
    machine_host_key_event(emu, "Home", Some("Home"), true);
    run_cycles(emu, 40_000);
    press(emu, "Typed", key);
    machine_host_key_event(emu, "Home", Some("Home"), false);
    run_cycles(emu, 40_000);
}

/// Run a command to its end and return what it printed.
fn command(emu: &mut Emulator, text: &str, seconds: u64) -> Vec<String> {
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

fn boot() -> Emulator {
    let mut emu = Emulator::new();
    apply_machine(&mut emu, MachineKind::Coco2);
    disk_start_taskdos(&mut emu).unwrap();
    wait_until(&mut emu, 20, "TaskDOS", at_prompt);
    assert_eq!(lines(&emu), ["TASKDOS 1.3 - TRY HELP OR MC", "1 0:>"]);
    emu
}

/// A file of the disk in `drive`, read by the rules of Disk BASIC.
fn file(emu: &Emulator, drive: usize, name: &str) -> Option<Vec<u8>> {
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

fn text(emu: &Emulator, drive: usize, name: &str) -> String {
    let data = file(emu, drive, name).unwrap_or_else(|| panic!("{name} is missing"));
    String::from_utf8(data).unwrap().replace('\r', "\n")
}

/// Assemble the program from its source on the second or third disk; the result must be
/// the file that the assembler of the emulator has made.
fn assembles_itself(drive: usize, name: &str, seconds: u64) {
    let mut emu = boot();
    let program = format!("{name}.CMD");
    let expected = file(&emu, 0, &program).unwrap();
    // ASM.CMD is found on drive 0, its files on the current drive.
    command(&mut emu, &format!("{drive}:"), 5);
    let output = command(&mut emu, &format!("ASM {name}"), seconds);
    assert_eq!(output.len(), 1, "{output:?}");
    assert!(output[0].starts_with(&format!("{} BYTES, ", expected.len())), "{output:?}");
    assert_eq!(file(&emu, drive, &program).unwrap(), expected);
}

/// Disassemble a program into a file and assemble that again.
fn survives_the_disassembler(name: &str, seconds: u64) {
    let mut emu = boot();
    assert!(command(&mut emu, &format!("DASM {name} >NEW.ASM"), seconds).is_empty());
    let output = command(&mut emu, "ASM NEW", seconds);
    assert!(output[0].contains("BYTES"), "{output:?}");
    assert_eq!(file(&emu, 0, "NEW.CMD"), file(&emu, 0, &format!("{name}.CMD")));
}

#[test]
fn asm_assembles_itself() {
    assembles_itself(1, "ASM", 70);
}

#[test]
fn asm_assembles_dasm() {
    assembles_itself(1, "DASM", 70);
}

#[test]
fn asm_assembles_edit() {
    assembles_itself(1, "EDIT", 40);
}

#[test]
fn asm_assembles_the_small_tools() {
    for name in ["FORMAT", "DUMP", "BACKUP"] {
        assembles_itself(1, name, 20);
    }
}

#[test]
fn asm_assembles_find_and_check() {
    for name in ["FIND", "CHECK"] {
        assembles_itself(1, name, 20);
    }
}

#[test]
fn asm_assembles_mc() {
    assembles_itself(1, "MC", 80);
}

#[test]
fn asm_assembles_blocks() {
    assembles_itself(2, "BLOCKS", 60);
}

#[test]
fn asm_assembles_munch() {
    assembles_itself(2, "MUNCH", 80);
}

#[test]
fn mc_survives_the_disassembler() {
    survives_the_disassembler("MC", 60);
}

#[test]
fn edit_survives_the_disassembler() {
    survives_the_disassembler("EDIT", 40);
}

#[test]
fn asm_survives_the_disassembler() {
    survives_the_disassembler("ASM", 50);
}

#[test]
fn files_can_be_copied_renamed_and_deleted() {
    let mut emu = boot();
    disk_insert_blank(&mut emu, 1, "work.dsk".into(), true).unwrap();
    assert_eq!(command(&mut emu, "HELLO", 10), ["HELLO WORLD"]);
    assert_eq!(command(&mut emu, "COPY HELLO.* 1:", 20), ["0:HELLO.CMD", "0:HELLO.ASM"]);
    assert_eq!(file(&emu, 1, "HELLO.ASM"), file(&emu, 0, "HELLO.ASM"));
    command(&mut emu, "1:", 5);
    command(&mut emu, "REN HELLO.CMD HI.CMD", 10);
    assert_eq!(command(&mut emu, "HI THERE", 10), ["HELLO THERE"]);
    // Programs are also found on drive 0, unless a drive is given.
    assert_eq!(command(&mut emu, "HELLO", 10), ["HELLO WORLD"]);
    assert_eq!(command(&mut emu, "1:HELLO", 10), ["ERROR: NOT FOUND"]);
    assert_eq!(command(&mut emu, "DEL HELLO.ASM", 10), ["1 FILE(S) DELETED"]);
    let output = command(&mut emu, "DIR", 10);
    assert_eq!(output, ["DRIVE 1, SIZES IN K", "HI      .CMD  1", "1 FILES, 150K FREE"]);
}

#[test]
fn output_goes_to_files_and_errors_are_reported() {
    let mut emu = boot();
    command(&mut emu, "ECHO HELLO DISK >NOTE.TXT", 10);
    assert_eq!(text(&emu, 0, "NOTE.TXT"), "HELLO DISK\n");
    assert_eq!(command(&mut emu, "TYPE NOTE.TXT", 10), ["HELLO DISK"]);
    assert_eq!(command(&mut emu, "DIR 3:", 10).last().unwrap(), "ERROR: NO DISK");
    assert_eq!(command(&mut emu, "KILL 99", 10), ["ERROR: NO SUCH TASK"]);
    disk_write_protect(&emu, 0, true).unwrap();
    assert_eq!(command(&mut emu, "ECHO X >NOTE.TXT", 10), ["ERROR: WRITE PROTECTED"]);
    assert_eq!(text(&emu, 0, "NOTE.TXT"), "HELLO DISK\n");
    disk_write_protect(&emu, 0, false).unwrap();

    assert_eq!(command(&mut emu, "ASM README", 10), ["ERROR: NOT FOUND"]);
    // A program with an error does not replace the one that works.
    let hello = file(&emu, 0, "HELLO.CMD");
    command(&mut emu, "ECHO X LDA NOWHERE >HELLO.ASM", 10);
    let output = command(&mut emu, "ASM HELLO", 10);
    assert_eq!(output, ["LINE 1: UNKNOWN NAME", "X LDA NOWHERE", "1 ERROR(S)"]);
    assert_eq!(file(&emu, 0, "HELLO.CMD"), hello);
}

#[test]
fn four_screens_work_at_the_same_time() {
    let mut emu = boot();
    type_line(&mut emu, "ASM 1:FORMAT");
    press(&mut emu, "Home", "Home");
    wait_for(&mut emu, "2 0:>", 5);
    // Typed while the other task keeps the disk busy.
    type_line(&mut emu, "ASM 1:DUMP");
    clear_with(&mut emu, "4");
    wait_for(&mut emu, "4 0:>", 5);
    let tasks = command(&mut emu, "PS", 10).join("\n");
    assert_eq!(tasks.matches("ASM ").count(), 2, "{tasks}");
    clear_with(&mut emu, "1");
    wait_for(&mut emu, "430 BYTES, 35 SYMBOLS", 40);
    clear_with(&mut emu, "2");
    wait_for(&mut emu, "243 BYTES, 28 SYMBOLS", 40);
    let original = boot();
    for name in ["FORMAT.CMD", "DUMP.CMD"] {
        assert_eq!(file(&emu, 1, name), file(&original, 0, name));
    }
}

#[test]
fn background_tasks_run_beside_the_shell() {
    let mut emu = boot();
    assert_eq!(command(&mut emu, "PRIMES >P.TXT &", 10), ["TASK 5"]);
    type_line(&mut emu, "CLOCK &");
    wait_for(&mut emu, "TASK 6", 10);
    let clock = |emu: &Emulator| screen(emu).lines().next().unwrap()[24..].to_string();
    wait_until(&mut emu, 5, "clock", |emu| clock(emu).starts_with("00:00:"));
    let before = clock(&emu);
    assert_eq!(command(&mut emu, "ECHO STILL HERE", 10).last().unwrap(), "STILL HERE");
    assert_ne!(clock(&emu), before);

    command(&mut emu, "KILL 6", 10);
    command(&mut emu, "KILL 5", 10);
    let tasks = command(&mut emu, "PS", 10).join("\n");
    assert!(!tasks.contains("PRIMES") && !tasks.contains("CLOCK"), "{tasks}");
    // A stopped program leaves no half file and no memory behind.
    assert!(file(&emu, 0, "P.TXT").is_none());
    assert_eq!(command(&mut emu, "MEM", 10), ["46K FREE, LARGEST BLOCK 46K"]);
}

#[test]
fn background_tasks_leave_room_for_commands() {
    let mut emu = boot();
    for task in 5..12 {
        assert_eq!(command(&mut emu, "CLOCK &", 10).last().unwrap(), &format!("TASK {task}"));
    }
    assert_eq!(command(&mut emu, "CLOCK &", 10).last().unwrap(), "ERROR: TOO MANY TASKS");
    assert_eq!(command(&mut emu, "PS", 10).len(), 13);
    for task in 5..12 {
        command(&mut emu, &format!("KILL {task}"), 10);
    }
    assert_eq!(command(&mut emu, "PS", 10).len(), 6);
}

#[test]
fn break_stops_the_program_in_front() {
    let mut emu = boot();
    type_line(&mut emu, "PRIMES");
    wait_for(&mut emu, "2 3 5 7 11 13 17 19", 10);
    assert!(!at_prompt(&emu));
    press(&mut emu, "Pause", "Pause");
    wait_until(&mut emu, 5, "prompt", |emu| {
        lines(emu).last().is_some_and(|l| l.ends_with("1 0:>"))
    });
    assert_eq!(command(&mut emu, "PRIMES 20", 10), ["2 3 5 7 11 13 17 19"]);
}

#[test]
fn the_editor_changes_a_program() {
    let mut emu = boot();
    type_line(&mut emu, "EDIT HELLO");
    wait_for(&mut emu, "HELLO.ASM      1:1", 10);
    clear_with(&mut emu, "F");
    wait_for(&mut emu, "FIND:", 5);
    type_line(&mut emu, "WORLD\"");
    wait_until(&mut emu, 5, "WORLD", |emu| !screen(emu).contains("FIND:"));
    type_text(&mut emu, "NEW ");
    wait_for(&mut emu, "FCC \"NEW WORLD\",0", 5);
    clear_with(&mut emu, "X");
    wait_until(&mut emu, 10, "prompt", at_prompt);
    command(&mut emu, "ASM HELLO", 20);
    assert_eq!(command(&mut emu, "HELLO", 10), ["HELLO NEW WORLD"]);

    // A new file; leaving without saving asks first.
    type_line(&mut emu, "EDIT A.TXT");
    wait_for(&mut emu, "NEW FILE", 10);
    type_line(&mut emu, "ONE");
    type_line(&mut emu, "TWO");
    press(&mut emu, "ArrowUp", "ArrowUp");
    clear_with(&mut emu, "L");
    press(&mut emu, "ArrowUp", "ArrowUp");
    clear_with(&mut emu, "Y");
    wait_until(&mut emu, 5, "TWO first", |emu| lines(emu)[..2] == ["TWO", "ONE"]);
    clear_with(&mut emu, "Q");
    wait_for(&mut emu, "SAVE CHANGES", 5);
    type_text(&mut emu, "Y");
    wait_until(&mut emu, 10, "prompt", at_prompt);
    assert_eq!(text(&emu, 0, "A.TXT"), "TWO\nONE\n");
}

#[test]
fn format_makes_a_disk_that_starts_taskdos() {
    let mut emu = boot();
    disk_insert_blank(&mut emu, 1, "new.dsk".into(), false).unwrap();
    type_line(&mut emu, "FORMAT 1 /S");
    wait_for(&mut emu, "(Y/N)?", 10);
    type_text(&mut emu, "Y");
    wait_for(&mut emu, "FORMATTED", 60);
    command(&mut emu, "COPY HELLO.CMD 1:", 20);
    let disk = disk_export(&emu, 1).unwrap().file;
    assert_eq!(disk.len(), 35 * TRACK);

    let mut emu = Emulator::new();
    apply_machine(&mut emu, MachineKind::Coco2);
    disk_insert(&mut emu, 0, "new.dsk".into(), &disk).unwrap();
    disk_set_controller(&mut emu, true).unwrap();
    wait_for(&mut emu, "OK", 5);
    run_cycles(&mut emu, SECOND);
    type_line(&mut emu, "DOS");
    wait_until(&mut emu, 20, "TaskDOS", at_prompt);
    assert_eq!(command(&mut emu, "HELLO", 10), ["HELLO WORLD"]);
}

#[test]
fn disk_basic_reads_the_disk_and_bye_returns_to_it() {
    let mut emu = boot();
    command(&mut emu, "ECHO 10 PRINT \"FROM TASKDOS\" >P.BAS", 10);
    type_line(&mut emu, "BYE");
    wait_for(&mut emu, "DISK EXTENDED COLOR BASIC", 10);
    wait_for(&mut emu, "OK", 5);
    type_line(&mut emu, "LOAD\"P\"");
    wait_until(&mut emu, 10, "LOAD", |emu| lines(emu).iter().filter(|l| *l == "OK").count() == 2);
    type_line(&mut emu, "RUN");
    wait_for(&mut emu, "\nFROM TASKDOS", 5);
}

#[test]
fn taskdos_needs_the_coco() {
    let mut emu = Emulator::new();
    apply_machine(&mut emu, MachineKind::Dragon32);
    assert!(disk_start_taskdos(&mut emu).is_err());
}

/// TaskDOS from this disk in drive 0.
fn boot_from(disk: &[u8]) -> Emulator {
    let mut emu = Emulator::new();
    apply_machine(&mut emu, MachineKind::Coco2);
    disk_insert(&mut emu, 0, "own.dsk".into(), disk).unwrap();
    disk_set_controller(&mut emu, true).unwrap();
    wait_for(&mut emu, "OK", 5);
    run_cycles(&mut emu, SECOND);
    type_line(&mut emu, "DOS");
    wait_until(&mut emu, 30, "TaskDOS", at_prompt);
    emu
}

#[test]
fn an_empty_drive_1_gets_the_sources() {
    let mut emu = boot();
    assert!(text(&emu, 1, "MC.ASM").contains("MIDNIGHT COMMANDER"));
    disk_insert_blank(&mut emu, 1, "mine.dsk".into(), true).unwrap();
    let state = disk_start_taskdos(&mut emu).unwrap();
    assert_eq!(state.drives[1].name.as_deref(), Some("mine.dsk"));
}

#[test]
fn batch_files_run_their_commands() {
    let mut emu = boot();
    // An & that is not at the end belongs to the command.
    for line in ["ECHO CLOCK & >AUTO.BAT", "ECHO ; COMMENT >>AUTO.BAT", "ECHO HELLO YOU >>AUTO.BAT"] {
        assert!(command(&mut emu, line, 10).is_empty());
    }
    assert_eq!(text(&emu, 0, "AUTO.BAT"), "CLOCK &\n; COMMENT\nHELLO YOU\n");
    let disk = disk_export(&emu, 0).unwrap().file;

    type_line(&mut emu, "DO AUTO");
    wait_for(&mut emu, "\nHELLO YOU", 10);
    wait_until(&mut emu, 5, "the end of the batch file", at_prompt);
    assert_eq!(command(&mut emu, "DO NIX", 10), ["ERROR: NOT FOUND"]);

    let mut emu = boot_from(&disk);
    wait_for(&mut emu, "\nHELLO YOU", 10);
    wait_until(&mut emu, 5, "the end of AUTO.BAT", at_prompt);
    let tasks = command(&mut emu, "PS", 10);
    assert!(tasks.iter().any(|l| l.contains("CLOCK")), "{tasks:?}");
}

#[test]
fn two_arrows_append_to_a_file() {
    let mut emu = boot();
    disk_insert_blank(&mut emu, 1, "work.dsk".into(), true).unwrap();
    for word in ["ONE", "TWO"] {
        command(&mut emu, &format!("ECHO {word} >>1:LOG.TXT"), 10);
    }
    assert_eq!(text(&emu, 1, "LOG.TXT"), "ONE\nTWO\n");
    disk_write_protect(&emu, 1, true).unwrap();
    let output = command(&mut emu, "ECHO THREE >>1:LOG.TXT", 10);
    assert_eq!(output, ["ERROR: WRITE PROTECTED"]);
    assert_eq!(text(&emu, 1, "LOG.TXT"), "ONE\nTWO\n");
}

/// Start MC; its left window shows drive 0, the right one drive 1.
fn mc(emu: &mut Emulator) {
    type_line(emu, "MC");
    wait_for(emu, "0END", 20);
    wait_for(emu, "\n0:>", 5);
}

/// Answer a question of MC instead of its suggestion.
fn answer(emu: &mut Emulator, text: &str) {
    machine_host_key_event(emu, "ShiftLeft", Some("Shift"), true);
    run_cycles(emu, 40_000);
    press(emu, "ArrowLeft", "ArrowLeft");
    machine_host_key_event(emu, "ShiftLeft", Some("Shift"), false);
    run_cycles(emu, 40_000);
    type_line(emu, text);
}

/// Put the bar of the active window on a file.
fn select(emu: &mut Emulator, name: &str) {
    clear_with(emu, "T");
    for _ in 0..72 {
        run_cycles(emu, SECOND / 10);
        if lines(emu).iter().any(|l| l.contains(&format!(":{name} ")) && l.ends_with("BYTES")) {
            return;
        }
        press(emu, "ArrowDown", "ArrowDown");
    }
    panic!("{name} not found:\n{}", screen(emu));
}

/// The line below the windows of MC shows the size of the selected file.
fn size_line(emu: &Emulator, name: &str) -> String {
    format!("0:{name} {} BYTES", file(emu, 0, name).unwrap().len())
}

#[test]
fn mc_copies_marked_files_and_asks_before_it_overwrites() {
    let mut emu = boot();
    disk_insert_blank(&mut emu, 1, "work.dsk".into(), true).unwrap();
    mc(&mut emu);
    type_text(&mut emu, "+");
    wait_for(&mut emu, "MARK WHICH FILES?", 5);
    answer(&mut emu, "*.ASM");
    wait_for(&mut emu, "3 FILES MARKED, 3K", 5);
    type_text(&mut emu, "5");
    wait_for(&mut emu, "COPY 3 FILES TO:", 5);
    press(&mut emu, "Enter", "Enter");
    wait_for(&mut emu, "1:  3F", 30);
    for name in ["HELLO.ASM", "PRIMES.ASM", "CLOCK.ASM"] {
        assert_eq!(file(&emu, 0, name), file(&emu, 1, name), "{name}");
        assert!(file(&emu, 1, name).is_some());
    }

    // The same name again: no, then yes with other contents.
    select(&mut emu, "README.TXT");
    let size = size_line(&emu, "README.TXT");
    for (key, copied) in [("N", false), ("Y", true)] {
        type_text(&mut emu, "5");
        wait_for(&mut emu, "COPY 0:README.TXT TO:", 5);
        answer(&mut emu, "1:HELLO.ASM");
        wait_for(&mut emu, "1:HELLO.ASM EXISTS: Y/N/ALL?", 10);
        type_text(&mut emu, key);
        wait_for(&mut emu, &size, 20);
        assert_eq!(file(&emu, 0, "README.TXT") == file(&emu, 1, "HELLO.ASM"), copied);
    }
    type_text(&mut emu, "0");
    wait_until(&mut emu, 5, "the shell", at_prompt);
}

#[test]
fn mc_renames_moves_and_deletes() {
    let mut emu = boot();
    disk_insert_blank(&mut emu, 1, "work.dsk".into(), true).unwrap();
    let clock = file(&emu, 0, "CLOCK.ASM").unwrap();
    mc(&mut emu);
    select(&mut emu, "CLOCK.ASM");
    type_text(&mut emu, "6");
    wait_for(&mut emu, "MOVE 0:CLOCK.ASM TO:", 5);
    answer(&mut emu, "CLOCKS.ASM");
    wait_for(&mut emu, "CLOCKS   ASM", 20);
    assert!(file(&emu, 0, "CLOCK.ASM").is_none());

    select(&mut emu, "CLOCKS.ASM");
    type_text(&mut emu, "6");
    wait_for(&mut emu, "TO:", 5);
    press(&mut emu, "Enter", "Enter");
    wait_for(&mut emu, "1:  1F", 30);
    assert!(file(&emu, 0, "CLOCKS.ASM").is_none());
    assert_eq!(file(&emu, 1, "CLOCKS.ASM").unwrap(), clock);

    press(&mut emu, "ArrowRight", "ArrowRight");
    for (key, files) in [("N", "1:  1F"), ("Y", "1:  0F")] {
        type_text(&mut emu, "8");
        wait_for(&mut emu, "DELETE 1:CLOCKS.ASM (Y/N)?", 5);
        type_text(&mut emu, key);
        run_cycles(&mut emu, SECOND * 4);
        wait_for(&mut emu, files, 20);
    }
    assert!(file(&emu, 1, "CLOCKS.ASM").is_none());
}

#[test]
fn break_stops_mc_while_it_copies() {
    let mut emu = boot();
    disk_insert_blank(&mut emu, 2, "work.dsk".into(), true).unwrap();
    mc(&mut emu);
    press(&mut emu, "ArrowRight", "ArrowRight");
    select(&mut emu, "DASM.ASM");
    type_text(&mut emu, "5");
    wait_for(&mut emu, "TO:", 5);
    answer(&mut emu, "2:");
    wait_for(&mut emu, "1:DASM.ASM > 2:DASM.ASM", 5);
    run_cycles(&mut emu, SECOND * 4);
    press(&mut emu, "End", "End");
    wait_for(&mut emu, "STOPPED", 8);
    type_text(&mut emu, "0");
    wait_until(&mut emu, 5, "the shell", at_prompt);
    assert_eq!(command(&mut emu, "CHECK 2", 20), ["0 FILES, 0K USED", "NO ERRORS"]);
}

#[test]
fn mc_shows_and_runs_files_and_commands() {
    let mut emu = boot();
    mc(&mut emu);
    select(&mut emu, "README.TXT");
    press(&mut emu, "Enter", "Enter");
    wait_for(&mut emu, "FOUR SCREENS WITH A COMMAND LINE", 10);
    type_text(&mut emu, "B");
    wait_for(&mut emu, "ASM BLOCKS      MAKES A GAME", 10);
    wait_for(&mut emu, "END", 5);
    type_text(&mut emu, "TH");
    wait_for(&mut emu, "0000 5441534B444F5320 TASKDOS", 5);
    type_text(&mut emu, "0");
    let size = size_line(&emu, "README.TXT");
    wait_for(&mut emu, &size, 5);

    select(&mut emu, "HELLO.CMD");
    press(&mut emu, "Enter", "Enter");
    wait_for(&mut emu, "PRESS A KEY", 10);
    assert!(lines(&emu).contains(&"HELLO WORLD".to_string()));
    press(&mut emu, "Enter", "Enter");
    wait_for(&mut emu, "\n0:>", 10);
    run_cycles(&mut emu, SECOND / 10);
    type_line(&mut emu, "HELLO MC");
    wait_for(&mut emu, "\nHELLO MC", 10);
    press(&mut emu, "Enter", "Enter");
    wait_for(&mut emu, "0:HELLO.CMD ", 10);

    // Assemble a file and leave the editor again, both from MC.
    press(&mut emu, "ArrowRight", "ArrowRight");
    select(&mut emu, "DUMP.ASM");
    type_text(&mut emu, "7");
    wait_for(&mut emu, "SYMBOLS", 20);
    press(&mut emu, "Enter", "Enter");
    wait_for(&mut emu, "DUMP     CMD", 10);
    assert_eq!(file(&emu, 1, "DUMP.CMD"), file(&emu, 0, "DUMP.CMD"));
    select(&mut emu, "DUMP.ASM");
    type_text(&mut emu, "4");
    wait_for(&mut emu, "CLR/=HELP", 10);
    clear_with(&mut emu, "Q");
    wait_for(&mut emu, "0END", 10);
}

#[test]
fn mc_leaves_no_half_files_on_a_full_disk() {
    let mut emu = boot();
    disk_insert_blank(&mut emu, 2, "full.dsk".into(), true).unwrap();
    // 126K of 153K are taken by the sources; MC.ASM does not fit twice.
    command(&mut emu, "COPY 1:*.* 2:", 200);
    mc(&mut emu);
    type_text(&mut emu, "2");
    wait_for(&mut emu, "SHOW WHICH DRIVE (0-3)?", 5);
    type_text(&mut emu, "2");
    wait_for(&mut emu, "2: 13F", 10);
    press(&mut emu, "ArrowRight", "ArrowRight");
    select(&mut emu, "MC.ASM");
    type_text(&mut emu, "5");
    wait_for(&mut emu, "TO:", 5);
    answer(&mut emu, "2:TWICE.ASM");
    wait_for(&mut emu, "ERROR: DISK FULL", 60);
    press(&mut emu, "Enter", "Enter");
    wait_for(&mut emu, "2: 13F", 10);
    type_text(&mut emu, "0");
    wait_until(&mut emu, 5, "the shell", at_prompt);
    let output = command(&mut emu, "CHECK 2", 20);
    assert_eq!(output, ["13 FILES, 126K USED", "NO ERRORS"]);
}

#[test]
fn find_shows_lines_with_a_text() {
    let mut emu = boot();
    let output = command(&mut emu, "FIND \"hello world\"", 30);
    assert_eq!(output, ["0 LINES IN 0 FILES"]);
    let output = command(&mut emu, "FIND FORMAT *.TXT", 30);
    let count = text(&emu, 0, "README.TXT").lines().filter(|l| l.contains("FORMAT")).count();
    assert_eq!(output[0], "0:README.TXT");
    assert_eq!(output.last().unwrap(), &format!("{count} LINES IN 1 FILES"));
}

#[test]
fn backup_copies_a_whole_disk() {
    let mut emu = boot();
    disk_insert_blank(&mut emu, 2, "copy.dsk".into(), true).unwrap();
    type_line(&mut emu, "BACKUP 0 2");
    wait_for(&mut emu, "(Y/N)?", 10);
    type_text(&mut emu, "Y");
    wait_for(&mut emu, "DONE", 60);
    let copy = disk_export(&emu, 2).unwrap().file;
    assert_eq!(copy, disk_export(&emu, 0).unwrap().file);
    assert_eq!(command(&mut boot_from(&copy), "HELLO", 10), ["HELLO WORLD"]);
}

#[test]
fn check_finds_damaged_file_tables() {
    let mut emu = boot();
    assert_eq!(command(&mut emu, "CHECK", 20).last().unwrap(), "NO ERRORS");
    let table = 17 * TRACK + 256;
    let entry = |disk: &[u8], n: usize| usize::from(disk[17 * TRACK + 512 + n * 32 + 13]);
    let mut disk = disk_export(&emu, 1).unwrap().file;
    let free = (0..68).find(|&g| disk[table + g] == 0xFF).unwrap();
    disk[table + free] = 0xC1; // nobody has it
    let first = entry(&disk, 0);
    disk[17 * TRACK + 512 + 32 + 13] = first as u8; // two files share a granule
    let third = entry(&disk, 2);
    disk[table + third] = 0xFF; // ends in free space
    disk_insert(&mut emu, 1, "bad.dsk".into(), &disk).unwrap();
    let output = command(&mut emu, "CHECK 1", 20);
    assert_eq!(
        output,
        [
            "PRIMES  .ASM SHARES SPACE",
            "CLOCK   .ASM HAS NO END",
            "4K BELONG TO NO FILE",
            "/F SETS THEM FREE",
            "13 FILES, 123K USED",
            "3 ERRORS",
        ]
    );
    let output = command(&mut emu, "CHECK 1 /F", 20);
    assert!(output.contains(&"THEY ARE FREE NOW".to_string()), "{output:?}");
    let fixed = disk_export(&emu, 1).unwrap().file;
    assert_eq!(fixed[table + free], 0xFF);
    // Only the granule table has changed.
    let changed: Vec<usize> = (0..fixed.len()).filter(|&i| fixed[i] != disk[i]).collect();
    assert_eq!(changed.len(), 2);
    assert!(changed.iter().all(|i| (table..table + 68).contains(i)));
}

fn vdp(emu: &Emulator) -> &Vdp {
    machine_container(emu).unwrap().vdp()
}

fn video_text(emu: &Emulator, needle: &str) -> bool {
    let names = &vdp(emu).vram().unwrap()[0x1800..0x1B00];
    names.windows(needle.len()).any(|w| w == needle.as_bytes())
}

/// Start a game, wait for its title and begin; the address of its variables.
fn play(emu: &mut Emulator, name: &str) -> usize {
    type_line(emu, name);
    wait_until(emu, 10, "title", |emu| video_text(emu, "PRESS SPACE") && vdp_display_on(emu));
    press(emu, "Space", " ");
    wait_until(emu, 10, "game", |emu| video_text(emu, "SCORE") && vdp_display_on(emu));
    while emu.cpu.pc >= 0xC000 || emu.cpu.dp == 0 {
        emu.step();
    }
    usize::from(emu.cpu.dp) << 8
}

#[test]
fn blocks_can_be_played() {
    let mut emu = boot();
    let base = play(&mut emu, "BLOCKS");
    let row = base + 0x100 + 19 * 10..base + 0x100 + 200;
    press(&mut emu, "Space", " ");
    wait_until(&mut emu, 5, "block", |emu| emu.memory.ram[row.clone()].iter().any(|c| *c != 0));
    // Fill the rest of the last row: it goes when the next block lands.
    for cell in &mut emu.memory.ram[row.clone()] {
        *cell = (*cell).max(1);
    }
    run_cycles(&mut emu, SECOND / 2);
    press(&mut emu, "Space", " ");
    let lines = base + 41;
    wait_until(&mut emu, 5, "full row", |emu| emu.memory.ram[lines] == 1);
    assert!(video_text(&emu, "LINES"));
    for _ in 0..40 {
        press(&mut emu, "Space", " ");
        run_cycles(&mut emu, SECOND / 3);
        if video_text(&emu, "GAME OVER") {
            break;
        }
    }
    wait_for_video(&mut emu, "GAME OVER");
    assert_eq!(vdp(&emu).frame().unwrap().fast_accesses, 0);
    // BREAK gives the chip back.
    press(&mut emu, "End", "End");
    wait_until(&mut emu, 5, "prompt", at_prompt);
    assert!(!vdp_display_on(&emu));
}

fn wait_for_video(emu: &mut Emulator, needle: &str) {
    wait_until(emu, 10, needle, |emu| video_text(emu, needle));
}

#[test]
fn munch_can_be_played() {
    const LEFT: usize = 24;
    const LIVES: usize = 26;
    const SCORE: usize = 30;
    const LEVEL: usize = 34;
    const HERO: usize = 0x80;
    const SPOOK: usize = 0x90;
    let mut emu = boot();
    let base = play(&mut emu, "MUNCH");
    wait_for_video(&mut emu, "READY!");
    wait_until(&mut emu, 10, "start", |emu| !video_text(emu, "READY!"));
    assert_eq!(emu.memory.ram[base + LEFT], 187);
    // It runs to the left and eats dots.
    let x = emu.memory.ram[base + HERO];
    wait_until(&mut emu, 5, "dots", |emu| emu.memory.ram[base + SCORE] >= 0x30);
    assert!(emu.memory.ram[base + HERO] < x);
    // A spook on the same spot costs a life.
    let spot = [emu.memory.ram[base + HERO], emu.memory.ram[base + HERO + 1]];
    emu.memory.ram[base + SPOOK..base + SPOOK + 2].copy_from_slice(&spot);
    wait_until(&mut emu, 10, "lost life", |emu| emu.memory.ram[base + LIVES] == 2);
    wait_for_video(&mut emu, "READY!");
    wait_until(&mut emu, 10, "start", |emu| !video_text(emu, "READY!"));
    // The last dot leads to the next maze.
    emu.memory.ram[base + LEFT] = 1;
    press(&mut emu, "ArrowRight", "ArrowRight");
    wait_until(&mut emu, 10, "level 2", |emu| emu.memory.ram[base + LEVEL] == 2);
    wait_until(&mut emu, 10, "new maze", |emu| emu.memory.ram[base + LEFT] == 187);
    assert_eq!(vdp(&emu).frame().unwrap().fast_accesses, 0);
    wait_until(&mut emu, 10, "start", |emu| !video_text(emu, "READY!"));
    press(&mut emu, "Typed", "Q");
    wait_until(&mut emu, 5, "prompt", at_prompt);
    assert!(!vdp_display_on(&emu));
}

#[test]
fn one_program_at_a_time_has_the_video_chip() {
    let mut emu = boot();
    play(&mut emu, "BLOCKS");
    // The game waits without a picture while another screen is in front.
    press(&mut emu, "Home", "Home");
    wait_for(&mut emu, "2 0:>", 5);
    wait_until(&mut emu, 2, "no picture", |emu| !vdp_display_on(emu));
    wait_until(&mut emu, 1, "silence", |emu| loudness(emu) == [0; 3]);
    assert_eq!(command(&mut emu, "MUNCH", 10).last().unwrap(), "ERROR: IN USE");
    clear_with(&mut emu, "1");
    wait_until(&mut emu, 2, "the picture", vdp_display_on);
    press(&mut emu, "End", "End");
    wait_until(&mut emu, 5, "prompt", at_prompt);
    play(&mut emu, "MUNCH");
    press(&mut emu, "End", "End");
    wait_until(&mut emu, 5, "prompt", at_prompt);

    set_vdp_config(&mut emu, VdpConfig { enabled: false, base_addr: VDP_DEFAULT_BASE });
    assert_eq!(command(&mut emu, "BLOCKS", 10).last().unwrap(), "ERROR: NO VIDEO CHIP");
}

/// Loudness of the three voices of the sound chip.
fn loudness(emu: &Emulator) -> [u8; 3] {
    let registers = get_ay_state(emu).unwrap().registers;
    [registers[8], registers[9], registers[10]]
}

/// Period of the second voice, the bass of the music.
fn bass(emu: &Emulator) -> u16 {
    let registers = get_ay_state(emu).unwrap().registers;
    u16::from_be_bytes([registers[3], registers[2]])
}

/// The disk controller covers the usual address of the AY-3-8910.
#[test]
fn taskdos_moves_the_sound_chip_out_of_the_way() {
    let mut emu = Emulator::new();
    apply_machine(&mut emu, MachineKind::Coco2);
    set_ay_config(&mut emu, AyConfig { enabled: true, ..AyConfig::default() });
    let state = disk_start_taskdos(&mut emu).unwrap();
    let ay = get_ay_config(&emu);
    assert_eq!((ay.enabled, ay.base_addr, state.hides_ay), (true, 0xFF60, false));
}

#[test]
fn munch_plays_music_that_follows_the_game() {
    const MAP: std::ops::Range<usize> = 0x120..0x120 + 22 * 32;
    const FEAR: usize = 36;
    const A2: u16 = 568;
    const F_SHARP2: u16 = 676; // only when the spooks are afraid
    let mut emu = boot();
    let base = play(&mut emu, "MUNCH");
    wait_until(&mut emu, 5, "tune", |emu| loudness(emu)[..2] == [13, 13]);
    wait_until(&mut emu, 10, "start", |emu| !video_text(emu, "READY!"));
    wait_until(&mut emu, 2, "music of the hunt", |emu| bass(emu) == A2);
    // Big dots everywhere: the next one makes them afraid.
    for cell in &mut emu.memory.ram[base + MAP.start..base + MAP.end] {
        *cell = if *cell == 1 { 2 } else { *cell };
    }
    wait_until(&mut emu, 5, "music of the fear", |emu| bass(emu) == F_SHARP2);
    for cell in &mut emu.memory.ram[base + MAP.start..base + MAP.end] {
        *cell = if *cell == 2 { 1 } else { *cell };
    }
    emu.memory.ram[base + FEAR] = 0;
    wait_until(&mut emu, 6, "music of the hunt again", |emu| bass(emu) == A2);

    press(&mut emu, "Typed", "P");
    for _ in 0..20 {
        run_cycles(&mut emu, SECOND / 20);
        assert_eq!(loudness(&emu), [0; 3], "pause");
    }
    press(&mut emu, "Typed", "P");
    wait_until(&mut emu, 2, "music after the pause", |emu| loudness(emu) != [0; 3]);
    press(&mut emu, "End", "End");
    wait_until(&mut emu, 5, "prompt", at_prompt);
    assert_eq!(loudness(&emu), [0; 3]);
    assert_eq!(get_ay_state(&emu).unwrap().registers[7], 0x3F);
}

#[test]
fn m_turns_the_music_off_but_not_the_sounds() {
    let mut emu = boot();
    play(&mut emu, "BLOCKS");
    wait_until(&mut emu, 2, "music", |emu| loudness(emu)[0] > 0);
    press(&mut emu, "Typed", "M");
    run_cycles(&mut emu, SECOND / 10);
    for _ in 0..20 {
        run_cycles(&mut emu, SECOND / 20);
        assert_eq!(loudness(&emu), [0; 3]);
    }
    let code = "ArrowLeft";
    machine_host_key_event(&mut emu, code, Some(code), true);
    wait_until(&mut emu, 1, "sound", |emu| loudness(emu)[2] > 0);
    machine_host_key_event(&mut emu, code, Some(code), false);
    press(&mut emu, "Typed", "M");
    wait_until(&mut emu, 2, "music again", |emu| loudness(emu)[0] > 0);
}

/// Without the chip, or if another program has it, a game runs silently.
#[test]
fn a_game_leaves_the_sound_chip_of_another_program_alone() {
    const OWNER: usize = 0xD9E9;
    let mut emu = boot();
    emu.memory.ram[OWNER] = 99;
    let registers = get_ay_state(&emu).unwrap().registers;
    play(&mut emu, "MUNCH");
    wait_for_video(&mut emu, "READY!");
    wait_until(&mut emu, 10, "start", |emu| !video_text(emu, "READY!"));
    press(&mut emu, "End", "End");
    wait_until(&mut emu, 5, "prompt", at_prompt);
    assert_eq!(get_ay_state(&emu).unwrap().registers, registers);
    assert_eq!(emu.memory.ram[OWNER], 99);

    set_ay_config(&mut emu, AyConfig::default());
    emu.memory.ram[OWNER] = 0;
    play(&mut emu, "BLOCKS");
    press(&mut emu, "End", "End");
    wait_until(&mut emu, 5, "prompt", at_prompt);
    assert_eq!(emu.memory.ram[OWNER], 0);
}
