use m6809_core::{CpuVariant, Emulator, Flags};

fn run_mc6809(program: &[u8]) -> Emulator {
    let mut emu = Emulator::new();
    emu.set_variant(CpuVariant::Mc6809);
    emu.load_and_reset(0x0100, program, 0x0100).unwrap();
    emu
}

#[test]
fn page2_fallthrough_clra() {
    // MAME #6797: $10 $4F on real 6809 executes CLRA
    let mut emu = run_mc6809(&[0x10, 0x4F]);
    emu.cpu.b = 0xFF;
    let step = emu.step();
    assert_eq!(step.mnemonic, "CLRA");
    assert_eq!(emu.cpu.a, 0x00);
    assert_eq!(emu.cpu.b, 0xFF);
    assert!(emu.cpu.cc.contains(Flags::Z));
}

#[test]
fn opcode_01_is_neg_direct() {
    let mut emu = run_mc6809(&[0x01, 0x42]);
    emu.memory.write8(0x0042, 0x05);
    let step = emu.step();
    assert_eq!(step.mnemonic, "NEG");
    assert_eq!(emu.memory.read8(0x0042), 0xFB);
    assert!(step.trap.is_none());
}

#[test]
fn opcode_14_enters_hcf_mode() {
    let mut emu = run_mc6809(&[0x14]);
    let step = emu.step();
    assert_eq!(step.mnemonic, "HCF");
    assert!(emu.cpu.free_run);
    let step2 = emu.step();
    assert_eq!(step2.mnemonic, "HCF");
    assert_eq!(emu.cpu.pc, 0x0101);
}

#[test]
fn opcode_1b_is_nop() {
    let mut emu = run_mc6809(&[0x1B, 0x12]);
    let step = emu.step();
    assert_eq!(step.mnemonic, "NOP");
    assert_eq!(emu.cpu.pc, 0x0101);
}

#[test]
fn xdec_sets_carry_from_lsb() {
    let mut emu = run_mc6809(&[0x86, 0x03, 0x4B]);
    emu.step();
    emu.step();
    assert_eq!(emu.cpu.a, 0x02);
    assert!(emu.cpu.cc.contains(Flags::C));
}

#[test]
fn mul_z_flag_from_d_register() {
    //  *  =  — Z from full D register ( non-zero)
    let mut emu = run_mc6809(&[0x86, 0x10, 0xC6, 0x10, 0x3D]);
    emu.step();
    emu.step();
    emu.step();
    assert_eq!(emu.cpu.a, 0x01);
    assert_eq!(emu.cpu.b, 0x00);
    assert!(!emu.cpu.cc.contains(Flags::Z));
}

#[test]
fn hd6309_still_traps_illegal_page1() {
    // $87 is the 6809's undocumented "STA #"; the 6309 has no such opcode.
    let mut emu = Emulator::new();
    emu.set_variant(CpuVariant::Hd6309);
    emu.load_and_reset(0x0100, &[0x87], 0x0100).unwrap();
    let step = emu.step();
    assert_eq!(step.trap, Some(m6809_core::types::Trap::IllegalOpcode));
    assert_ne!(emu.cpu.mode_reg & 0x40, 0);
}

#[test]
fn hd6309_opcode_01_is_oim_not_the_6809_neg_alias() {
    // OIM #$0F,<$42 on the 6309; NEG <$42 alias on the 6809.
    let mut emu = Emulator::new();
    emu.set_variant(CpuVariant::Hd6309);
    emu.load_and_reset(0x0100, &[0x01, 0x0F, 0x42], 0x0100).unwrap();
    emu.memory.write8(0x0042, 0x50);
    let step = emu.step();
    assert_eq!(step.mnemonic, "OIM");
    assert!(step.trap.is_none());
    assert_eq!(emu.memory.read8(0x0042), 0x5F);
    assert_eq!(emu.cpu.pc, 0x0103);
}

#[test]
fn xnc_neg_when_carry_clear() {
    let mut emu = run_mc6809(&[0x86, 0x05, 0x42]);
    emu.cpu.cc.remove(Flags::C);
    emu.step();
    emu.step();
    assert_eq!(emu.cpu.a, 0xFB);
    assert!(emu.cpu.cc.contains(Flags::C));
}

#[test]
fn xnc_com_when_carry_set() {
    let mut emu = run_mc6809(&[0x86, 0x05, 0x1A, 0x01, 0x42]);
    emu.step();
    emu.step();
    emu.step();
    assert_eq!(emu.cpu.a, 0xFA);
    assert!(emu.cpu.cc.contains(Flags::C));
}

