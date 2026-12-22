//! MC6809 undocumented opcode behaviour (hoglet67 measurements of real chips, MAME).

use crate::addressing::AddrMode;
use crate::alu::add16;
use crate::cpu::{Cpu, Reg16, Reg8, StepCtx};
use crate::flags::Flags;
use crate::memory::Memory;

impl Cpu {
    pub(crate) fn is_mc6809(&self) -> bool {
        !self.is_hd6309()
    }

    /// Handle MC6809-only page-1 opcodes. Returns true when dispatched.
    pub(crate) fn try_exec_page1_undoc(
        &mut self,
        opcode: u8,
        mem: &mut Memory,
        ctx: &mut StepCtx,
    ) -> bool {
        if !self.is_mc6809() {
            return false;
        }

        match opcode {
            // Alias opcodes (same behaviour as documented neighbours)
            0x01 => {
                self.op_mem_unary(mem, ctx, "NEG", AddrMode::Direct, 6, |cpu, v| cpu.op_neg8(v));
                true
            }
            0x05 => {
                self.op_mem_shift(mem, ctx, "LSR", AddrMode::Direct, 6, crate::alu::lsr8);
                true
            }
            0x41 => {
                self.op_reg_unary(ctx, "NEG", Reg8::A, 2, |cpu, v| cpu.op_neg8(v));
                true
            }
            0x45 => {
                self.op_reg_shift(ctx, "LSR", Reg8::A, 2, crate::alu::lsr8);
                true
            }
            0x51 => {
                self.op_reg_unary(ctx, "NEG", Reg8::B, 2, |cpu, v| cpu.op_neg8(v));
                true
            }
            0x55 => {
                self.op_reg_shift(ctx, "LSR", Reg8::B, 2, crate::alu::lsr8);
                true
            }
            0x61 => {
                self.op_mem_unary(mem, ctx, "NEG", AddrMode::Indexed, 6, |cpu, v| cpu.op_neg8(v));
                true
            }
            0x65 => {
                self.op_mem_shift(mem, ctx, "LSR", AddrMode::Indexed, 6, crate::alu::lsr8);
                true
            }
            0x71 => {
                self.op_mem_unary(mem, ctx, "NEG", AddrMode::Extended, 7, |cpu, v| cpu.op_neg8(v));
                true
            }
            0x75 => {
                self.op_mem_shift(mem, ctx, "LSR", AddrMode::Extended, 7, crate::alu::lsr8);
                true
            }

            // XNC8 — COM if C set, else NEG
            0x02 => {
                self.op_mem_unary(mem, ctx, "XNC", AddrMode::Direct, 6, |cpu, v| cpu.op_xnc8(v));
                true
            }
            0x42 => {
                self.op_reg_unary(ctx, "XNC", Reg8::A, 2, |cpu, v| cpu.op_xnc8(v));
                true
            }
            0x52 => {
                self.op_reg_unary(ctx, "XNC", Reg8::B, 2, |cpu, v| cpu.op_xnc8(v));
                true
            }
            0x62 => {
                self.op_mem_unary(mem, ctx, "XNC", AddrMode::Indexed, 6, |cpu, v| cpu.op_xnc8(v));
                true
            }
            0x72 => {
                self.op_mem_unary(mem, ctx, "XNC", AddrMode::Extended, 7, |cpu, v| cpu.op_xnc8(v));
                true
            }

            // XDEC8 — DEC with alternate carry semantics
            0x0B => {
                self.op_mem_unary(mem, ctx, "XDEC", AddrMode::Direct, 6, |cpu, v| cpu.op_xdec8(v));
                true
            }
            0x4B => {
                self.op_reg_unary(ctx, "XDEC", Reg8::A, 2, |cpu, v| cpu.op_xdec8(v));
                true
            }
            0x5B => {
                self.op_reg_unary(ctx, "XDEC", Reg8::B, 2, |cpu, v| cpu.op_xdec8(v));
                true
            }
            0x6B => {
                self.op_mem_unary(mem, ctx, "XDEC", AddrMode::Indexed, 6, |cpu, v| cpu.op_xdec8(v));
                true
            }
            0x7B => {
                self.op_mem_unary(mem, ctx, "XDEC", AddrMode::Extended, 7, |cpu, v| cpu.op_xdec8(v));
                true
            }

            // XCLR8 — CLR but preserves C
            0x4E => {
                self.op_reg_unary(ctx, "XCLR", Reg8::A, 2, |cpu, _| cpu.op_xclr8());
                true
            }
            0x5E => {
                self.op_reg_unary(ctx, "XCLR", Reg8::B, 2, |cpu, _| cpu.op_xclr8());
                true
            }

            // HCF / FREERUN test mode
            0x14 | 0x15 => {
                self.exec_freerun(ctx);
                true
            }

            // X18 — undocumented CC manipulation
            0x18 => {
                self.exec_x18(mem, ctx);
                true
            }

            // Undocumented NOP
            0x1B => {
                self.exec_nop(ctx);
                true
            }

            // XANDCC — ANDCC with extra cycle
            0x38 => {
                self.exec_xandcc(mem, ctx);
                true
            }

            // XRES — push state and vector through reset
            0x3E => {
                self.exec_xres(mem, ctx);
                true
            }

            // Store-immediate
            0x87 => {
                self.op_xst8_imm(mem, ctx);
                true
            }
            0xC7 => {
                self.op_xst8_imm(mem, ctx);
                true
            }
            0x8F => {
                self.op_xst16_imm(mem, ctx, Reg16::X);
                true
            }
            0xCF => {
                self.op_xst16_imm(mem, ctx, Reg16::U);
                true
            }

            _ => false,
        }
    }

