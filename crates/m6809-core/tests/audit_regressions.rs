//! Regression tests for the MC6809 core findings of the emulation audit
//! (MC6809 datasheet, MAME m6809, XRoar).

use std::cell::Cell;

use m6809_core::{
    CpuVariant, Emulator, Flags, IoRegisterView, IoWriteResult, MemoryIo, Trap,
};

fn emu_at(prog: &[u8]) -> Emulator {
    let mut emu = Emulator::new();
    emu.load_and_reset(0x0100, prog, 0x0100).unwrap();
    emu.cpu.s = 0x1000;
    emu.cpu.lds_encountered = true;
    emu
}

fn cycles(prog: &[u8], setup: impl FnOnce(&mut Emulator)) -> u32 {
    let mut emu = emu_at(prog);
    setup(&mut emu);
    emu.step().cycles
}

/// Minimal device: `$E000` status read acknowledges the interrupt (like a PIA
/// data-register read), `$E001` write raises it; counts bus reads of `$E002`.
#[derive(Debug, Default)]
struct IrqDevice {
    asserted: Cell<bool>,
    reads_e002: Cell<u32>,
    firq: bool,
}

impl MemoryIo for IrqDevice {
    fn kind_id(&self) -> &str {
        "irq-test"
    }
    fn read(&self, addr: u16, _ram: &[u8; 0x10000]) -> Option<u8> {
        match addr {
            0xE000 => {
                let v = u8::from(self.asserted.get());
                self.asserted.set(false);
                Some(v)
            }
            0xE002 => {
                self.reads_e002.set(self.reads_e002.get() + 1);
                Some(0x55)
            }
            _ => None,
        }
    }
    fn peek(&self, addr: u16, _ram: &[u8; 0x10000]) -> Option<u8> {
        match addr {
            0xE000 => Some(u8::from(self.asserted.get())),
            0xE002 => Some(0x55),
            _ => None,
        }
    }
    fn write(&mut self, addr: u16, _value: u8, _ram: &mut [u8; 0x10000]) -> IoWriteResult {
        match addr {
            0xE001 => {
                self.asserted.set(true);
                IoWriteResult::Consumed
            }
            0xE002 => IoWriteResult::Consumed,
            _ => IoWriteResult::PassThrough,
        }
    }
    fn clone_box(&self) -> Box<dyn MemoryIo> {
        Box::new(IrqDevice {
            asserted: Cell::new(self.asserted.get()),
            reads_e002: Cell::new(self.reads_e002.get()),
            firq: self.firq,
        })
    }
    fn snapshot(&self) -> serde_json::Value {
        serde_json::Value::Null
    }
    fn restore(&mut self, _snapshot: &serde_json::Value) {}
    fn io_registers(&self) -> Vec<IoRegisterView> {
        Vec::new()
    }
    fn poll_irq(&mut self) -> bool {
        !self.firq && self.asserted.get()
    }
    fn poll_firq(&mut self) -> bool {
        self.firq && self.asserted.get()
    }
    fn as_any(&self) -> &dyn std::any::Any {
        self
    }
    fn as_any_mut(&mut self) -> &mut dyn std::any::Any {
        self
    }
}

fn device(emu: &Emulator) -> &IrqDevice {
    emu.memory
        .io
        .as_ref()
        .unwrap()
        .as_any()
        .downcast_ref::<IrqDevice>()
        .unwrap()
}

// ── Interrupt entry / masks ──────────────────────────────────────────

#[test]
fn swi2_and_swi3_leave_interrupt_masks_unchanged() {
    for (prog, vector) in [([0x10u8, 0x3F], 0xFFF4u16), ([0x11, 0x3F], 0xFFF2)] {
        let mut emu = emu_at(&prog);
        emu.memory.write16(vector, 0x0300);
        emu.cpu.cc = Flags::empty();
        let step = emu.step();
        assert_eq!(emu.cpu.pc, 0x0300);
        assert_eq!(step.cycles, 20);
        assert!(!emu.cpu.cc.contains(Flags::I));
        assert!(!emu.cpu.cc.contains(Flags::F));
        assert!(emu.cpu.cc.contains(Flags::E));
    }
}