#[test]
fn xclr_preserves_carry() {
    let mut emu = run_mc6809(&[0x86, 0x55, 0x1A, 0x01, 0x4E]);
    emu.step();
    emu.step();
    emu.step();
    assert_eq!(emu.cpu.a, 0x00);
    assert!(emu.cpu.cc.contains(Flags::C));
    assert!(emu.cpu.cc.contains(Flags::Z));
}

#[test]
fn opcode_cd_enters_hcf_mode() {
    let mut emu = run_mc6809(&[0xCD]);
    let step = emu.step();
    assert_eq!(step.mnemonic, "HCF");
    assert!(emu.cpu.free_run);
}

#[test]
fn page3_fallthrough_clrb() {
    let mut emu = run_mc6809(&[0x11, 0x5F]);
    emu.cpu.b = 0x42;
    let step = emu.step();
    assert_eq!(step.mnemonic, "CLRB");
    assert_eq!(emu.cpu.b, 0x00);
}

#[test]
fn xandcc_extra_cycle() {
    let mut emu = run_mc6809(&[0x38, 0xFE]);
    let step = emu.step();
    assert_eq!(step.mnemonic, "XANDCC");
    assert_eq!(step.cycles, 4);
    assert!(!emu.cpu.cc.contains(Flags::C));
}

#[test]
fn com_clears_overflow_flag() {
    let mut emu = run_mc6809(&[0x86, 0x55, 0x43]);
    emu.cpu.cc.insert(Flags::V);
    emu.step();
    emu.step();
    assert!(!emu.cpu.cc.contains(Flags::V));
    assert!(emu.cpu.cc.contains(Flags::C));
}

#[test]
fn x18_manipulates_cc() {
    // (byte after the opcode, CC before, CC after)
    for (mask, before, after) in [
        (0xFF, 0x01, 0x02), // C -> V
        (0xFF, 0x04, 0x0A), // Z -> N and V
        (0xFB, 0x04, 0x00), // Z masked off: not in V either
        (0x00, 0xFF, 0x00),
        (0xFF, 0xFF, 0xFE),
    ] {
        let mut emu = run_mc6809(&[0x18, mask]);
        emu.cpu.cc = Flags::from_bits_retain(before);
        let step = emu.step();
        assert_eq!(step.mnemonic, "X18");
        assert_eq!(emu.cpu.cc.bits(), after, "mask {mask:02X}, CC {before:02X}");
        // The mask is only looked at; it is the next opcode.
        assert_eq!((emu.cpu.pc, step.cycles, step.bytes.len()), (0x0101, 3, 1));
    }
}

#[test]
fn xres_vectors_through_reset() {
    let mut emu = run_mc6809(&[0x3E]);
    emu.cpu.s = 0x0200;
    emu.cpu.pc = 0x0100;
    emu.memory.write16(0xFFFE, 0xC000);
    let step = emu.step();
    assert_eq!(step.mnemonic, "XRES");
    assert_eq!(emu.cpu.pc, 0xC000);
}

#[test]
fn xswi2_vectors_to_fff4() {
    let mut emu = run_mc6809(&[0x10, 0x3E]);
    emu.cpu.s = 0x0200;
    emu.memory.write16(0xFFF4, 0xD000);
    let step = emu.step();
    assert_eq!(step.mnemonic, "XSWI2");
    assert_eq!(emu.cpu.pc, 0xD000);
}

#[test]
fn xfirq_vectors_to_fff6() {
    let mut emu = run_mc6809(&[0x11, 0x3E]);
    emu.cpu.s = 0x0200;
    emu.memory.write16(0xFFF6, 0xE000);
    let step = emu.step();
    assert_eq!(step.mnemonic, "XFIRQ");
    assert_eq!(emu.cpu.pc, 0xE000);
}

#[test]
fn xst8_imm_sets_flags_without_store() {
    let mut emu = run_mc6809(&[0x86, 0x55, 0x87, 0x00]);
    emu.step();
    let step = emu.step();
    assert_eq!(step.mnemonic, "XST");
    assert_eq!(emu.cpu.a, 0x55);
    assert!(!emu.cpu.cc.contains(Flags::Z));
    assert!(!emu.cpu.cc.contains(Flags::V));
}

#[test]
fn xadd_imm_updates_flags_not_register() {
    let mut emu = run_mc6809(&[0xCC, 0x10, 0x00, 0x10, 0xC3, 0x00, 0x01]);
    emu.step();
    let step = emu.step();
    assert_eq!(step.mnemonic, "XADD");
    assert_eq!(emu.cpu.a, 0x10);
    assert_eq!(emu.cpu.b, 0x00);
    assert!(!emu.cpu.cc.contains(Flags::C));
}

