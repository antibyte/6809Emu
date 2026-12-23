//! End-to-end tests of the BASIC interpreter of TaskDOS and of the speech chip,
//! through keyboard, screen and files on the emulated CoCo 2.

mod taskdos_util;

use m6809_core::Emulator;
use m6809_machine::*;
use taskdos_util::*;

/// A disk with these text files.
fn disk_with(files: &[(&str, &str)]) -> Vec<u8> {
    let mut disk = vec![0xFF; 35 * TRACK];
    let mut granule = 0;
    for (n, (name, text)) in files.iter().enumerate() {
        let data = text.replace('\n', "\r").into_bytes();
        let sectors = data.len().div_ceil(256).max(1);
        let (stem, kind) = name.split_once('.').unwrap();
        let mut entry = vec![0; 32];
        entry[..11].copy_from_slice(format!("{stem:<8}{kind:<3}").as_bytes());
        entry[11..14].copy_from_slice(&[3, 0xFF, granule as u8]);
        entry[14..16].copy_from_slice(&((data.len() - (sectors - 1) * 256) as u16).to_be_bytes());
        disk[17 * TRACK + 512 + n * 32..][..32].copy_from_slice(&entry);
        let parts = data.chunks(2304).count().max(1);
        for (i, part) in data.chunks(2304).enumerate() {
            let track = granule / 2 + usize::from(granule >= 34);
            disk[track * TRACK + granule % 2 * 2304..][..part.len()].copy_from_slice(part);
            disk[17 * TRACK + 256 + granule] =
                if i + 1 < parts { granule as u8 + 1 } else { 0xC0 | (sectors - i * 9) as u8 };
            granule += 1;
        }
    }
    disk
}

/// TaskDOS with these programs on drive 3, which is the current one.
fn boot_with(files: &[(&str, &str)]) -> Emulator {
    let mut emu = boot();
    disk_insert(&mut emu, 3, "test.dsk".into(), &disk_with(files)).unwrap();
    command(&mut emu, "3:", 5);
    emu
}

/// Run a program that writes OUT.TXT; its lines without blanks at the end.
fn output_of(program: &str, seconds: u64) -> Vec<String> {
    let mut emu = boot_with(&[("T.BAS", program)]);
    let screen = command(&mut emu, "BASIC T", seconds);
    assert_eq!(screen, Vec::<String>::new());
    text(&emu, 3, "OUT.TXT").lines().map(|l| l.trim_end().to_string()).collect()
}

/// The interpreter, ready for commands.
fn basic() -> Emulator {
    let mut emu = boot();
    type_line(&mut emu, "BASIC");
    wait_for(&mut emu, "READY", 15);
    emu
}

/// What a line typed in answers, up to the next READY.
fn direct(emu: &mut Emulator, line: &str) -> Vec<String> {
    type_line(emu, "CLS");
    wait_until(emu, 5, "CLS", |emu| lines(emu) == ["READY"]);
    type_line(emu, line);
    wait_until(emu, 10, line, |emu| {
        let all = lines(emu);
        all.len() > 2 && all.last().unwrap() == "READY"
    });
    let all = lines(emu);
    all[2..all.len() - 1].to_vec()
}

#[test]
fn a_program_can_be_typed_in_changed_and_saved() {
    let mut emu = basic();
    for line in [
        "30 PRINT I*I;:NEXT",
        "10 rem squares",
        "20 FOR I=1TO4",
        "40 GOTO 60",
        "50 PRINT \"NEVER\"",
        "60 ?\"DONE\"",
    ] {
        type_line(&mut emu, line);
    }
    assert_eq!(direct(&mut emu, "RUN"), [" 1  4  9  16 DONE"]);
    type_line(&mut emu, "50");
    type_line(&mut emu, "RENUM 100,5");
    assert_eq!(
        direct(&mut emu, "LIST"),
        [
            "100 REM SQUARES",
            "105 FOR I=1 TO 4",
            "110 PRINT I*I;:NEXT",
            "115 GOTO 120",
            "120 PRINT \"DONE\"",
        ]
    );
    type_line(&mut emu, "SAVE \"0:SQUARES\"");
    type_line(&mut emu, "BYE");
    wait_until(&mut emu, 10, "prompt", at_prompt);
    assert!(text(&emu, 0, "SQUARES.BAS").ends_with("115 GOTO 120\n120 PRINT \"DONE\"\n"));
    assert_eq!(command(&mut emu, "BASIC SQUARES", 15), [" 1  4  9  16 DONE"]);
}