#[test]
fn swi_sets_both_masks_and_only_traps_without_vector() {
    let mut emu = emu_at(&[0x3F]);
    emu.memory.write16(0xFFFA, 0x0300);
    emu.cpu.cc = Flags::empty();
    let step = emu.step();
    assert!(emu.cpu.cc.contains(Flags::I | Flags::F));
    assert!(step.trap.is_none(), "a real SWI handler must not stop a run");

    let mut emu = emu_at(&[0x3F]);
    let step = emu.step();
    assert_eq!(step.trap, Some(Trap::Swi), "SWI through an empty vector stops");
}

#[test]
fn irq_entry_sets_i_but_not_f() {
    let mut emu = emu_at(&[0x12]);
    emu.memory.write16(0xFFF8, 0x0300);
    emu.cpu.cc = Flags::empty();
    emu.trigger_irq();
    let step = emu.step();
    assert_eq!(step.mnemonic, "IRQ");
    assert_eq!(step.cycles, 19);
    assert!(emu.cpu.cc.contains(Flags::I));
    assert!(!emu.cpu.cc.contains(Flags::F), "FIRQ must stay possible inside an IRQ handler");
}

#[test]
fn firq_after_rti_from_irq_stacks_cc_with_e_clear() {
    // IRQ handler $0300: RTI; FIRQ handler $0400: RTI.
    let mut prog = vec![0x1C, 0xAF]; // ANDCC #$AF
    prog.extend(std::iter::repeat_n(0x12, 8));
    let mut emu = emu_at(&prog);
    emu.memory.write8(0x0300, 0x3B);
    emu.memory.write8(0x0400, 0x3B);
    emu.memory.write16(0xFFF8, 0x0300);
    emu.memory.write16(0xFFF6, 0x0400);
    emu.cpu.x = 0x1111;
    emu.step(); // ANDCC
    emu.trigger_irq();
    emu.step(); // IRQ
    emu.step(); // RTI (CC restored with E=1)
    assert!(emu.cpu.cc.contains(Flags::E));
    emu.step(); // NOP
    let (pc, s) = (emu.cpu.pc, emu.cpu.s);
    emu.trigger_firq();
    let entry = emu.step();
    assert_eq!(entry.cycles, 10, "fast FIRQ entry");
    assert_eq!(emu.memory.read8(emu.cpu.s) & 0x80, 0, "stacked CC must have E=0");
    emu.step(); // RTI
    assert_eq!(emu.cpu.pc, pc);
    assert_eq!(emu.cpu.s, s);
    assert_eq!(emu.cpu.x, 0x1111);
}

// ── Level-sensitive hardware interrupt lines ──────────────────────────

fn install_device(emu: &mut Emulator, firq: bool) {
    emu.memory.io = Some(Box::new(IrqDevice {
        firq,
        ..Default::default()
    }));
}

#[test]
fn acknowledged_irq_is_taken_exactly_once() {
    // Main: ANDCC #$EF ; STA $E001 (raise) ; NOP ... Handler: INC $0600 ; LDA $E000 (ack) ; RTI
    let mut prog = vec![0x1C, 0xEF, 0xB7, 0xE0, 0x01];
    prog.extend(std::iter::repeat_n(0x12, 20));
    let mut emu = emu_at(&prog);
    install_device(&mut emu, false);
    for (i, b) in [0x7C, 0x06, 0x00, 0xB6, 0xE0, 0x00, 0x3B].iter().enumerate() {
        emu.memory.write8(0x0300 + i as u16, *b);
    }
    emu.memory.write16(0xFFF8, 0x0300);
    for _ in 0..30 {
        emu.step();
    }
    assert_eq!(emu.memory.read8(0x0600), 1, "one IRQ per device event");
}

#[test]
fn irq_released_while_masked_is_not_taken_later() {
    // STA $E001 (raise, I set) ; LDA $E000 (poll + acknowledge) ; ANDCC #$EF ; NOP ; NOP
    let mut emu = emu_at(&[0xB7, 0xE0, 0x01, 0xB6, 0xE0, 0x00, 0x1C, 0xEF, 0x12, 0x12]);
    install_device(&mut emu, false);
    emu.memory.write16(0xFFF8, 0x0300);
    for _ in 0..5 {
        let step = emu.step();
        assert_ne!(step.mnemonic, "IRQ", "no stale IRQ after the device released the line");
    }
}