#[test]
fn tfr_x_to_b_copies_low_byte() {
    let mut emu = run_mc6809(&[0x1F, 0x19]);
    emu.cpu.x = 0xABCD;
    emu.cpu.b = 0x00;
    emu.step();
    assert_eq!(emu.cpu.b, 0xCD);
    assert_eq!(emu.cpu.x, 0xABCD);
}

#[test]
fn tfr_b_to_y_fills_high_byte_with_ones() {
    let mut emu = run_mc6809(&[0x1F, 0x92]);
    emu.cpu.b = 0x42;
    emu.cpu.y = 0x0000;
    emu.step();
    assert_eq!(emu.cpu.y, 0xFF42);
}

#[test]
fn tfr_cc_to_y_duplicates_cc_byte() {
    let mut emu = run_mc6809(&[0x1F, 0xA2]);
    emu.cpu.cc = Flags::from_bits_truncate(0x50);
    emu.cpu.y = 0;
    emu.step();
    assert_eq!(emu.cpu.y, 0x5050);
}

#[test]
fn tfr_dp_to_y_duplicates_dp_byte() {
    let mut emu = run_mc6809(&[0x1F, 0xB2]);
    emu.cpu.dp = 0x42;
    emu.cpu.y = 0;
    emu.step();
    assert_eq!(emu.cpu.y, 0x4242);
}

#[test]
fn tfr_to_s_enables_nmi() {
    let mut emu = run_mc6809(&[0x1F, 0x14]); // TFR X,S
    emu.cpu.x = 0x0200;
    emu.memory.write16(0xFFFC, 0x0300);
    emu.step();
    assert!(emu.cpu.lds_encountered);
    emu.trigger_nmi();
    let step = emu.step();
    assert_eq!(step.mnemonic, "NMI");
    assert_eq!(emu.cpu.pc, 0x0300);
}

#[test]
fn exg_to_s_enables_nmi() {
    let mut emu = run_mc6809(&[0x1E, 0x14]); // EXG X,S
    emu.cpu.x = 0x0200;
    emu.memory.write16(0xFFFC, 0x0300);
    emu.step();
    assert!(emu.cpu.lds_encountered);
    assert_eq!(emu.cpu.s, 0x0200);
    emu.trigger_nmi();
    let step = emu.step();
    assert_eq!(step.mnemonic, "NMI");
    assert_eq!(emu.cpu.pc, 0x0300);
}

#[test]
fn tfr_undefined_reg7_to_y_is_ffff() {
    let mut emu = run_mc6809(&[0x1F, 0x72]);
    emu.cpu.y = 0x0000;
    emu.step();
    assert_eq!(emu.cpu.y, 0xFFFF);
}

#[test]
fn nmi_ignored_until_first_lds() {
    let mut emu = run_mc6809(&[0x12]);
    emu.memory.write16(0xFFFC, 0x0300);
    emu.trigger_nmi();
    let step = emu.step();
    assert_eq!(step.mnemonic, "NOP");
    assert_eq!(emu.cpu.pc, 0x0101);
    assert!(!emu.cpu.lds_encountered);

    let mut emu2 = run_mc6809(&[0x10, 0xCE, 0x01, 0xFF]);
    emu2.memory.write16(0xFFFC, 0x0300);
    emu2.step();
    assert!(emu2.cpu.lds_encountered);
    emu2.trigger_nmi();
    let step = emu2.step();
    assert_eq!(step.mnemonic, "NMI");
    assert_eq!(emu2.cpu.pc, 0x0300);
}

fn nzvc(emu: &Emulator) -> u8 {
    emu.cpu.cc.bits() & 0x0F
}