#[test]
fn the_language_works() {
    let program = r####"0 OPEN "O",#1,"OUT.TXT"
20 FOR I=10 TO 1 STEP -4:FOR J=1 TO 2:PRINT #1,I;J;:NEXT J,I:PRINT #1
30 I=0:WHILE I<3:I=I+1:GOSUB 500:WEND:PRINT #1
40 A=5:IF A>3 THEN IF A>9 THEN PRINT #1,"BIG" ELSE PRINT #1,"MID" ELSE PRINT #1,"SMALL"
50 ON A-3 GOTO 60,70
60 PRINT #1,"WRONG"
70 READ X,A$,B$:PRINT #1,X;A$;"/";B$:RESTORE 610:READ X:PRINT #1,X
80 DIM M(3,4),T$(5):FOR I=0 TO 3:FOR J=0 TO 4:M(I,J)=I*10+J:NEXT J,I
90 PRINT #1,M(3,4);M(1,0);M(0,3)
100 FOR I=0 TO 5:T$(I)=STRING$(I,65+I):NEXT:PRINT #1,T$(5);T$(1);LEN(T$(0))
110 A$="HELLO WORLD":PRINT #1,LEFT$(A$,4);MID$(A$,7,3);RIGHT$(A$,1);INSTR(A$,"WO")
120 PRINT #1,VAL("12.5X");ASC("A");CHR$(66);STR$(-3);HEX$(255);&H10
130 DEF FNA(X)=X*X+1:X=9:PRINT #1,FNA(3);X
140 PRINT #1,7 MOD 3;7\2;-2^2;5 AND 3;5 OR 3;5 XOR 3;NOT 0;1+2=3;"A">"B"
150 PRINT #1,USING "###.## #,###";2.345;1234
160 ON ERROR GOTO 700
170 PRINT 1/0
180 PRINT #1,"AFTER":ON ERROR GOTO 0
190 REM THE MEMORY FOR TEXTS IS CLEANED UP
200 FOR K=1 TO 60:FOR I=0 TO 5:T$(I)=STRING$(200,48+I):NEXT I,K
210 FOR I=0 TO 5:IF T$(I)<>STRING$(200,48+I) THEN PRINT "BAD"
220 NEXT
230 LONGNAME=1:LONGNAMES=2:SWAP LONGNAME,LONGNAMES:PRINT #1,LONGNAME;LONGNAMES
240 CLOSE:OPEN "A",#2,"OUT.TXT":PRINT #2,"END":CLOSE:END
500 PRINT #1,I;:RETURN
600 DATA 7, TWO WORDS ,"A,B"
610 DATA -8
700 PRINT #1,"ERROR";ERR;"IN";ERL:RESUME NEXT
"####;
    assert_eq!(
        output_of(program, 60),
        [
            " 10  1  10  2  6  1  6  2  2  1  2  2",
            " 1  2  3",
            "MID",
            " 7 TWO WORDS/A,B",
            "-8",
            " 34  10  3",
            "FFFFFB 0",
            "HELLWORD 7",
            " 12.5  65 B-3FF 16",
            " 10  9",
            " 1  3 -4  1  7  6 -1 -1  0",
            "  2.35 1,234",
            "ERROR 11 IN 170",
            "AFTER",
            " 2  1",
            "END",
        ]
    );
}