#[test]
fn unacknowledged_irq_line_reenters_after_rti() {
    // Handler does not acknowledge: level-sensitive IRQ is taken again after RTI.
    let mut prog = vec![0x1C, 0xEF, 0xB7, 0xE0, 0x01];
    prog.extend(std::iter::repeat_n(0x12, 20));
    let mut emu = emu_at(&prog);
    install_device(&mut emu, false);
    emu.memory.write8(0x0300, 0x3B);
    emu.memory.write16(0xFFF8, 0x0300);
    let irqs = (0..20).filter(|_| emu.step().mnemonic == "IRQ").count();
    assert!(irqs >= 3, "line still asserted → IRQ repeats ({irqs})");
}

#[test]
fn device_firq_line_is_level_sensitive() {
    let mut prog = vec![0x1C, 0xBF, 0xB7, 0xE0, 0x01];
    prog.extend(std::iter::repeat_n(0x12, 20));
    let mut emu = emu_at(&prog);
    install_device(&mut emu, true);
    for (i, b) in [0x7C, 0x06, 0x00, 0xB6, 0xE0, 0x00, 0x3B].iter().enumerate() {
        emu.memory.write8(0x0300 + i as u16, *b);
    }
    emu.memory.write16(0xFFF6, 0x0300);
    for _ in 0..30 {
        emu.step();
    }
    assert_eq!(emu.memory.read8(0x0600), 1);
}

#[test]
fn sync_is_released_by_a_device_line_while_time_runs() {
    // ORCC #$50 ; SYNC ; LDA #$42 — the device raises its line after a while.
    let mut emu = emu_at(&[0x1A, 0x50, 0x13, 0x86, 0x42]);
    install_device(&mut emu, false);
    emu.step();
    emu.step(); // SYNC
    let before = emu.cpu.total_cycles;
    for _ in 0..50 {
        emu.step();
    }
    assert!(emu.cpu.total_cycles >= before + 200, "waiting consumes time");
    assert_eq!(emu.cpu.a, 0);
    emu.memory.write8(0xE001, 0); // raise (masked) IRQ
    emu.step(); // line sampled after this step
    emu.step(); // SYNC released → next instruction
    assert_eq!(emu.cpu.a, 0x42);
    assert_eq!(emu.run(0), 0);
}

#[test]
fn run_keeps_going_while_cpu_waits() {
    let mut emu = emu_at(&[0x13]);
    let consumed = emu.run(1000);
    assert!(consumed >= 1000, "Emulator::run must not stop in SYNC ({consumed})");
}

// ── Cycle counts ─────────────────────────────────────────────────────

#[test]
fn datasheet_cycle_counts() {
    let x = |e: &mut Emulator| e.cpu.x = 0x2000;
    assert_eq!(cycles(&[0x26, 0x05], |e| e.cpu.cc.insert(Flags::Z)), 3, "BNE not taken");
    assert_eq!(cycles(&[0x21, 0x05], |_| {}), 3, "BRN");
    assert_eq!(cycles(&[0x7E, 0x01, 0x00], |_| {}), 4, "JMP ext");
    assert_eq!(cycles(&[0x1D], |_| {}), 2, "SEX");
    assert_eq!(cycles(&[0x13], |e| e.cpu.irq_pending = true), 4, "SYNC with line asserted");
    assert_eq!(cycles(&[0xA6, 0x01], x), 5, "LDA 1,X");
    assert_eq!(cycles(&[0xA6, 0x84], x), 4, "LDA ,X");
    assert_eq!(cycles(&[0xA6, 0x88, 0x10], x), 5, "LDA n8,X");
    assert_eq!(cycles(&[0xA6, 0x89, 0x10, 0x00], x), 8, "LDA n16,X");
    assert_eq!(cycles(&[0xA6, 0x8B], x), 8, "LDA D,X");
    assert_eq!(cycles(&[0xA6, 0x8C, 0x10], |_| {}), 5, "LDA n8,PCR");
    assert_eq!(cycles(&[0xA6, 0x8D, 0x10, 0x00], |_| {}), 9, "LDA n16,PCR");
    assert_eq!(cycles(&[0xA6, 0x94], x), 7, "LDA [,X]");
    assert_eq!(cycles(&[0xA6, 0x99, 0x10, 0x00], x), 11, "LDA [n16,X]");
    assert_eq!(cycles(&[0xA6, 0x9B], x), 11, "LDA [D,X]");
    assert_eq!(cycles(&[0xA6, 0x9F, 0x20, 0x00], |_| {}), 9, "LDA [n16]");
    assert_eq!(cycles(&[0x30, 0x01], |_| {}), 5, "LEAX 1,X");
    assert_eq!(cycles(&[0x10, 0x10, 0x8E, 0x12, 0x34], |_| {}), 5, "LDY # after a repeated prefix");
    assert_eq!(cycles(&[0x10, 0x86, 0x42], |_| {}), 3, "undefined page-2 opcode runs as page 1 + 1");
}