#[test]
fn store_immediate_flags_follow_the_previous_instruction() {
    const N: u8 = 0x08;
    const Z: u8 = 0x04;
    const V: u8 = 0x02;
    // (previous instruction, A, B, X, expected N/Z/V after STA #)
    let cases: &[(&[u8], u8, u8, u16, u8)] = &[
        (&[0x12], 0x00, 0x00, 0, N),             // NOP: always N
        (&[0xC6, 0x00], 0x00, 0x00, 0, N),       // LDB: B plays no part
        (&[0x86, 0x00], 0x11, 0x00, 0, Z),       // LDA: N/Z of A
        (&[0x86, 0x80], 0x11, 0x00, 0, N),
        (&[0xCC, 0x01, 0x00], 0x00, 0x00, 0, 0), // LDD: A only
        (&[0x81, 0x55], 0x80, 0x00, 0, Z),       // CMPA, BITA: always Z
        (&[0x85, 0x55], 0x80, 0x00, 0, Z),
        (&[0x8A, 0x00], 0xFF, 0x00, 0, Z),       // ORA: N/Z of the complement of A
        (&[0x84, 0x7F], 0x7F, 0x00, 0, N),
        (&[0x4D], 0x01, 0x00, 0, Z),             // TSTA: N/Z/V of A - 1
        (&[0x4D], 0x80, 0x00, 0, V),
        (&[0x4D], 0x00, 0x00, 0, N),
        (&[0xC3, 0x01, 0x00], 0x00, 0x00, 0, Z), // ADDD: A - 1
        (&[0x1D], 0x55, 0x01, 0, Z),             // SEX: B - 1
        (&[0x8C, 0x00, 0x00], 0x00, 0x00, 0x8012, V), // CMPX: high byte - 1
        (&[0x10, 0x83, 0x00, 0x00], 0x01, 0x23, 0, Z), // CMPD (SUBD would use A, too)
        (&[0x10, 0x83, 0x01, 0x00], 0x01, 0x23, 0, N), // ... but the result counts
        (&[0x30, 0x84], 0x00, 0x00, 0x0100, Z),  // LEAX: (high | low) - 1
        (&[0x30, 0x84], 0x00, 0x00, 0x8000, V),
        (&[0x30, 0x84], 0x00, 0x00, 0x1234, 0),
        (&[0x10, 0x4D], 0x01, 0x00, 0, Z),       // prefixed page-1 opcode: like TSTA
    ];
    for &(previous, a, b, x, expected) in cases {
        for carry in [0u8, 1] {
            let mut program = previous.to_vec();
            program.extend([0x87, 0x5A]); // STA #$5A
            let mut emu = run_mc6809(&program);
            (emu.cpu.a, emu.cpu.b, emu.cpu.x) = (a, b, x);
            emu.step();
            emu.cpu.cc = Flags::from_bits_retain((emu.cpu.cc.bits() & 0xF0) | carry);
            let step = emu.step();
            assert_eq!((step.mnemonic.as_str(), step.cycles), ("XST", 2));
            assert_eq!(nzvc(&emu), expected | carry, "after {previous:02X?}, A={a:02X}");
        }
        // With a prefix the previous instruction does not matter.
        let mut program = previous.to_vec();
        program.extend([0x10, 0xC7, 0x5A]);
        let mut emu = run_mc6809(&program);
        (emu.cpu.a, emu.cpu.b, emu.cpu.x) = (a, b, x);
        emu.step();
        emu.cpu.cc = Flags::from_bits_retain(0x07);
        assert_eq!(emu.step().cycles, 3);
        assert_eq!(nzvc(&emu), N | 0x01, "$10C7 after {previous:02X?}");
    }
}

#[test]
fn store16_immediate_patches_its_second_operand_byte() {
    let cases: [(&[u8], u16, u32); 6] = [
        (&[0x8F], 0xAB12, 3),       // STX #
        (&[0xCF], 0xAB34, 3),       // STU #
        (&[0x10, 0x8F], 0xAB56, 4), // STY #
        (&[0x10, 0xCF], 0xAB78, 4), // STS #
        (&[0x11, 0x8F], 0xAB12, 4), // STX #
        (&[0x11, 0xCF], 0xAB34, 4), // STU #
    ];
    for (opcode, value, cycles) in cases {
        let mut program = opcode.to_vec();
        program.extend([0xEE, 0xDD, 0x12, 0x12]);
        let mut emu = run_mc6809(&program);
        (emu.cpu.x, emu.cpu.u) = (0xAB12, 0xAB34);
        (emu.cpu.y, emu.cpu.s) = (0xAB56, 0xAB78);
        let step = emu.step();
        let operand = 0x0100 + opcode.len() as u16;
        assert_eq!(emu.cpu.pc, operand + 2, "{opcode:02X?} is opcode + 2 bytes");
        assert_eq!(step.bytes.len(), opcode.len() + 2);
        assert_eq!(step.cycles, cycles);
        assert_eq!(emu.memory.read8(operand), 0xEE, "first operand byte is kept");
        assert_eq!(emu.memory.read8(operand + 1), value as u8, "{opcode:02X?}");
        assert_eq!(emu.memory.read8(operand + 2), 0x12, "nothing after it changes");
    }
    // CMPA leaves Z behind, but a register low byte other than 0 clears it.
    for (x, flags) in [(0x1200, 0x04), (0x1201, 0x00)] {
        let mut emu = run_mc6809(&[0x81, 0x00, 0x8F, 0x00, 0x00]);
        emu.cpu.x = x;
        emu.step();
        emu.step();
        assert_eq!(nzvc(&emu), flags, "STX # with X={x:04X}");
    }
}