#[test]
fn numbers_have_nine_digits() {
    let expected: [(&str, f64); 20] = [
        ("1/3", 1.0 / 3.0),
        ("123456.789*9.87654321", 123456.789 * 9.87654321),
        ("1E20/7", 1e20 / 7.0),
        ("1-.999999", 0.000001),
        ("2^.5", 2f64.sqrt()),
        ("SQR(12345)", 12345f64.sqrt()),
        ("PI", std::f64::consts::PI),
        ("SIN(1)", 1f64.sin()),
        ("SIN(-20)", (-20f64).sin()),
        ("COS(3)", 3f64.cos()),
        ("TAN(1)", 1f64.tan()),
        ("ATN(3)", 3f64.atan()),
        ("ATN(-.1)", (-0.1f64).atan()),
        ("EXP(1)", 1f64.exp()),
        ("EXP(-10)", (-10f64).exp()),
        ("LOG(2)", 2f64.ln()),
        ("LOG(1E-9)", 1e-9f64.ln()),
        ("INT(-2.5)", -3.0),
        ("FIX(-2.5)", -2.0),
        ("4294967295", 4294967295.0),
    ];
    let mut program = "5 OPEN \"O\",#1,\"OUT.TXT\"\n".to_string();
    for (i, (text, _)) in expected.iter().enumerate() {
        program += &format!("{} PRINT #1,{text}\n", 10 + i);
    }
    let output = output_of(&program, 30);
    assert_eq!(output.len(), expected.len());
    for (line, (text, value)) in output.iter().zip(expected) {
        let number: f64 = line.replace(' ', "").parse().unwrap();
        // The last of nine digits may differ, 1-.999999 and 20 lose some of them.
        assert!((number - value).abs() <= value.abs() * 1e-8 + 3e-9, "{text}: {number}, {value}");
    }
}

#[test]
fn errors_are_named() {
    let mut emu = basic();
    for (line, message) in [
        ("PRINT 1/0", "?DIVISION BY ZERO ERROR"),
        ("PRNT 1", "?SYNTAX ERROR"),
        ("A=\"X\"", "?TYPE MISMATCH ERROR"),
        ("GOTO 99", "?NO SUCH LINE ERROR"),
        ("PRINT 1E30*1E30", "?OVERFLOW ERROR"),
        ("PRINT SQR(-1)", "?BAD VALUE ERROR"),
        ("PRINT A(11)", "?BAD SUBSCRIPT ERROR"),
        ("DIM Z(9999)", "?OUT OF MEMORY ERROR"),
        ("PRINT #1", "?FILE NOT OPEN ERROR"),
        ("LOAD \"NOTHING\"", "ERROR: NOT FOUND"),
    ] {
        assert_eq!(direct(&mut emu, line), [message], "{line}");
    }
    assert_eq!(direct(&mut emu, "PRINT 6*7"), [" 42"]);
}

#[test]
fn break_stops_a_program_and_cont_goes_on() {
    let mut emu = basic();
    type_line(&mut emu, "10 PRINT \"START\"");
    type_line(&mut emu, "20 A=A+1:GOTO 20");
    type_line(&mut emu, "CLS");
    type_line(&mut emu, "RUN");
    wait_for(&mut emu, "START", 5);
    run_cycles(&mut emu, SECOND);
    press(&mut emu, "Pause", "Pause");
    wait_for(&mut emu, "BREAK IN 20", 5);
    assert_eq!(direct(&mut emu, "PRINT A>20"), ["-1"]);
    type_line(&mut emu, "CONT");
    run_cycles(&mut emu, SECOND);
    press(&mut emu, "Pause", "Pause");
    wait_for(&mut emu, "BREAK IN 20", 5);
}

/// Colour of a point of the 256*192 picture.
fn point(emu: &Emulator, x: usize, y: usize) -> u8 {
    vdp(emu).frame().unwrap().pixels[(y + 24) * 320 + x + 32]
}