    pub(crate) fn exec_freerun(&mut self, ctx: &mut StepCtx) {
        self.free_run = true;
        ctx.cycles = 1;
        ctx.mnemonic = "HCF".into();
    }

    pub(crate) fn exec_freerun_step(&mut self) -> StepCtx {
        let mut ctx = StepCtx::new(0);
        ctx.bytes.clear();
        ctx.cycles = 1;
        ctx.mnemonic = "HCF".into();
        ctx
    }

    /// X18: a one-byte instruction. The chip reads the byte that follows (without
    /// consuming it), ANDs it into CC and shifts the result up by one; masked Z
    /// also ends up in V.
    pub(crate) fn exec_x18(&mut self, mem: &mut Memory, ctx: &mut StepCtx) {
        let masked = self.cc.bits() & mem.read8(self.pc);
        let z_to_v = (masked & Flags::Z.bits()) >> 1;
        self.cc = Flags::from_bits_retain((masked << 1) | z_to_v);
        ctx.cycles = 3;
        ctx.mnemonic = "X18".into();
    }

    fn exec_xandcc(&mut self, mem: &mut Memory, ctx: &mut StepCtx) {
        self.exec_andcc(mem, ctx);
        ctx.cycles += 1;
        ctx.mnemonic = "XANDCC".into();
    }

    /// XRES stacks CC as it is: unlike every other full frame, E is not set.
    fn exec_xres(&mut self, mem: &mut Memory, ctx: &mut StepCtx) {
        self.push_all_registers(mem);
        self.finish_undoc_interrupt(mem, ctx, "XRES", 0xFFFE);
    }

    pub(crate) fn exec_xswi2(&mut self, mem: &mut Memory, ctx: &mut StepCtx) {
        self.push_entire_state(mem);
        self.finish_undoc_interrupt(mem, ctx, "XSWI2", 0xFFF4);
    }

    pub(crate) fn exec_xfirq(&mut self, mem: &mut Memory, ctx: &mut StepCtx) {
        self.push_entire_state(mem);
        self.finish_undoc_interrupt(mem, ctx, "XFIRQ", 0xFFF6);
    }

    /// Vector after stacking; I and F stay as they are.
    fn finish_undoc_interrupt(
        &mut self,
        mem: &mut Memory,
        ctx: &mut StepCtx,
        name: &str,
        vector: u16,
    ) {
        self.pc = mem.read16(vector);
        ctx.cycles = 19 + u32::from(ctx.prefixed());
        ctx.mnemonic = name.into();
    }

    pub(crate) fn op_xnc8(&mut self, value: u8) -> u8 {
        if self.cc.contains(Flags::C) {
            self.op_com8(value)
        } else {
            self.op_neg8(value)
        }
    }

    pub(crate) fn op_xdec8(&mut self, value: u8) -> u8 {
        if value != 0 {
            self.cc.insert(Flags::C);
        } else {
            self.cc.remove(Flags::C);
        }
        let result = value.wrapping_sub(1);
        self.cc.set(Flags::V, value == 0x80);
        self.cc.set_nz8(result);
        result
    }

    pub(crate) fn op_xclr8(&mut self) -> u8 {
        self.cc.remove(Flags::N | Flags::Z | Flags::V);
        self.cc.insert(Flags::Z);
        0
    }

