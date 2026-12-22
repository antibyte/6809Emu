use crate::cpu::Cpu;
use crate::memory::Memory;
use crate::types::CpuVariant;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum AddrMode {
    Inherent,
    Immediate,
    Direct,
    Extended,
    Relative8,
    Relative16,
    Indexed,
}

#[derive(Debug, Clone)]
pub struct EffectiveAddress {
    pub mode: AddrMode,
    pub addr: u16,
    pub extra_cycles: u8,
    pub postbyte: Option<u8>,
    pub index_reg: Option<char>,
    /// Offset / address bytes consumed after the postbyte (for trace and disassembly).
    pub bytes: Vec<u8>,
}

/// Fetch one operand byte at PC, advance PC and record it.
fn fetch_operand(cpu: &mut Cpu, mem: &Memory, bytes: &mut Vec<u8>) -> u8 {
    let value = mem.read8(cpu.pc);
    cpu.pc = cpu.pc.wrapping_add(1);
    bytes.push(value);
    value
}

fn fetch_operand16(cpu: &mut Cpu, mem: &Memory, bytes: &mut Vec<u8>) -> u16 {
    let hi = fetch_operand(cpu, mem, bytes) as u16;
    let lo = fetch_operand(cpu, mem, bytes) as u16;
    (hi << 8) | lo
}

pub fn direct_addr(cpu: &Cpu, mem: &Memory) -> u16 {
    let offset = mem.read8(cpu.pc) as u16;
    (cpu.dp as u16) << 8 | offset
}

pub fn extended_addr(mem: &Memory, pc: u16) -> u16 {
    mem.read16(pc)
}

pub fn relative8(mem: &Memory, pc: u16) -> u16 {
    let offset = mem.read8(pc) as i8 as i16;
    pc.wrapping_add(1).wrapping_add(offset as u16)
}

pub fn relative16(mem: &Memory, pc: u16) -> u16 {
    let offset = mem.read16(pc) as i16 as i32;
    pc.wrapping_add(2).wrapping_add(offset as u16)
}

/// Index register selector from postbyte bits 6-5.
fn index_reg_char(reg_bits: u8) -> char {
    match reg_bits {
        0 => 'X',
        1 => 'Y',
        2 => 'U',
        3 => 'S',
        _ => 'X',
    }
}

/// Decode the indexed addressing mode from a postbyte.
///
/// Based on the M6809 Programming Manual postbyte layout:
/// - Bits 6-5: Register (00=X, 01=Y, 10=U, 11=S)
/// - Bit 7: Extended mode flag (0 = 5-bit constant, 1 = special mode)
/// - Bit 4: Indirect flag (when bit 7=1)
/// - Bits 3-0: Mode sub-type (when bit 7=1)
/// - PCR is encoded in mode bits (0x8c/0x8d), not register field
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum IndexMode {
    /// 5-bit signed constant offset (-16..+15), no extra bytes
    Const5(i8),
    /// ,R (zero offset)
    ZeroOffset,
    /// ,R+ (auto-increment 1; the indirect form is undefined)
    AutoInc1,
    /// ,R++ (auto-increment 2)
    AutoInc2,
    /// ,-R (auto-decrement 1; the indirect form is undefined)
    AutoDec1,
    /// ,--R (auto-decrement 2)
    AutoDec2,
    /// B,R (accumulator B offset)
    AccB,
    /// A,R (accumulator A offset)
    AccA,
    /// D,R (accumulator D offset)
    AccD,
    /// n8,R (signed 8-bit offset, 1 extra byte)
    Off8Signed,
    /// n16,R (signed 16-bit offset, 2 extra bytes)
    Off16Signed,
    /// n8,PCR (8-bit PCR offset, 1 extra byte)
    Pcr8,
    /// n16,PCR (16-bit PCR offset, 2 extra bytes)
    Pcr16,
    /// [address] (2 extra bytes). With the indirect bit clear ($8F/$AF/$CF/$EF,
    /// undefined on the 6809) the address itself is the operand address.
    Extended,
    /// E,R (6309 only)
    AccE,
    /// F,R (6309 only)
    AccF,
    /// W,R (6309 only)
    AccW,
    /// ,W (6309 only)
    WBase,
    /// offset,W (6309 only)
    WOff16,
    /// ,W++ (6309 only)
    WPostInc2,
    /// ,--W (6309 only)
    WPreDec2,
    /// Undefined 6809 mode $xA: A is ANDed with the byte after the postbyte. That
    /// byte is fetched but not consumed; EA is the end of the page PC is in then
    UndefPcPage,
    /// Undefined 6809 mode $xE: EA = $FFFF
    UndefFfff,
}