// ── Flags ────────────────────────────────────────────────────────────

#[test]
fn mul_only_affects_z_and_c() {
    let mut emu = emu_at(&[0x3D]);
    emu.cpu.a = 1;
    emu.cpu.b = 1;
    emu.cpu.cc = Flags::N | Flags::V | Flags::H;
    emu.step();
    assert!(emu.cpu.cc.contains(Flags::N | Flags::V | Flags::H));
    assert!(!emu.cpu.cc.contains(Flags::Z));
    assert!(!emu.cpu.cc.contains(Flags::C));
}

#[test]
fn daa_and_sub_leave_h_alone() {
    let mut emu = emu_at(&[0x19]);
    emu.cpu.a = 0x12;
    emu.cpu.cc = Flags::H;
    emu.step();
    assert!(emu.cpu.cc.contains(Flags::H));
    assert_eq!(emu.cpu.a, 0x18);

    let mut emu = emu_at(&[0x80, 0x01]);
    emu.cpu.a = 0x10;
    emu.cpu.cc = Flags::empty();
    emu.step();
    assert!(!emu.cpu.cc.contains(Flags::H));
}

// ── Bus behaviour ────────────────────────────────────────────────────

#[test]
fn clr_reads_before_writing() {
    let mut emu = emu_at(&[0x7F, 0xE0, 0x02]); // CLR $E002
    install_device(&mut emu, false);
    emu.step();
    assert_eq!(device(&emu).reads_e002.get(), 1, "CLR is read-modify-write on the 6809");
}

#[test]
fn watchpoint_fires_on_io_register_writes() {
    let mut emu = emu_at(&[0xB7, 0xE0, 0x02]); // STA $E002 (device register)
    install_device(&mut emu, false);
    emu.set_watchpoint(0xE002);
    let step = emu.step();
    assert_eq!(step.trap, Some(Trap::Watchpoint));
}

#[test]
fn peek_has_no_side_effects() {
    let mut emu = emu_at(&[0x12]);
    install_device(&mut emu, false);
    emu.memory.write8(0xE001, 0);
    assert_eq!(emu.memory.peek8(0xE000), 1);
    assert_eq!(emu.memory.peek8(0xE000), 1, "peek must not acknowledge");
    assert_eq!(emu.memory.read8(0xE000), 1);
    assert_eq!(emu.memory.peek8(0xE000), 0, "bus read acknowledged");
}

// ── Trace / disassembly bytes ────────────────────────────────────────

#[test]
fn indexed_offsets_are_part_of_the_instruction_bytes() {
    let mut emu = emu_at(&[0xA6, 0x88, 0x10]);
    emu.cpu.x = 0x2000;
    let step = emu.step();
    assert_eq!(step.bytes, vec![0xA6, 0x88, 0x10]);
    assert_eq!(step.operands, "16,X");

    let mut emu = emu_at(&[0xA6, 0x89, 0x12, 0x34]);
    let step = emu.step();
    assert_eq!(step.bytes, vec![0xA6, 0x89, 0x12, 0x34]);
    assert_eq!(step.operands, "4660,X");

    let mut emu = emu_at(&[0xAE, 0x9F, 0x12, 0x34]);
    let step = emu.step();
    assert_eq!(step.bytes.len(), 4);
    assert_eq!(step.operands, "[$1234]");

    // PCR operands show the target address (what the assembler expects back).
    let mut emu = emu_at(&[0x30, 0x8C, 0x10]);
    let step = emu.step();
    assert_eq!(step.operands, "$0113,PCR");
    assert_eq!(emu.cpu.x, 0x0113);
}

// ── HCF ──────────────────────────────────────────────────────────────