#[test]
fn programs_can_draw() {
    let program = r##"10 SCREEN 1,2:COLOR 15,1,4
20 PSET (3,3),9
30 LINE (20,10)-(60,50),7
40 LINE (80,10)-(119,50),10,B
50 CIRCLE (200,60),40,11:PAINT (200,60),6
60 DRAW "BM16,100C2R40D20L40U20":PAINT (30,110),3,2
70 LINE (128,120)-(199,150),12,BF:LINE (140,130)-(150,140),1,BF
80 GPRINT (0,176),"I",15
90 SPRITE$(0)=STRING$(32,255):PUT SPRITE 0,(220,150),8,0
100 LINE (0,60)-(100,60),5:PRESET (50,60)
110 IF POINT(100,30)=1 AND POINT(80,10)=10 THEN PSET (250,5),2
120 PAUSE
"##;
    let mut emu = boot_with(&[("T.BAS", program)]);
    type_line(&mut emu, "BASIC T");
    wait_until(&mut emu, 25, "last point", |emu| point(emu, 250, 5) == 2);
    for (x, y, colour) in [
        (3, 3, 9),
        (4, 3, 1),
        (40, 30, 7),
        (100, 10, 10),
        (100, 30, 1),
        (119, 50, 10),
        (200, 60, 6),
        (200, 25, 6),
        (240, 90, 1),
        (30, 110, 3),
        (30, 100, 2),
        (30, 125, 1),
        (130, 122, 12),
        (145, 135, 1),
        (225, 155, 8),
        (49, 60, 5),
        (50, 60, 1),
        (0, 0, 1),
    ] {
        assert_eq!(point(&emu, x, y), colour, "point {x},{y}");
    }
    let frame = vdp(&emu).frame().unwrap();
    assert_eq!(frame.pixels[0], 4);
    assert_eq!(frame.fast_accesses, 0);
    // The picture stays until a key is pressed.
    press(&mut emu, "Space", " ");
    run_cycles(&mut emu, SECOND);
    assert!(vdp_display_on(&emu));
    press(&mut emu, "Space", " ");
    wait_until(&mut emu, 5, "prompt", at_prompt);
    assert!(!vdp_display_on(&emu));
}

/// Pitch and loudness of a voice of the sound chip.
fn voice(emu: &Emulator, n: usize) -> (u16, u8) {
    let r = get_ay_state(emu).unwrap().registers;
    (u16::from_be_bytes([r[2 * n + 1], r[2 * n]]), r[8 + n])
}

#[test]
fn programs_can_play_music() {
    let program = r##"10 PLAY "S0V12T60O4L2A","T60O3S0V9C1"
20 PRINT "GOES ON";PLAY(0)
30 PLAY:PRINT "SILENT";PLAY(0)
40 SOUND 1000,60,7,3:NOISE 9,60,5,1
50 PLAY
"##;
    let mut emu = boot_with(&[("T.BAS", program)]);
    type_line(&mut emu, "BASIC T");
    wait_for(&mut emu, "GOES ON-1", 15);
    // 62500 / 440 and 62500 / 130.8
    assert_eq!((voice(&emu, 0), voice(&emu, 1)), ((142, 12), (478, 9)));
    run_cycles(&mut emu, 3 * SECOND);
    assert_eq!((voice(&emu, 0).1, voice(&emu, 1)), (0, (478, 9)));
    wait_for(&mut emu, "SILENT 0", 5);
    run_cycles(&mut emu, SECOND / 2);
    assert_eq!((voice(&emu, 0).1, voice(&emu, 1).1, voice(&emu, 2)), (5, 0, (63, 7)));
    let r = get_ay_state(&emu).unwrap().registers;
    assert_eq!((r[6], r[7] & 0x3F), (9, 0b110_001));
    wait_until(&mut emu, 10, "prompt", at_prompt);
    assert_eq!([0, 1, 2].map(|n| voice(&emu, n).1), [0, 0, 0]);
}