/// Indexed postbytes that raise the HD6309 illegal-instruction trap:
/// `[,-R]` ($92/$B2/$D2/$F2) and extended indirect with register bits set
/// ($BF/$DF/$FF). (`[,R+]` is reused for the W modes on the 6309.)
pub fn is_illegal_hd6309_postbyte(postbyte: u8) -> bool {
    matches!(postbyte, 0x92 | 0xB2 | 0xD2 | 0xF2 | 0xBF | 0xDF | 0xFF)
}

/// Whether this mode is indirect.
fn is_indirect(postbyte: u8) -> bool {
    (postbyte & 0x10) != 0 && (postbyte & 0x80) != 0
}

/// HD6309 W-relative indexed modes (MAME hd6309 INDEXED macro).
fn decode_hd6309_w_mode(postbyte: u8) -> Option<(IndexMode, u8)> {
    if postbyte & 0x80 == 0 {
        return None;
    }
    let extra = match postbyte & 0x7f {
        0x2f | 0x30 => 2,
        _ => 0,
    };
    match postbyte & 0x7f {
        0x0f | 0x10 => Some((IndexMode::WBase, extra)),
        0x2f | 0x30 => Some((IndexMode::WOff16, extra)),
        0x4f | 0x50 => Some((IndexMode::WPostInc2, extra)),
        0x6f | 0x70 => Some((IndexMode::WPreDec2, extra)),
        _ => None,
    }
}

/// Decode a postbyte as the given CPU does. The sub-modes $x7/$xA/$xE are the
/// E/F/W offsets of the HD6309; the MC6809 has no such registers, and real chips
/// do something else there (measured by hoglet67, see [`IndexMode`]).
pub fn decode_index_mode_for(postbyte: u8, variant: CpuVariant) -> (IndexMode, bool, u8, u8) {
    let (mode, indirect, extra_bytes, reg_bits) = decode_index_mode(postbyte);
    let mode = match (variant, mode) {
        (CpuVariant::Mc6809, IndexMode::AccE) => IndexMode::AccA, // same as $x6
        (CpuVariant::Mc6809, IndexMode::AccF) => IndexMode::UndefPcPage,
        (CpuVariant::Mc6809, IndexMode::AccW) => IndexMode::UndefFfff,
        (_, mode) => mode,
    };
    (mode, indirect, extra_bytes, reg_bits)
}

/// Decode the mode from a postbyte, returning (IndexMode, is_indirect, extra_bytes, reg_bits).
pub fn decode_index_mode(postbyte: u8) -> (IndexMode, bool, u8, u8) {
    let reg_bits = (postbyte >> 5) & 3;
    let indirect = is_indirect(postbyte);
    let pbm = postbyte & 0x8f;

    if pbm < 0x80 {
        // 5-bit signed constant: bits 4-0
        let off = (postbyte & 0x1f) as i8;
        let off = if off > 15 { off - 32 } else { off };
        return (IndexMode::Const5(off), false, 0, reg_bits);
    }

    let mode = match pbm {
        0x80 => IndexMode::AutoInc1,
        0x81 => IndexMode::AutoInc2,
        0x82 => IndexMode::AutoDec1,
        0x83 => IndexMode::AutoDec2,
        0x84 => IndexMode::ZeroOffset,
        0x85 => IndexMode::AccB,
        0x86 => IndexMode::AccA,
        0x87 => IndexMode::AccE,
        0x88 => IndexMode::Off8Signed,
        0x89 => IndexMode::Off16Signed,
        0x8a => IndexMode::AccF,
        0x8b => IndexMode::AccD,
        0x8c => IndexMode::Pcr8,
        0x8d => IndexMode::Pcr16,
        0x8e => IndexMode::AccW,
        0x8f => IndexMode::Extended,
        _ => IndexMode::ZeroOffset,
    };

    let extra_bytes = match mode {
        IndexMode::Off8Signed | IndexMode::Pcr8 => 1,
        IndexMode::Off16Signed | IndexMode::Pcr16 | IndexMode::Extended => 2,
        _ => 0,
    };

    (mode, indirect, extra_bytes, reg_bits)
}

/// EA of the undefined 6809 mode $xA. `pc` addresses the byte after the postbyte.
fn undef_page_end(pc: u16) -> u16 {
    pc.wrapping_add(1) | 0x00FF
}