#[test]
fn hcf_ignores_interrupts_until_reset() {
    let mut emu = emu_at(&[0x14]);
    emu.memory.write16(0xFFFC, 0x0300);
    emu.step();
    emu.trigger_nmi();
    for _ in 0..10 {
        let step = emu.step();
        assert_eq!(step.mnemonic, "HCF");
    }
    emu.reset();
    assert!(!emu.cpu.free_run);
}

// ── HD6309 illegal indexed postbyte ──────────────────────────────────

#[test]
fn hd6309_illegal_postbyte_aborts_instruction_and_traps() {
    let mut emu = Emulator::new();
    emu.set_variant(CpuVariant::Hd6309);
    // STA [,-X] ($A7 $92): [,-R] is not a valid 6309 indexed mode.
    emu.load_and_reset(0x0100, &[0xA7, 0x92, 0x12], 0x0100).unwrap();
    emu.memory.write16(0xFFF0, 0x0300);
    emu.cpu.s = 0x1000;
    emu.cpu.a = 0x5A;
    emu.cpu.x = 0x2002;
    emu.memory.write16(0x2000, 0x4000); // pointer a [,-X] would have used
    let step = emu.step();
    assert_eq!(step.trap, Some(Trap::IllegalOpcode));
    assert_eq!(emu.cpu.pc, 0x0300);
    assert_ne!(emu.cpu.mode_reg & 0x40, 0, "MD bit 6 = illegal instruction");
    assert_eq!(emu.cpu.x, 0x2002, "no auto-decrement of the aborted instruction");
    assert_eq!(emu.memory.read8(0x4000), 0x00, "no store of the aborted instruction");
    assert_eq!(emu.memory.read16(0x1000 - 2), 0x0102, "stacked PC is past the postbyte");
    // Writes work again afterwards (the inhibit is released).
    emu.memory.write8(0x4000, 0x77);
    assert_eq!(emu.memory.read8(0x4000), 0x77);

    // The same bytes on an MC6809 are a (legal-looking) indirect store, no trap.
    let mut emu = Emulator::new();
    emu.load_and_reset(0x0100, &[0xA7, 0x92], 0x0100).unwrap();
    let step = emu.step();
    assert_ne!(step.trap, Some(Trap::IllegalOpcode));
}

/// Device with a /HALT line: reading `$E000` asserts it for `wait` cycles, its
/// release comes with an /NMI edge (like the last byte of a disk sector).
#[derive(Debug, Clone, Default)]
struct HaltDevice {
    wait: u32,
    left: Cell<u32>,
    nmi: bool,
}

impl MemoryIo for HaltDevice {
    fn kind_id(&self) -> &str {
        "halt-test"
    }
    fn read(&self, addr: u16, _ram: &[u8; 0x10000]) -> Option<u8> {
        (addr == 0xE000).then(|| {
            // The read itself is over before time passes: one LDA extended.
            self.left.set(self.wait + 5);
            0x42
        })
    }
    fn peek(&self, _addr: u16, _ram: &[u8; 0x10000]) -> Option<u8> {
        None
    }
    fn write(&mut self, _addr: u16, _value: u8, _ram: &mut [u8; 0x10000]) -> IoWriteResult {
        IoWriteResult::PassThrough
    }
    fn clone_box(&self) -> Box<dyn MemoryIo> {
        Box::new(self.clone())
    }
    fn snapshot(&self) -> serde_json::Value {
        serde_json::Value::Null
    }
    fn restore(&mut self, _snapshot: &serde_json::Value) {}
    fn as_any(&self) -> &dyn std::any::Any {
        self
    }
    fn as_any_mut(&mut self) -> &mut dyn std::any::Any {
        self
    }
    fn io_registers(&self) -> Vec<IoRegisterView> {
        Vec::new()
    }
    fn tick(&mut self, cycles: u32) {
        let left = self.left.get();
        self.left.set(left.saturating_sub(cycles));
        self.nmi |= left > 0 && self.left.get() == 0;
    }
    fn poll_halt(&mut self) -> bool {
        self.left.get() > 0
    }
    fn poll_nmi(&mut self) -> bool {
        std::mem::take(&mut self.nmi)
    }
}