fn speaks(emu: &Emulator) -> bool {
    get_speech_state(emu).is_some_and(|s| s.speaking)
}

/// Loudest sample of the speech chip while the machine runs.
fn loudest(emu: &mut Emulator, seconds: u64) -> f32 {
    speech_drain_audio(emu);
    let mut peak = 0f32;
    for _ in 0..seconds * 20 {
        run_cycles(emu, SECOND / 20);
        peak = speech_drain_audio(emu).iter().fold(peak, |p, s| p.max(s.abs()));
    }
    peak
}

#[test]
fn taskdos_and_basic_can_speak() {
    let mut emu = boot_with(&[(
        "T.BAS",
        "10 SAY \"HELLO WORLD\":PRINT \"GOES ON\";SAY(0)\n20 SAY:PRINT \"SILENT\";SAY(0)\n30 SAY 27,7,45,53\n",
    )]);
    let config = get_speech_config(&emu);
    assert_eq!((config.enabled, config.cts_enabled, config.base_addr), (true, true, 0xFF50));
    assert!(loudest(&mut emu, 1) < 0.01);
    assert!(command(&mut emu, "SAY GOOD MORNING", 5).is_empty());
    assert!(loudest(&mut emu, 2) > 0.1);
    wait_until(&mut emu, 5, "silence", |emu| !speaks(emu));

    type_line(&mut emu, "BASIC T");
    wait_for(&mut emu, "GOES ON-1", 15);
    assert!(loudest(&mut emu, 1) > 0.1);
    wait_for(&mut emu, "SILENT 0", 10);
    wait_until(&mut emu, 10, "last sound", |emu| {
        get_speech_state(emu).unwrap().last_allophone == 53
    });

    set_speech_config(&mut emu, SpeechConfig { enabled: false, ..config });
    wait_until(&mut emu, 10, "prompt", at_prompt);
    assert_eq!(command(&mut emu, "SAY HELLO", 5), ["ERROR: NO SPEECH CHIP"]);
}

#[test]
fn the_editor_runs_a_program_and_shows_the_bad_line() {
    let program = "10 PRINT \"FROM THE EDITOR\"\n20 FOR I=1 TO 2\n30 NEXT\n120 PRINT 1/0\n";
    let mut emu = boot_with(&[("T.BAS", program), ("A.TXT", "HELLO\n")]);
    type_line(&mut emu, "EDIT T.BAS");
    wait_for(&mut emu, "T.BAS          1:1", 10);
    clear_with(&mut emu, "R");
    wait_for(&mut emu, "PRESS A KEY", 20);
    assert_eq!(
        lines(&emu),
        ["FROM THE EDITOR", "?DIVISION BY ZERO ERROR IN 120", "PRESS A KEY"]
    );
    press(&mut emu, "Space", " ");
    wait_for(&mut emu, "T.BAS          4:1", 5);
    // A change is saved before the program runs again.
    clear_with(&mut emu, "L");
    clear_with(&mut emu, "R");
    wait_for(&mut emu, "PRESS A KEY", 20);
    assert_eq!(lines(&emu), ["FROM THE EDITOR", "PRESS A KEY"]);
    press(&mut emu, "Space", " ");
    clear_with(&mut emu, "Q");
    wait_until(&mut emu, 5, "prompt", at_prompt);
    assert!(text(&emu, 3, "T.BAS").ends_with("30 NEXT\n"));

    type_line(&mut emu, "EDIT A.TXT");
    wait_for(&mut emu, "A.TXT          1:1", 10);
    clear_with(&mut emu, "R");
    wait_for(&mut emu, "NO .BAS FILE", 5);
}