/// Extra cycles of an indexed mode on top of the instruction's base count
/// (MC6809 datasheet "Indexed Addressing Modes" table; indirect adds 3).
/// The HD6309-only W modes use the emulation-mode counts measured on real
/// silicon (hoglet67 6809Decoder). Native-mode differences are applied by
/// `hd6309_native_cycles`.
pub fn index_extra_cycles(mode: IndexMode, indirect: bool) -> u8 {
    let base = match mode {
        IndexMode::ZeroOffset | IndexMode::WBase => 0,
        IndexMode::Const5(_) => 1,
        IndexMode::AutoInc1 | IndexMode::AutoDec1 => 2,
        IndexMode::AutoInc2 | IndexMode::AutoDec2 => 3,
        IndexMode::WPostInc2 | IndexMode::WPreDec2 => 1,
        IndexMode::AccA | IndexMode::AccB | IndexMode::AccE | IndexMode::AccF => 1,
        IndexMode::AccW => 1,
        IndexMode::AccD => 4,
        IndexMode::Off8Signed | IndexMode::Pcr8 => 1,
        IndexMode::WOff16 => 2,
        IndexMode::Off16Signed => 4,
        IndexMode::Pcr16 => 5,
        // [n16]: 5 cycles in total (2 + indirection)
        IndexMode::Extended => 2,
        IndexMode::UndefPcPage => 4,
        IndexMode::UndefFfff => 5,
    };
    if indirect {
        base + 3
    } else {
        base
    }
}

/// Format an indexed operand for disassembly / trace output.
/// PCR offsets are shown as raw offsets; see [`format_index_operand_at`].
pub fn format_index_operand(postbyte: u8, extra: &[u8], variant: CpuVariant) -> String {
    format_index_operand_at(postbyte, extra, None, variant)
}

/// Format an indexed operand. With `pc_after` (PC following the operand bytes)
/// PC-relative modes are shown as their target address (`$1234,PCR`), which is
/// what Motorola assemblers expect back. A leading `?` marks the two undefined
/// 6809 modes that no assembler syntax describes.
pub fn format_index_operand_at(
    postbyte: u8,
    extra: &[u8],
    pc_after: Option<u16>,
    variant: CpuVariant,
) -> String {
    let indirect = is_indirect(postbyte);
    let w_mode = match variant {
        CpuVariant::Hd6309 => decode_hd6309_w_mode(postbyte),
        CpuVariant::Mc6809 => None,
    };
    if let Some((w_mode, _)) = w_mode {
        let inner = match w_mode {
            IndexMode::WBase => ",W".to_string(),
            IndexMode::WOff16 if extra.len() >= 2 => {
                let off = i16::from_be_bytes([extra[0], extra[1]]);
                format!("{off},W")
            }
            IndexMode::WPostInc2 => ",W++".to_string(),
            IndexMode::WPreDec2 => ",--W".to_string(),
            _ => ",W".to_string(),
        };
        return if indirect {
            format!("[{inner}]")
        } else {
            inner
        };
    }

    let (mode, _, _, reg_bits) = decode_index_mode_for(postbyte, variant);

    // For PCR modes, the "register" is PCR
    let reg_str: &str = match mode {
        IndexMode::Pcr8 | IndexMode::Pcr16 => "PCR",
        _ => match reg_bits {
            0 => "X",
            1 => "Y",
            2 => "U",
            3 => "S",
            _ => "X",
        },
    };

    let inner = match mode {
        IndexMode::Const5(off) => format!("{off},{reg_str}"),
        IndexMode::ZeroOffset => format!(",{reg_str}"),
        IndexMode::AutoInc1 => format!(",{reg_str}+"),
        IndexMode::AutoInc2 => format!(",{reg_str}++"),
        IndexMode::AutoDec1 => format!(",-{reg_str}"),
        IndexMode::AutoDec2 => format!(",--{reg_str}"),
        IndexMode::AccB => format!("B,{reg_str}"),
        IndexMode::AccA => format!("A,{reg_str}"),
        IndexMode::AccD => format!("D,{reg_str}"),
        IndexMode::AccE => format!("E,{reg_str}"),
        IndexMode::AccF => format!("F,{reg_str}"),
        IndexMode::AccW => format!("W,{reg_str}"),
        IndexMode::Off8Signed if !extra.is_empty() => {
            let off = extra[0] as i8 as i16;
            format!("{off},{reg_str}")
        }
        IndexMode::Off16Signed if extra.len() >= 2 => {
            let off = i16::from_be_bytes([extra[0], extra[1]]);
            format!("{off},{reg_str}")
        }
        IndexMode::Pcr8 if !extra.is_empty() => {
            let off = extra[0] as i8 as i16;
            match pc_after {
                Some(pc) => format!("${:04X},PCR", pc.wrapping_add(off as u16)),
                None => format!("{off},PCR"),
            }
        }
        IndexMode::Pcr16 if extra.len() >= 2 => {
            let off = i16::from_be_bytes([extra[0], extra[1]]);
            match pc_after {
                Some(pc) => format!("${:04X},PCR", pc.wrapping_add(off as u16)),
                None => format!("{off},PCR"),
            }
        }
        IndexMode::Extended if extra.len() >= 2 => {
            let addr = u16::from_be_bytes([extra[0], extra[1]]);
            format!("${addr:04X}")
        }
        IndexMode::UndefPcPage => match pc_after {
            Some(pc) => format!("?${:04X}", undef_page_end(pc)),
            None => "?PC|$FF".to_string(),
        },
        IndexMode::UndefFfff => "?$FFFF".to_string(),
        _ => format!(",{reg_str}"),
    };

    if indirect {
        format!("[{inner}]")
    } else {
        inner
    }
}