#[test]
fn halt_stops_after_the_instruction_that_follows_the_access() {
    // LDA $E000; STA $2000; INCB   NMI handler at $0300.
    let mut emu = emu_at(&[0xB6, 0xE0, 0x00, 0xB7, 0x20, 0x00, 0x5C]);
    emu.memory.write16(0xFFFC, 0x0300);
    emu.memory.io = Some(Box::new(HaltDevice {
        wait: 100,
        ..HaltDevice::default()
    }));
    assert_eq!(emu.step().cycles, 5, "the access itself is not stretched");
    let r = emu.step();
    assert_eq!(emu.memory.read8(0x2000), 0x42, "the byte is stored first");
    assert_eq!(r.cycles, 100, "STA (5) + waiting until the line is released");
    assert_eq!(emu.cpu.total_cycles, 105);
    emu.step();
    assert_eq!(emu.cpu.pc, 0x0300, "then the NMI");
    assert_eq!(emu.cpu.b, 0, "INCB has not run");
}

#[test]
fn a_long_halt_leaves_the_host_in_control() {
    let mut emu = emu_at(&[0xB6, 0xE0, 0x00, 0x5C, 0x5C]);
    emu.memory.io = Some(Box::new(HaltDevice {
        wait: 1_000_000,
        ..HaltDevice::default()
    }));
    emu.step();
    emu.step();
    assert_eq!(emu.cpu.b, 1);
    for _ in 0..20 {
        let r = emu.step();
        assert!(r.cycles <= 2_001, "bounded");
        assert_eq!(r.mnemonic, "HALT");
    }
    assert_eq!((emu.cpu.b, emu.cpu.pc), (1, 0x0104), "nothing ran meanwhile");
    emu.reset();
    assert!(!emu.cpu.halt_waiting);
}

fn hd6309_at(prog: &[u8], native: bool) -> Emulator {
    let mut emu = emu_at(prog);
    emu.cpu.variant = CpuVariant::Hd6309;
    emu.cpu.mode_reg = u8::from(native);
    emu
}

/// DAA as measured on both chips: (A, carry, half carry) -> (A, C).
fn daa(variant: CpuVariant, a: u8, carry: bool, half: bool) -> (u8, Flags) {
    let mut emu = emu_at(&[0x19]);
    emu.cpu.variant = variant;
    emu.cpu.a = a;
    emu.cpu.cc = Flags::empty();
    emu.cpu.cc.set(Flags::C, carry);
    emu.cpu.cc.set(Flags::H, half);
    emu.step();
    (emu.cpu.a, emu.cpu.cc)
}

#[test]
fn daa_sets_v_to_c_xor_n() {
    for variant in [CpuVariant::Mc6809, CpuVariant::Hd6309] {
        for a in 0..=0xFFu8 {
            for (carry, half) in [(false, false), (false, true), (true, false), (true, true)] {
                let (result, cc) = daa(variant, a, carry, half);
                let n = result & 0x80 != 0;
                assert_eq!(cc.contains(Flags::N), n);
                assert_eq!(cc.contains(Flags::Z), result == 0);
                assert_eq!(cc.contains(Flags::V), cc.contains(Flags::C) != n, "A={a:02X}");
                assert_eq!(cc.contains(Flags::H), half);
                assert!(cc.contains(Flags::C) || !carry, "C is never cleared");
            }
        }
    }
}

#[test]
fn daa_of_the_6309_differs_for_80_to_99_with_carry() {
    // (A, H, 6809 result, 6309 result), all with C set
    for (a, half, mc6809, hd6309) in [
        (0x7F, false, 0xE5, 0xE5),
        (0x80, false, 0xE0, 0x00),
        (0x8A, false, 0xF0, 0x10),
        (0x8F, true, 0xF5, 0x15),
        (0x90, false, 0xF0, 0x00),
        (0x97, true, 0xFD, 0x0D),
        (0x98, false, 0xF8, 0x00),
        (0x98, true, 0xFE, 0x00),
        (0x99, false, 0xF9, 0x01),
        (0x99, true, 0xFF, 0x00),
        (0x9A, false, 0x00, 0x00),
    ] {
        assert_eq!(daa(CpuVariant::Mc6809, a, true, half).0, mc6809, "6809 {a:02X}");
        assert_eq!(daa(CpuVariant::Hd6309, a, true, half).0, hd6309, "6309 {a:02X}");
    }
    // Without carry, and for every sum of two BCD bytes, both chips agree.
    for x in 0..100u8 {
        for y in 0..100u8 {
            let bcd = |n: u8| (n / 10) << 4 | (n % 10);
            let (p, q) = (bcd(x), bcd(y));
            let (sum, carry) = p.overflowing_add(q);
            let half = (p & 0x0F) + (q & 0x0F) > 0x0F;
            for variant in [CpuVariant::Mc6809, CpuVariant::Hd6309] {
                let (result, cc) = daa(variant, sum, carry, half);
                assert_eq!(result, bcd((x + y) % 100), "{x} + {y}");
                assert_eq!(cc.contains(Flags::C), x + y > 99, "{x} + {y}");
            }
        }
    }
}