    /// N/Z/V after a store-immediate. A prefixed one always gives N=1, Z=0, V=0.
    /// Without a prefix the flags come from what the previous instruction left in
    /// the ALU (hoglet67 "Undocumented 6809 Behaviours: store immediate"). Every
    /// measured case is N/Z of one byte, some after a decrement that also sets V.
    fn set_store_imm_flags(&mut self, prefixed: bool) {
        let decremented = |value: u8| (value.wrapping_sub(1), value == 0x80);
        let folded = |reg: u16| (reg >> 8) as u8 | reg as u8;
        let [prefix, opcode] = self.prev_opcode.to_be_bytes();
        let (left_over, overflow) = match opcode {
            _ if prefixed => (0xFF, false),
            0x19 | 0x40..=0x4D => decremented(self.a), // DAA, NEGA..TSTA
            0x1D => decremented(self.b),               // SEX
            0x30 => decremented(folded(self.x)),       // LEAX, LEAY, LEAS, LEAU
            0x31 => decremented(folded(self.y)),
            0x32 => decremented(folded(self.s)),
            0x33 => decremented(folded(self.u)),
            0x80..=0xFF if opcode & 0x0F == 0x03 => {
                if prefix == 0 {
                    decremented(self.a) // SUBD, ADDD
                } else {
                    decremented((self.compare16_result >> 8) as u8) // CMPD, CMPU, XADD
                }
            }
            0x80..=0xBF => match opcode & 0x0F {
                0x1 | 0x5 => (0x00, false), // CMPA, BITA
                0x6 => (self.a, false),     // LDA
                // SUBA, SBCA, ANDA, EORA, ADCA, ORA, ADDA
                0x0 | 0x2 | 0x4 | 0x8..=0xB => (!self.a, false),
                0xC => decremented((self.compare16_result >> 8) as u8), // CMPX, CMPY, CMPS
                _ => (0xFF, false),
            },
            0xCC | 0xDC | 0xEC | 0xFC => (self.a, false), // LDD
            _ => (0xFF, false),
        };
        self.cc.set_nz8(left_over);
        self.cc.set(Flags::V, overflow);
    }

    /// STA/STB #: the operand byte is skipped and nothing is stored.
    pub(crate) fn op_xst8_imm(&mut self, mem: &mut Memory, ctx: &mut StepCtx) {
        let operand = self.fetch_imm8(mem, ctx);
        self.set_store_imm_flags(ctx.prefixed());
        ctx.cycles = 2 + u32::from(ctx.prefixed());
        ctx.mnemonic = "XST".into();
        ctx.operands = format!("#${operand:02X}");
    }

    /// STX/STU/STY/STS #: the first operand byte is skipped, the second one is
    /// overwritten with the low byte of the register.
    pub(crate) fn op_xst16_imm(&mut self, mem: &mut Memory, ctx: &mut StepCtx, reg: Reg16) {
        let skipped = self.fetch_imm8(mem, ctx);
        // Not a bus read, only for the trace and the disassembly.
        let old = mem.peek8(self.pc);
        ctx.bytes.push(old);
        let stored = self.get_reg16(reg) as u8;
        mem.write8(self.pc, stored);
        self.pc = self.pc.wrapping_add(1);
        self.set_store_imm_flags(ctx.prefixed());
        self.cc.remove(Flags::V);
        if stored != 0 {
            self.cc.remove(Flags::Z);
        }
        ctx.cycles = 3 + u32::from(ctx.prefixed());
        ctx.mnemonic = "XST".into();
        ctx.operands = format!("#${skipped:02X}{old:02X}");
    }

    /// XADDD/XADDU: ADDD that only sets the flags. XADDU sees U with a high byte
    /// of $FF.
    fn xadd16(&mut self, ctx: &mut StepCtx, reg: Reg16, value: u16, mode: AddrMode, extra: u8) {
        let current = match reg {
            Reg16::U => self.u | 0xFF00,
            _ => self.get_reg16(reg),
        };
        self.compare16_result = add16(current, value, &mut self.cc);
        // One cycle more than ADDD for the prefix.
        ctx.cycles = Self::add16_cycles(mode) + 1 + u32::from(extra);
        ctx.mnemonic = "XADD".into();
    }

    pub(crate) fn op_xadd16_imm(&mut self, mem: &mut Memory, ctx: &mut StepCtx, reg: Reg16) {
        let value = self.fetch_imm16(mem, ctx);
        self.xadd16(ctx, reg, value, AddrMode::Immediate, 0);
        ctx.operands = format!("#${value:04X}");
    }

    pub(crate) fn op_xadd16_dir(&mut self, mem: &mut Memory, ctx: &mut StepCtx, reg: Reg16) {
        let (addr, operand) = self.addr_direct(mem, ctx);
        self.xadd16(ctx, reg, mem.read16(addr), AddrMode::Direct, 0);
        ctx.operands = operand;
    }

    pub(crate) fn op_xadd16_idx(&mut self, mem: &mut Memory, ctx: &mut StepCtx, reg: Reg16) {
        let (addr, extra, operand) = self.addr_indexed(mem, ctx);
        self.xadd16(ctx, reg, mem.read16(addr), AddrMode::Indexed, extra);
        ctx.operands = operand;
    }

    pub(crate) fn op_xadd16_ext(&mut self, mem: &mut Memory, ctx: &mut StepCtx, reg: Reg16) {
        let (addr, operand) = self.addr_extended(mem, ctx);
        self.xadd16(ctx, reg, mem.read16(addr), AddrMode::Extended, 0);
        ctx.operands = operand;
    }

    /// MC6809: log-only illegal opcode (MAME ILLEGAL — no trap).
    pub(crate) fn op_undoc_illegal(&mut self, ctx: &mut StepCtx) {
        ctx.cycles = 1;
        ctx.mnemonic = "???".into();
    }
}