pub fn indexed_addr(cpu: &mut Cpu, mem: &Memory, postbyte: u8) -> EffectiveAddress {
    let indirect = is_indirect(postbyte);
    let mut bytes = Vec::new();
    if cpu.variant == CpuVariant::Hd6309 {
        if let Some((w_mode, _)) = decode_hd6309_w_mode(postbyte) {
            let (final_addr, cycles) =
                compute_hd6309_w_addr(cpu, mem, w_mode, indirect, &mut bytes);
            return EffectiveAddress {
                mode: AddrMode::Indexed,
                addr: final_addr,
                extra_cycles: cycles,
                postbyte: Some(postbyte),
                index_reg: Some('W'),
                bytes,
            };
        }
    }

    let (mode, _, extra_bytes, reg_bits) = decode_index_mode_for(postbyte, cpu.variant);

    // Determine base register (PCR modes compute from PC)
    let (base, index_reg) = match mode {
        IndexMode::Pcr8 | IndexMode::Pcr16 => {
            let pc_after = cpu.pc.wrapping_add(extra_bytes as u16);
            (pc_after, None)
        }
        _ => {
            let reg = index_reg_char(reg_bits);
            let val = match reg {
                'X' => cpu.x,
                'Y' => cpu.y,
                'U' => cpu.u,
                'S' => cpu.s,
                _ => cpu.x,
            };
            (val, Some(reg))
        }
    };

    let (final_addr, cycles) = compute_indexed_addr(cpu, mem, mode, indirect, base, &mut bytes);

    update_auto_inc_dec(cpu, mode, reg_bits);

    EffectiveAddress {
        mode: AddrMode::Indexed,
        addr: final_addr,
        extra_cycles: cycles,
        postbyte: Some(postbyte),
        index_reg,
        bytes,
    }
}

fn compute_indexed_addr(
    cpu: &mut Cpu,
    mem: &Memory,
    mode: IndexMode,
    indirect: bool,
    base: u16,
    bytes: &mut Vec<u8>,
) -> (u16, u8) {
    let extra_cycles = index_extra_cycles(mode, indirect);

    let direct_addr = match mode {
        IndexMode::Const5(off) => base.wrapping_add(off as i16 as u16),
        IndexMode::ZeroOffset => base,
        IndexMode::AutoInc1 => base, // post-increment: EA = R, then R += 1
        IndexMode::AutoInc2 => base, // post-increment: EA = R, then R += 2
        IndexMode::AutoDec1 => base.wrapping_sub(1), // pre-decrement: R -= 1, EA = R
        IndexMode::AutoDec2 => base.wrapping_sub(2), // pre-decrement: R -= 2, EA = R
        IndexMode::AccA => base.wrapping_add(cpu.a as i8 as i16 as u16),
        IndexMode::AccB => base.wrapping_add(cpu.b as i8 as i16 as u16),
        IndexMode::AccD => base.wrapping_add(((cpu.a as u16) << 8) | cpu.b as u16),
        IndexMode::AccE if cpu.variant == CpuVariant::Hd6309 => {
            base.wrapping_add((cpu.w >> 8) as i8 as i16 as u16)
        }
        IndexMode::AccF if cpu.variant == CpuVariant::Hd6309 => {
            base.wrapping_add((cpu.w & 0xFF) as i8 as i16 as u16)
        }
        IndexMode::AccW if cpu.variant == CpuVariant::Hd6309 => base.wrapping_add(cpu.w),
        IndexMode::Off8Signed | IndexMode::Pcr8 => {
            // PCR: base = PC after the offset byte (computed by the caller)
            let off = fetch_operand(cpu, mem, bytes) as i8 as i16;
            base.wrapping_add(off as u16)
        }
        IndexMode::Off16Signed | IndexMode::Pcr16 => {
            let off = fetch_operand16(cpu, mem, bytes);
            base.wrapping_add(off)
        }
        IndexMode::Extended => fetch_operand16(cpu, mem, bytes),
        IndexMode::UndefPcPage => {
            cpu.a &= mem.read8(cpu.pc);
            undef_page_end(cpu.pc)
        }
        IndexMode::UndefFfff => 0xFFFF,
        _ => base,
    };

    // Every mode with the indirect bit really is indirect, `[,R+]` and `[,-R]`
    // (undefined on the 6809) included.
    if indirect {
        (mem.read16(direct_addr), extra_cycles)
    } else {
        (direct_addr, extra_cycles)
    }
}