#[test]
fn native_cwai_stacks_w_in_22_cycles() {
    for (native, cycles, frame) in [(false, 20, 12), (true, 22, 14)] {
        // Interrupt already there, and one that arrives while waiting
        for early in [true, false] {
            let mut emu = hd6309_at(&[0x3C, 0xEF], native);
            emu.memory.write16(0xFFF8, 0x0300);
            emu.cpu.cc.insert(Flags::I);
            emu.cpu.irq_pending = early;
            let mut total = emu.step().cycles;
            if !early {
                emu.cpu.irq_pending = true;
                total += emu.step().cycles;
            }
            assert_eq!(emu.cpu.pc, 0x0300);
            assert_eq!((total, 0x1000 - emu.cpu.s), (cycles, frame), "native {native}");
        }
    }
}

#[test]
fn stw_writes_the_updated_w() {
    // (postbyte, address, W afterwards = value stored)
    for (postbyte, addr, w) in [
        (0x8F, 0x2000, 0x2000), // STW ,W
        (0xCF, 0x2000, 0x2002), // STW ,W++
        (0xEF, 0x1FFE, 0x1FFE), // STW ,--W
        (0xD0, 0x3000, 0x2002), // STW [,W++]
        (0xF0, 0x3100, 0x1FFE), // STW [,--W]
    ] {
        let mut emu = hd6309_at(&[0x10, 0xA7, postbyte], false);
        emu.cpu.w = 0x2000;
        emu.memory.write16(0x2000, 0x3000);
        emu.memory.write16(0x1FFE, 0x3100);
        emu.step();
        assert_eq!(emu.cpu.w, w, "{postbyte:02X}");
        assert_eq!(emu.memory.read16(addr), w, "{postbyte:02X}");
    }
}

#[test]
fn vectors_are_fetched_after_stacking() {
    // S sits right above the vector, so the stacked PC replaces it.
    let stacked_over = |emu: &mut Emulator, vector: u16| {
        emu.memory.write16(vector, 0x0300);
        emu.cpu.s = vector.wrapping_add(2);
        emu.step();
        emu.cpu.pc
    };
    assert_eq!(stacked_over(&mut emu_at(&[0x3F]), 0xFFFA), 0x0101, "SWI");
    assert_eq!(stacked_over(&mut emu_at(&[0x10, 0x3F]), 0xFFF4), 0x0102, "SWI2");
    assert_eq!(stacked_over(&mut emu_at(&[0x11, 0x3F]), 0xFFF2), 0x0102, "SWI3");
    let mut emu = emu_at(&[0x12]);
    emu.cpu.cc.remove(Flags::I | Flags::F);
    emu.cpu.irq_pending = true;
    assert_eq!(stacked_over(&mut emu, 0xFFF8), 0x0100, "IRQ");
    let mut emu = emu_at(&[0x12]);
    emu.cpu.cc.remove(Flags::I | Flags::F);
    emu.cpu.firq_pending = true;
    assert_eq!(stacked_over(&mut emu, 0xFFF6), 0x0100, "FIRQ");
    let mut emu = hd6309_at(&[0x87], false);
    assert_eq!(stacked_over(&mut emu, 0xFFF0), 0x0101, "6309 illegal opcode");
}

#[test]
fn swi_without_a_handler_stops_even_if_s_was_never_set() {
    let mut emu = Emulator::new();
    emu.load_and_reset(0x0100, &[0x3F], 0x0100).unwrap();
    // S = $FFFF after reset: the pushes overwrite the empty SWI vector.
    (emu.cpu.y, emu.cpu.u) = (0x1234, 0x5678);
    assert_eq!(emu.step().trap, Some(Trap::Swi));
}