#[test]
fn mc_runs_basic_programs() {
    let mut emu = boot_with(&[("T.BAS", "10 PRINT \"FROM MC\"\n")]);
    type_line(&mut emu, "MC");
    wait_for(&mut emu, "3:T.BAS", 20);
    press(&mut emu, "Enter", "Enter");
    wait_for(&mut emu, "FROM MC", 20);
    wait_for(&mut emu, "PRESS A KEY", 5);
}

/// Start the example programs, let them run and stop them. None of them may
/// find an error or be too fast for the video chip.
fn examples_run(examples: &[(&str, u64, &[&str])]) {
    let mut emu = boot();
    command(&mut emu, "3:", 5);
    for (name, seconds, answers) in examples {
        type_line(&mut emu, "CLS");
        type_line(&mut emu, &format!("BASIC {name}"));
        run_cycles(&mut emu, 8 * SECOND);
        for answer in *answers {
            type_line(&mut emu, answer);
            run_cycles(&mut emu, 2 * SECOND);
        }
        run_cycles(&mut emu, seconds * SECOND);
        if vdp_display_on(&emu) {
            assert_eq!(vdp(&emu).frame().unwrap().fast_accesses, 0, "{name}");
        }
        for _ in 0..3 {
            if !at_prompt(&emu) {
                press(&mut emu, "Pause", "Pause");
                run_cycles(&mut emu, SECOND);
            }
        }
        wait_until(&mut emu, 10, name, at_prompt);
        assert!(!screen(&emu).contains("ERROR"), "{name}:\n{}", screen(&emu));
    }
}

#[test]
fn the_text_examples_run() {
    examples_run(&[
        ("HELLO", 1, &["EVE"]),
        ("GUESS", 1, &["50"]),
        ("TALK", 1, &["HELLO", ""]),
        ("PHONE", 1, &["A", "EVE", "123", "L"]),
        ("SIEVE", 1, &["100"]),
        ("MUSIC", 8, &[]),
        ("SOUNDS", 1, &["1", "6"]),
    ]);
}

#[test]
fn the_pictures_run() {
    examples_run(&[
        ("PIANO", 3, &["G"]),
        ("CURVES", 5, &[]),
        ("HAT", 5, &[]),
        ("MAZE", 10, &[]),
    ]);
}

#[test]
fn the_moving_examples_run() {
    examples_run(&[("CLOCK", 5, &[" "]), ("DEMO", 15, &[]), ("CATCH", 10, &[])]);
}

/// The assembler of TaskDOS makes the same program from the sources of BASIC,
/// which fit on two disks without their comments.
#[test]
fn asm_assembles_basic() {
    let sources = [
        ("BASIC.ASM", include_str!("../taskdos/basic.asm")),
        ("BMATH.ASM", include_str!("../taskdos/bmath.asm")),
        ("BTEXT.ASM", include_str!("../taskdos/btext.asm")),
        ("BGRAPH.ASM", include_str!("../taskdos/bgraph.asm")),
        ("BSOUND.ASM", include_str!("../taskdos/bsound.asm")),
    ]
    .map(|(name, text)| {
        let code = |l: &str| l.split(" ;").next().unwrap().trim_end().to_string();
        let lines = text.lines().filter(|l| !l.starts_with(';')).map(code);
        (name, lines.filter(|l| !l.is_empty()).collect::<Vec<_>>().join("\n") + "\n")
    });
    let files = sources.each_ref().map(|(name, text)| (*name, text.as_str()));
    let mut emu = boot_with(&files[1..]);
    // The program needs some room beside its source.
    disk_insert(&mut emu, 2, "main.dsk".into(), &disk_with(&files[..1])).unwrap();
    let expected = file(&emu, 0, "BASIC.CMD").unwrap();
    let output = command(&mut emu, "ASM 2:BASIC", 400);
    assert_eq!(output.len(), 1, "{output:?}");
    assert!(output[0].starts_with(&format!("{} BYTES, ", expected.len())), "{output:?}");
    assert_eq!(file(&emu, 2, "BASIC.CMD").unwrap(), expected);
}