fn compute_hd6309_w_addr(
    cpu: &mut Cpu,
    mem: &Memory,
    mode: IndexMode,
    indirect: bool,
    bytes: &mut Vec<u8>,
) -> (u16, u8) {
    let extra_cycles = index_extra_cycles(mode, indirect);
    let direct_addr = match mode {
        IndexMode::WBase => cpu.w,
        IndexMode::WOff16 => {
            let off = fetch_operand16(cpu, mem, bytes);
            cpu.w.wrapping_add(off)
        }
        IndexMode::WPostInc2 => {
            let ea = cpu.w;
            cpu.w = cpu.w.wrapping_add(2);
            ea
        }
        IndexMode::WPreDec2 => {
            cpu.w = cpu.w.wrapping_sub(2);
            cpu.w
        }
        _ => cpu.w,
    };

    if indirect {
        let ea = mem.read16(direct_addr);
        (ea, extra_cycles)
    } else {
        (direct_addr, extra_cycles)
    }
}

fn update_auto_inc_dec(cpu: &mut Cpu, mode: IndexMode, reg_bits: u8) {
    match mode {
        IndexMode::AutoInc1 | IndexMode::AutoInc2 => {
            let inc = if matches!(mode, IndexMode::AutoInc1) { 1u16 } else { 2u16 };
            match reg_bits {
                0 => cpu.x = cpu.x.wrapping_add(inc),
                1 => cpu.y = cpu.y.wrapping_add(inc),
                2 => cpu.u = cpu.u.wrapping_add(inc),
                3 => cpu.s = cpu.s.wrapping_add(inc),
                _ => {}
            }
        }
        IndexMode::AutoDec1 | IndexMode::AutoDec2 => {
            let dec = if matches!(mode, IndexMode::AutoDec1) { 1u16 } else { 2u16 };
            match reg_bits {
                0 => cpu.x = cpu.x.wrapping_sub(dec),
                1 => cpu.y = cpu.y.wrapping_sub(dec),
                2 => cpu.u = cpu.u.wrapping_sub(dec),
                3 => cpu.s = cpu.s.wrapping_sub(dec),
                _ => {}
            }
        }
        _ => {}
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn decode_const5_offset() {
        // 5,X = 0x05 (bit7=0, reg=00=X, off=00101=5)
        let (mode, indirect, extra, reg) = decode_index_mode(0x05);
        assert_eq!(mode, IndexMode::Const5(5));
        assert!(!indirect);
        assert_eq!(extra, 0);
        assert_eq!(reg, 0); // X
    }

    #[test]
    fn decode_const5_negative() {
        // -2,X = 0x1E (bit7=0, reg=00=X, off=11110=-2)
        let (mode, _, _, _) = decode_index_mode(0x1E);
        assert_eq!(mode, IndexMode::Const5(-2));
    }

    #[test]
    fn decode_zero_offset() {
        // ,X = 0x84 (bit7=1, reg=00=X, mode=0100=ZeroOffset)
        let (mode, indirect, extra, reg) = decode_index_mode(0x84);
        assert_eq!(mode, IndexMode::ZeroOffset);
        assert!(!indirect);
        assert_eq!(extra, 0);
        assert_eq!(reg, 0); // X
    }

    #[test]
    fn decode_indirect_zero_offset() {
        // [,X] = 0x94 (bit7=1, bit4=1=indirect, reg=00=X, mode=0100)
        let (mode, indirect, _, _) = decode_index_mode(0x94);
        assert_eq!(mode, IndexMode::ZeroOffset);
        assert!(indirect);
    }

    #[test]
    fn decode_auto_inc1() {
        // ,X+ = 0x80 (bit7=1, reg=00=X, mode=0000=AutoInc1)
        let (mode, _, _, reg) = decode_index_mode(0x80);
        assert_eq!(mode, IndexMode::AutoInc1);
        assert_eq!(reg, 0); // X
    }

    #[test]
    fn decode_auto_inc2() {
        // ,Y++ = 0xA1 (bit7=1, reg=01=Y, mode=0001=AutoInc2)
        let (mode, _, _, reg) = decode_index_mode(0xA1);
        assert_eq!(mode, IndexMode::AutoInc2);
        assert_eq!(reg, 1); // Y
    }

    #[test]
    fn decode_auto_dec1() {
        // ,-S = 0xE2 (bit7=1, reg=11=S, mode=0010=AutoDec1)
        let (mode, _, _, reg) = decode_index_mode(0xE2);
        assert_eq!(mode, IndexMode::AutoDec1);
        assert_eq!(reg, 3); // S
    }

    #[test]
    fn decode_auto_dec2() {
        // ,--U = 0xC3 (bit7=1, reg=10=U, mode=0011=AutoDec2)
        let (mode, _, _, reg) = decode_index_mode(0xC3);
        assert_eq!(mode, IndexMode::AutoDec2);
        assert_eq!(reg, 2); // U
    }

    #[test]
    fn decode_acc_a_offset() {
        // A,X = 0x86 (bit7=1, reg=00=X, mode=0110=AccA)
        let (mode, _, _, _) = decode_index_mode(0x86);
        assert_eq!(mode, IndexMode::AccA);
    }

    #[test]
    fn decode_acc_b_offset() {
        // B,Y = 0xA5 (bit7=1, reg=01=Y, mode=0101=AccB)
        let (mode, _, _, reg) = decode_index_mode(0xA5);
        assert_eq!(mode, IndexMode::AccB);
        assert_eq!(reg, 1); // Y
    }

    #[test]
    fn decode_acc_d_offset() {
        // D,X = 0x8B (bit7=1, reg=00=X, mode=1011=AccD)
        let (mode, _, _, _) = decode_index_mode(0x8B);
        assert_eq!(mode, IndexMode::AccD);
    }

    #[test]
    fn decode_off8_signed() {
        // n8,X = 0x88 (bit7=1, reg=00=X, mode=1000=Off8Signed, 1 extra byte)
        let (mode, _, extra, _) = decode_index_mode(0x88);
        assert_eq!(mode, IndexMode::Off8Signed);
        assert_eq!(extra, 1);
    }

    #[test]
    fn decode_off16_signed() {
        // n16,Y = 0xB9 (bit7=1, reg=01=Y, mode=1001=Off16Signed, 2 extra bytes)
        let (mode, _, extra, reg) = decode_index_mode(0xB9);
        assert_eq!(mode, IndexMode::Off16Signed);
        assert_eq!(extra, 2);
        assert_eq!(reg, 1); // Y
    }

    #[test]
    fn decode_pcr8() {
        // n8,PCR = 0x8C (bit7=1, reg=00, mode=1100=Pcr8, 1 extra byte)
        let (mode, _, extra, _) = decode_index_mode(0x8C);
        assert_eq!(mode, IndexMode::Pcr8);
        assert_eq!(extra, 1);
    }

    #[test]
    fn decode_pcr16() {
        // n16,PCR = 0x8D (bit7=1, reg=00, mode=1101=Pcr16, 2 extra bytes)
        let (mode, _, extra, _) = decode_index_mode(0x8D);
        assert_eq!(mode, IndexMode::Pcr16);
        assert_eq!(extra, 2);
    }

    #[test]
    fn decode_indirect_extended() {
        // [address] = 0x9F (bit7=1, bit4=1=indirect, reg=11, mode=1111=Extended)
        let (mode, indirect, extra, _) = decode_index_mode(0x9F);
        assert_eq!(mode, IndexMode::Extended);
        assert!(indirect);
        assert_eq!(extra, 2);
    }

    #[test]
    fn format_zero_offset() {
        assert_eq!(format_index_operand(0x84, &[], CpuVariant::Mc6809), ",X");
        assert_eq!(format_index_operand(0xA4, &[], CpuVariant::Mc6809), ",Y");
        assert_eq!(format_index_operand(0xC4, &[], CpuVariant::Mc6809), ",U");
        assert_eq!(format_index_operand(0xE4, &[], CpuVariant::Mc6809), ",S");
    }

    #[test]
    fn format_const5() {
        assert_eq!(format_index_operand(0x05, &[], CpuVariant::Mc6809), "5,X");
        assert_eq!(format_index_operand(0x1E, &[], CpuVariant::Mc6809), "-2,X");
        assert_eq!(format_index_operand(0x25, &[], CpuVariant::Mc6809), "5,Y");
    }

    #[test]
    fn format_auto_inc_dec() {
        assert_eq!(format_index_operand(0x80, &[], CpuVariant::Mc6809), ",X+");
        assert_eq!(format_index_operand(0x81, &[], CpuVariant::Mc6809), ",X++");
        assert_eq!(format_index_operand(0x82, &[], CpuVariant::Mc6809), ",-X");
        assert_eq!(format_index_operand(0x83, &[], CpuVariant::Mc6809), ",--X");
    }

    #[test]
    fn format_acc_offsets() {
        assert_eq!(format_index_operand(0x86, &[], CpuVariant::Mc6809), "A,X");
        assert_eq!(format_index_operand(0x85, &[], CpuVariant::Mc6809), "B,X");
        assert_eq!(format_index_operand(0x8B, &[], CpuVariant::Mc6809), "D,X");
    }

    #[test]
    fn format_pcr() {
        assert_eq!(format_index_operand(0x8C, &[0x05], CpuVariant::Mc6809), "5,PCR");
        assert_eq!(format_index_operand(0x8D, &[0x00, 0x10], CpuVariant::Mc6809), "16,PCR");
    }

    #[test]
    fn format_indirect() {
        assert_eq!(format_index_operand(0x94, &[], CpuVariant::Mc6809), "[,X]");
        assert_eq!(format_index_operand(0x98, &[0x10], CpuVariant::Mc6809), "[16,X]");
    }

    #[test]
    fn indexed_indirect_extended() {
        use crate::cpu::Cpu;

        let mut cpu = Cpu::new();
        cpu.pc = 0x0201;
        let mut mem = Memory::new();
        mem.write16(0x8104, 0x9876);
        mem.write8(0x0201, 0x81);
        mem.write8(0x0202, 0x04);

        let ea = indexed_addr(&mut cpu, &mem, 0x9F);
        assert_eq!(ea.addr, 0x9876);
        assert_eq!(cpu.pc, 0x0203);
    }

    #[test]
    fn format_hd6309_w_modes() {
        assert_eq!(format_index_operand(0x8f, &[], CpuVariant::Hd6309), ",W");
        assert_eq!(format_index_operand(0xaf, &[0x00, 0x10], CpuVariant::Hd6309), "16,W");
        assert_eq!(format_index_operand(0xcf, &[], CpuVariant::Hd6309), ",W++");
        assert_eq!(format_index_operand(0xef, &[], CpuVariant::Hd6309), ",--W");
        assert_eq!(format_index_operand(0x90, &[], CpuVariant::Hd6309), "[,W]");
        assert_eq!(format_index_operand(0xaf, &[0xff, 0xfe], CpuVariant::Hd6309), "-2,W");
        assert_eq!(format_index_operand(0xb0, &[0xff, 0xfe], CpuVariant::Hd6309), "[-2,W]");
    }

    #[test]
    fn format_mc6809_undefined_modes() {
        let text = |pb: u8, extra: &[u8]| {
            format_index_operand_at(pb, extra, Some(0x1234), CpuVariant::Mc6809)
        };
        // No W register: $8F/$AF/... are a plain address, $90/$F0 are [,R+].
        assert_eq!(text(0x8F, &[0x20, 0x00]), "$2000");
        assert_eq!(text(0xEF, &[0x20, 0x00]), "$2000");
        assert_eq!(text(0xDF, &[0x20, 0x00]), "[$2000]");
        assert_eq!(text(0x90, &[]), "[,X+]");
        assert_eq!(text(0xF2, &[]), "[,-S]");
        assert_eq!(text(0xA7, &[]), "A,Y");
        assert_eq!(text(0x8A, &[]), "?$12FF");
        assert_eq!(text(0x9E, &[]), "[?$FFFF]");
        // The byte after the postbyte counts: at a page end it is the next page.
        assert_eq!(undef_page_end(0x12FE), 0x12FF);
        assert_eq!(undef_page_end(0x12FF), 0x13FF);
        assert_eq!(undef_page_end(0xFFFF), 0x00FF);
    }

    #[test]
    fn mc6809_undefined_postbytes_resolve_like_real_chips() {
        // (postbyte, expected EA, extra cycles, A afterwards, bytes consumed)
        let cases: [(u8, u16, u8, u8, u16); 14] = [
            (0x87, 0x1FF0, 1, 0xF0, 0), // same as A,X
            (0x97, 0xBEEF, 4, 0xF0, 0),
            (0xAA, 0x01FF, 4, 0x20, 0), // end of the page; A &= next byte
            (0xBA, 0xCAFE, 7, 0x20, 0),
            (0xCE, 0xFFFF, 5, 0xF0, 0),
            (0x8F, 0x2468, 2, 0xF0, 2), // address without indirection
            (0xEF, 0x2468, 2, 0xF0, 2),
            (0x9F, 0x9876, 5, 0xF0, 2),
            (0xBF, 0x9876, 5, 0xF0, 2),
            (0xFF, 0x9876, 5, 0xF0, 2),
            (0x90, 0x1111, 5, 0xF0, 0), // [,X+]
            (0x92, 0x2222, 5, 0xF0, 0), // [,-X]
            (0xB0, 0x1111, 5, 0xF0, 0), // [,Y+]
            (0xB2, 0x2222, 5, 0xF0, 0), // [,-Y]
        ];
        for (postbyte, ea, extra, a, used) in cases {
            let mut cpu = Cpu::new();
            cpu.pc = 0x0101;
            cpu.a = 0xF0; // -16
            cpu.x = 0x2000;
            cpu.y = 0x2000;
            let mut mem = Memory::new();
            mem.write16(0x0101, 0x2468);
            mem.write16(0x01FF, 0xCAFE);
            mem.write16(0x1FF0, 0xBEEF);
            mem.write16(0x2468, 0x9876);
            mem.write16(0x2000, 0x1111);
            mem.write16(0x1FFF, 0x2222);
            // $1FFF/$2000 overlap: keep the word the case under test reads.
            if postbyte & 0x0F == 0 {
                mem.write16(0x2000, 0x1111);
            }
            let got = indexed_addr(&mut cpu, &mem, postbyte);
            assert_eq!(got.addr, ea, "EA of {postbyte:02X}");
            assert_eq!(got.extra_cycles, extra, "cycles of {postbyte:02X}");
            assert_eq!(cpu.a, a, "A after {postbyte:02X}");
            assert_eq!(cpu.pc, 0x0101 + used, "PC after {postbyte:02X}");
            let step = match postbyte {
                0x90 | 0xB0 => 1,
                0x92 | 0xB2 => 0xFFFF,
                _ => 0,
            };
            let reg = if postbyte & 0x20 != 0 { cpu.y } else { cpu.x };
            assert_eq!(reg, 0x2000u16.wrapping_add(step), "R after {postbyte:02X}");
        }
    }

    #[test]
    fn indexed_acc_b_negative_offset() {
        use crate::cpu::Cpu;

        let mut cpu = Cpu::new();
        cpu.y = 0x8000;
        cpu.b = 0xFF; // -1
        cpu.pc = 0x0100;
        let mut mem = Memory::new();
        mem.write8(0x7FFF, 0x34);

        let ea = indexed_addr(&mut cpu, &mem, 0xA5); // LDA B,Y
        assert_eq!(ea.addr, 0x7FFF);
    }

    #[test]
    fn indexed_hd6309_w_modes() {
        use crate::cpu::Cpu;

        let mut cpu = Cpu::new();
        cpu.variant = CpuVariant::Hd6309;
        cpu.w = 0x2000;
        cpu.pc = 0x0100;
        let mut mem = Memory::new();

        let ea = indexed_addr(&mut cpu, &mem, 0x8f);
        assert_eq!(ea.addr, 0x2000);
        assert_eq!(ea.index_reg, Some('W'));
        assert_eq!(cpu.w, 0x2000);

        cpu.w = 0x2000;
        cpu.pc = 0x0100;
        mem.write8(0x0100, 0x00);
        mem.write8(0x0101, 0x10);
        let ea = indexed_addr(&mut cpu, &mem, 0xaf);
        assert_eq!(ea.addr, 0x2010);
        assert_eq!(cpu.pc, 0x0102);

        cpu.w = 0x3000;
        cpu.pc = 0x0200;
        let ea = indexed_addr(&mut cpu, &mem, 0xcf);
        assert_eq!(ea.addr, 0x3000);
        assert_eq!(cpu.w, 0x3002);

        cpu.w = 0x4000;
        cpu.pc = 0x0300;
        let ea = indexed_addr(&mut cpu, &mem, 0xef);
        assert_eq!(ea.addr, 0x3ffe);
        assert_eq!(cpu.w, 0x3ffe);
    }
}