#[test]
fn opcode_108d_is_a_short_bsr() {
    let mut emu = run_mc6809(&[0x10, 0x8D, 0x10, 0x00]);
    emu.cpu.s = 0x0200;
    let step = emu.step();
    assert_eq!((step.mnemonic.as_str(), step.cycles), ("BSR", 8));
    assert_eq!(emu.cpu.pc, 0x0113);
    assert_eq!(emu.memory.read16(emu.cpu.s), 0x0103, "one offset byte");
}

#[test]
fn xres_does_not_set_e() {
    for cc in [0x00u8, 0x50, 0x80] {
        let mut emu = run_mc6809(&[0x3E]);
        emu.cpu.s = 0x0200;
        emu.cpu.cc = Flags::from_bits_retain(cc);
        emu.memory.write16(0xFFFE, 0xC000);
        let step = emu.step();
        assert_eq!(step.cycles, 19);
        assert_eq!(emu.cpu.s, 0x0200 - 12, "still the entire state");
        assert_eq!(emu.memory.read8(emu.cpu.s), cc, "stacked CC");
        assert_eq!(emu.cpu.cc.bits(), cc);
    }
}

#[test]
fn undocumented_opcodes_with_prefix_cost_one_more_cycle() {
    let cases: [(&[u8], u32); 12] = [
        (&[0x10, 0x3E], 20),
        (&[0x11, 0x3E], 20),
        (&[0x10, 0x87, 0x00], 3),
        (&[0x11, 0xC7, 0x00], 3),
        (&[0x10, 0xC3, 0x00, 0x01], 5),
        (&[0x10, 0xD3, 0x00], 7),
        (&[0x10, 0xE3, 0x84], 7),
        (&[0x10, 0xF3, 0x20, 0x00], 8),
        (&[0x11, 0xC3, 0x00, 0x01], 5),
        (&[0x11, 0xD3, 0x00], 7),
        (&[0x11, 0xE3, 0x84], 7),
        (&[0x11, 0xF3, 0x20, 0x00], 8),
    ];
    for (program, cycles) in cases {
        let mut emu = run_mc6809(program);
        emu.cpu.s = 0x0200;
        assert_eq!(emu.step().cycles, cycles, "{program:02X?}");
    }
}

#[test]
fn xaddu_adds_to_u_with_the_high_byte_forced_to_ff() {
    let mut emu = run_mc6809(&[0x11, 0xC3, 0x00, 0x01]);
    emu.cpu.u = 0x12FF; // counts as $FFFF
    emu.step();
    assert_eq!(nzvc(&emu), 0x05, "Z and C");
    assert_eq!(emu.cpu.u, 0x12FF, "U itself is unchanged");
}

#[test]
fn undefined_indexed_postbytes() {
    // LDB with every register: (postbyte, extra bytes, address read, cycles)
    for reg in 0..4u8 {
        let r = reg << 5;
        let base = 0x2000 + 0x100 * u16::from(reg);
        let cases = [
            (0x87 | r, base + 0x0F, 5, 2),
            (0x8A | r, 0x01FF, 8, 2),
            (0x8E | r, 0xFFFF, 9, 2),
            (0x8F | r, 0x3344, 6, 4),
        ];
        for (postbyte, addr, cycles, length) in cases {
            for indirect in [false, true] {
                let postbyte = postbyte | if indirect { 0x10 } else { 0 };
                let mut emu = run_mc6809(&[0xE6, postbyte, 0x33, 0x44]);
                (emu.cpu.x, emu.cpu.y, emu.cpu.u, emu.cpu.s) = (0x2000, 0x2100, 0x2200, 0x2300);
                emu.cpu.a = 0x0F;
                if indirect {
                    emu.memory.write16(addr, 0x4000);
                    emu.memory.write8(0x4000, 0x77);
                } else {
                    emu.memory.write8(addr, 0x77);
                }
                let step = emu.step();
                assert_eq!(emu.cpu.b, 0x77, "postbyte {postbyte:02X}");
                assert_eq!(step.cycles, cycles + 3 * u32::from(indirect), "{postbyte:02X}");
                assert_eq!(emu.cpu.pc, 0x0100 + length, "{postbyte:02X}");
                let a = if postbyte & 0x0F == 0x0A { 0x0F & 0x33 } else { 0x0F };
                assert_eq!(emu.cpu.a, a, "A after {postbyte:02X}");
            }
        }
    }
}
