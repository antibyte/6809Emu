# Changelog

## 0.2.0

First release with installers for Windows, macOS and Linux.

### Machines

- MC6809 and HD6309 with the undocumented opcodes, checked against measurements
  of real chips, on four machines: Bare Metal, TRS-80 CoCo 2, Dragon 32 and a
  Microsoft BASIC single-board computer
- Text, semigraphics and graphics of the MC6847, sound, joysticks, cassette
  (`.CAS`), printer and ROM cartridges
- Four floppy drives for `.dsk`, `.vdk` and `.dmk` images, with the sounds of the
  drives; NitrOS-9 starts with one click
- Add-on chips: TMS9918A video, AY-3-8910 sound, SP0256/CTS256 speech
- The CoCo 2, Dragon 32 and Microsoft BASIC machines include Microsoft BASIC ROMs
  for private use

### TaskDOS

A multitasking DOS made for this emulator (**File → Start TaskDOS**):

- Four screens, a file manager with two windows, editor, assembler, disassembler
  and disk tools
- A BASIC interpreter with graphics, music and speech, 14 example programs, and
  start from the editor
- Two games with music, MUNCH and BLOCKS

### Debugger

- Registers, disassembly, memory, breakpoints, watchpoints and trace; assembler
  with HD6309 mnemonics; sessions
- A green CRT look with afterglow for the emulated screen, which can be switched
  to the original colours
- German and English

### Installing

- **Windows:** the installers have no certificate. If SmartScreen appears, choose
  "More info" and "Run anyway".
- **macOS:** the app is not notarized. After the first try to open it, allow it in
  System Settings → Privacy & Security.
- **Linux:** make the AppImage executable, or install the `.deb`.

Later versions are offered in the app (**Help → Check for updates…**).
