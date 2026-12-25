<p align="center">
  <img src="docs/logo.png" alt="Logo: a small tube monitor with the legs of a chip, showing 6809 in green" width="240">
</p>

<h1 align="center">6809 Emulator</h1>

<p align="center">
  MC6809 / HD6309 CPU debugger with Rust core, Tauri desktop shell, and Svelte UI.
</p>

![The main window with registers, disassembler, assembler, memory and execution trace; the screen shows a surface drawn by a BASIC program in TaskDOS](docs/screenshot.png)

## Features

- Full MC6809 instruction set incl. the undocumented opcodes and index
  postbytes as measured on real chips, datasheet cycle counts (indexed-mode
  extras, 3-cycle short branches, 10-cycle fast FIRQ …)
- Level-sensitive `/IRQ` and `/FIRQ` lines, edge-triggered NMI (armed by the
  first write to S), SYNC/CWAI waits during which emulated time keeps running
- HD6309 extensions: W/V/MD registers, native mode with its own timing,
  MULD/DIVD/DIVQ, TFM (interruptible), bit ops, inter-register math,
  OIM/AIM/EIM/TIM, illegal-instruction and divide-by-zero traps
- CPU variant switch (MC6809 ↔ HD6309) with variant-aware disassembly
- Machine profiles: Bare Metal, TRS-80 CoCo 2, Dragon 32, Microsoft BASIC (ACIA)
- **Microsoft BASIC firmware** (embedded):
  - CoCo 2: Extended Color BASIC 1.1 (`$8000`) + Color BASIC 1.2 (`$A000`)
  - Dragon 32: Microsoft BASIC (`$8000`)
  - Microsoft BASIC (ACIA): Grant Searle ExBasROM (`$C000`), console via 6850 at `$A000`
  - Floppy controllers: Disk Extended Color BASIC 1.1 and DragonDOS 1.0
- CoCo 2 / Dragon 32 hardware: two MC6821 PIAs (all C1/C2 modes), MC6883 SAM
  (video address counter, CPU rate, map type, page bit), MC6847 VDG with all
  alphanumeric, semigraphics (SG4/6/8/12/24) and graphics modes (CG1 … RG6),
  60 Hz NTSC / 50 Hz PAL line and field timing, keyboard matrices, joysticks,
  6-bit DAC and single-bit sound, cassette (CLOAD/CSAVE via `.CAS`), printer,
  ROM cartridges
- Floppy disks with four drives: WD1793 controller of the CoCo (FD-502) and
  WD2797 of the Dragon, working on real track data; reads and writes `.dsk`,
  `.vdk` and `.dmk` images; motor and head steps can be heard (can be switched off)
- NitrOS-9 Level 1 (OS-9) boots on the CoCo 2 with one click
- TaskDOS, a small multitasking DOS made for this emulator: four screens, a file
  manager with two windows, editor, assembler and disassembler, a BASIC
  interpreter with graphics, music and speech, and two games, all in 6809 assembly
- Optional TMS9918A video display processor with 16 KB of its own memory, 15
  colours and 32 sprites (MMIO `$FF70`), emulated register by register and drawn
  line by line
- MC6850 ACIA (divide/word select, overrun, TDR + shift register) and
  AY-3-8910 PSG (all envelope shapes, measured volume curve)
- Register viewer with editable values and condition flags
- Disassembler synchronized to PC
- Motorola-syntax assembler (`ORG EQU SET FCB FCC FDB RMB END`) with HD6309
  mnemonics
- Memory hex viewer with inline editing and watchpoints (debugger reads never
  disturb I/O devices)
- Breakpoints, execution trace, session save/load
- Binary import/export
- Sends memory or an assembled program over USB to the EPROM emulator
  [EPROM-EMU-NG](https://github.com/Kris-Sekula/EPROM-EMU-NG), to run it in a real
  computer
- Bilingual UI (DE / EN)
- In-app updates from GitHub Releases
- Optional SP0256-AL2 speech + CTS256A-AL2 text-to-speech (MMIO `$FF50`, Speak UI)

## Microsoft BASIC quick start

**CoCo 2 / Dragon (video + keyboard)**

1. Start the app (`npm run tauri:dev`)
2. In **Setup**, choose **TRS-80 CoCo 2** or **Dragon 32**
3. Open the **Screen** panel and click the screen (keyboard capture)
4. Press **Run** — cold start should show the BASIC banner and `OK`
5. Type BASIC (e.g. `PRINT "HI"` then Enter)

Typed characters are mapped to the emulated keyboard independent of the host
layout (a German keyboard types `"`, `=`, `*` … correctly). Special keys:
Backspace/← = LEFT ARROW, Esc/Home = CLEAR, End/Pause/F1 = BREAK. The mouse
can act as the right joystick (toggle in the video panel). The **Peripherals**
panel holds the cassette deck (`.CAS` files for CLOAD/CLOADM, CSAVE
recordings), the printer output (LLIST / `PRINT #-2`), ROM cartridges
(autostart via CART*) and joystick sliders. `SOUND`/`PLAY` are audible.

The screen looks like a green monitor: bright text on black with afterglow, scan
lines and a soft glow. Colours of graphics stay as they are. The monitor button in
the screen panel switches to the original colours of the MC6847 (dark green on
bright green) and back.

**Floppy disks (CoCo 2 / Dragon 32)**

The **Peripherals** panel has four drives. Inserting an image plugs the disk
controller into the cartridge slot and restarts the machine, so a ROM cartridge
and the controller exclude each other. Images may be `.dsk`/`.jvc`/`.os9`
(plain sectors), `.vdk` or `.dmk`. Writes go to the copy in memory; the image
file itself changes only when you save the disk. Sessions contain the disks. The
app asks before unsaved disks, tape recordings or source text get lost.
**Drive sounds** in the panel switches the noise of the drives on or off; it is
computed from the motor and head movements of the emulated drives, not recorded.

- CoCo 2 (Disk BASIC): `DIR`, `SAVE"NAME"`, `LOAD"NAME"`, `DSKINI0`, `DOS`.
  New disks come formatted. Drives count from 0.
- Dragon 32 (DragonDOS): `DIR 1`, `SAVE"NAME"`, `RUN"NAME"`. New disks are
  unformatted, `DSKINIT 1` formats them. Drives count from 1.
- The controller occupies `$FF40-$FF5F`. An AY-3-8910 at `$FF40-$FF4F` is hidden
  meanwhile; move it, for example to `$FF60`. TaskDOS does that by itself.

**NitrOS-9 (OS-9)**

**File → Start NitrOS-9** switches to the CoCo 2, inserts the built-in system
disks in drives 0 and 1 and types `DOS`. Loading takes about 20 seconds at 1×
speed. Enter date and time as `2026/12/22 12:00:00` or just press Enter, then
try `dir`, `dir /d1` or `free`. OS-9 is the operating system to use here: CP/M
is 8080 code and does not run on a 6809.

**TaskDOS**

**File → Start TaskDOS** switches to the CoCo 2, inserts the built-in system disk
in drive 0 and types `DOS`; loading takes about 5 seconds. If the other drives are
empty, they get the disks with the sources of the programs (1) and of the games
(2) and with programs in BASIC (3). It also plugs in the TMS9918A video chip, the
SP0256/CTS256 speech synthesizer and the AY-3-8910 sound chip, the latter at
`$FF60` because the disk controller occupies its usual address. TaskDOS switches
between up to 12 tasks 60 times a second. Each of its four screens has its own
command line; Esc (CLEAR) shows the next one, Esc together with 1-4 a certain one.

- `HELP` lists the built-in commands: `DIR TYPE COPY DEL REN ECHO SAY PS KILL MEM
  TIME CLS DO BYE`. `SAY HELLO` speaks. `PROGRAM &` runs in the background, `COMMAND >FILE` writes to a
  file, `>>FILE` adds to it, BREAK (End) stops a program. `DO NAME` runs the
  commands in `NAME.BAT`; `AUTO.BAT` on drive 0 runs at the start. Programs are
  found on the current drive and on drive 0.
- `MC` shows the files of two drives side by side, like Midnight Commander. The
  arrows move, Enter runs or shows a file, Space marks it. The digits stand for the
  function keys: 1 help, 2 drive, 3 view (text or hex), 4 edit, 5 copy, 6 move or
  rename, 7 assemble, 8 delete, 9 sort, 0 end. Letters start a command line.
- `EDIT NAME` edits a text (Esc+`/` shows its keys, Shift+Backspace erases),
  `ASM NAME` makes `NAME.CMD` from `NAME.ASM`, `DASM NAME` turns a program back into
  source text that assembles to the same bytes, `DUMP` shows files or memory in
  hex, `FIND TEXT` shows all lines with a text, `CLOCK &` shows the time.
- `FORMAT 1 /S` makes another system disk, `BACKUP 0 1` copies a whole disk,
  `CHECK 0` looks for errors in the file tables (`/F` frees lost space, `/R` reads
  every sector).
- `MUNCH` (a maze full of dots and four spooks) and `BLOCKS` (falling blocks) are
  games for the video chip with music and sounds in three voices on the AY-3-8910.
  The screen panel shows the picture as soon as a game switches it on. Arrows,
  Space, P for a pause, M for music off and on, Q or BREAK to end. Esc shows the
  next text screen; the game waits meanwhile, unseen and silent.
- `BASIC` starts the BASIC interpreter, `BASIC NAME` runs `NAME.BAS`; see below.
- `TYPE README.TXT` describes the system calls for your own programs; `HELLO.ASM`
  is a short example. To change a program, go to the source disk with `1:` and
  type, for example, `EDIT MC` and `ASM MC`. The sources of the games are on
  drive 2, together with `VDP.ASM` and `AY.ASM`, small libraries for picture and
  music in your own.
- The disks have the format of Disk BASIC, so `LOAD` and `SAVE` work with them.
  Changes stay in memory until you save the disk.

While a sector is read or written, the other tasks wait (up to a fifth of a
second), and there is no memory protection between tasks. The sources are in
`crates/m6809-machine/taskdos/`; the disks are made from them at first use.

**BASIC in TaskDOS**

A classic BASIC with line numbers: lines with a number are stored, others run at
once. It has the usual commands (`RUN LIST NEW LOAD SAVE MERGE RENUM AUTO DEL EDIT
CONT TRON`) and statements, numbers with nine digits, texts, arrays, `DEF FN`,
`WHILE`, `ON ERROR`, `PRINT USING` and files. Beyond that:

- Graphics on the TMS9918A, 256 × 192 points: `SCREEN COLOR PSET LINE CIRCLE PAINT
  DRAW GPRINT`, and 32 sprites with `SPRITE$` and `PUT SPRITE`. `STICK(0)` and
  `STRIG(0)` read the arrows and the space bar.
- Sound on the AY-3-8910: `SOUND`, `NOISE` and `PLAY "T120O4L8CDE","..."` with up to
  three voices, which sound while the program goes on.
- Speech: `SAY "HELLO WORLD"` speaks English text, `SAY 27,7,45,53` single sounds.
- **From the editor**: `EDIT DEMO.BAS`, then Esc+R saves the program and runs it.
  After an error the cursor stands on the line that caused it. In `MC`, Enter runs
  a `.BAS` file.
- Drive 3 has 14 example programs and the manual (`TYPE 3:BASIC.TXT`): `HELLO GUESS
  TALK MUSIC SOUNDS PIANO CURVES HAT MAZE CLOCK DEMO CATCH PHONE SIEVE`. They are
  also in `crates/m6809-machine/taskdos/basic/`. Try `3:` and `BASIC DEMO`.

**Serial console (ACIA terminal)**

1. In **Setup**, choose **Microsoft BASIC (ACIA)**
2. Open the **Serial Terminal** panel (opens automatically)
3. Press **Run** — banner and `OK` appear in the terminal
4. Type a line (e.g. `PRINT 1+1`) and press Enter

This profile uses Grant Searle's port of Microsoft Extended Color BASIC with
the board's memory map: 32K RAM at `$0000`, `$8000-$9FFF` unmapped, the 6850
minimally decoded across `$A000-$BFFF` (status/control at even, data at odd
addresses), 16K ROM at `$C000`. The CPU runs at the board's 1.8432 MHz and the
ACIA at 115200 baud (÷16). Keywords are **uppercase**.

ROMs live under `crates/m6809-machine/roms/` and are embedded at compile time.
They are copyrighted by Microsoft / Tandy / Dragon Data; redistribute only if
you have the right to do so. Refresh copies with `scripts/fetch-roms.ps1`.
The NitrOS-9 disks under `crates/m6809-machine/disks/` are the unmodified 40-track
images of the official release 3.3.0 (`nos96809l1v030300coco2.zip`) of the
[NitrOS-9 project](https://sourceforge.net/projects/nitros9/). They contain
BASIC09, copyrighted by Motorola / Microware; the same restriction applies.

## Timing

Each machine runs at its own E clock: CoCo 2 894,886 Hz (14.31818 MHz / 16,
262 lines per field), Dragon 32 888,625 Hz (14.218 MHz / 16, 312 lines),
Microsoft BASIC SBC 1,843,200 Hz. The SAM speed pokes (`POKE 65495,0` /
`POKE 65497,0`) change the CPU rate while video, sound and tape stay in real
time. The run loop follows wall-clock time, so emulation speed and audio stay
in sync. Timing is instruction-granular: every instruction, interrupt entry
or wait quantum advances the devices by its exact cycle count.

## Video chip (TMS9918A)

Optional video display processor at `$FF70` (Setup → Video chip; the base address
can be changed), the chip of the TI-99/4A, MSX and ColecoVision. It has a picture
of its own beside the one of the MC6847: **VDG | VDP** in the screen panel chooses
between them, and the panel follows when a program switches the display on or off.
It works on every machine profile.

| Addr | Write | Read |
| --- | --- | --- |
| `$FF70` | byte into the video memory, address + 1 | byte from the video memory (read ahead), address + 1 |
| `$FF71` | two bytes: address (low, high + `$40` to write), or value, register + `$80` | status: bit 7 end of picture, 6 fifth sprite, 5 sprites touch, 0-4 number of the fifth sprite; clears bits 5-7 and the byte order of the address |

- Graphics 1, Graphics 2, Text and Multicolour mode, also the undocumented mixed
  modes; sprites of 8 or 16 pixels, magnified or not, at most four per line,
  early clock, collision and fifth-sprite flags
- 342 × 262 clocks per picture at 5.369318 MHz (59.92 Hz), drawn line by line, so
  changes in the middle of a picture are visible
- The interrupt output goes to CART* on the CoCo 2 and the Dragon (PIA1 CB1, FIRQ)
  and to /IRQ on the other machines
- Not emulated: the 4K memory mode, external video, and the loss of bytes when a
  program accesses the memory faster than the chip allows

## Speech (SP0256-AL2 / CTS256A-AL2)

Optional I/O block at `$FF50` (Setup → Speech), same style as the AY-3-8910:

| Addr | Write | Read |
| --- | --- | --- |
| `$FF50` | 6-bit allophone (ALD strobe; ignored while LRQ is busy) | status (same as `$FF51`) |
| `$FF51` | — | bit0 LRQ ready, bit1 SBY (standby) |
| `$FF52` | ASCII byte to the CTS256A-AL2 parallel port | last allophone sent by the CTS256 |
| `$FF53` | bit0 = 1: reset CTS256 + SP0256 (aborts speech, CTS reboots) | bit0 CTS busy, bit1 input FIFO full |

**SP0256-AL2** — LPC speech synthesizer (clean-room port of Joe Zbiciak's
model; every allophone renders bit-identically to MAME), ~10 kHz from a
3.12 MHz crystal, resampled to 44.1 kHz. Poll LRQ (`$FF51` bit 0) before
each allophone write to `$FF50`.

**CTS256A-AL2** — the real code-to-speech chip: its 4 KiB mask ROM runs on an
emulated TMS7041 (PIC7041) at 2.5 MHz (10 MHz crystal ÷ 4), wired like
schematic 2 of GI application note AN-0505D: parallel input, 2 KiB external
RAM (1792-byte text buffer + 256-byte allophone buffer), carriage-return-only
delimiter mode. The ROM's letter-to-sound rules turn English text into
allophones and feed the SP0256 over the LRQ → INT1 / ALD handshake. After
power-on or a reset it says “O.K.” (`OW PA1 PA3 KK1 EY PA3`), like the chip.

To speak from a program, write ASCII to `$FF52` and end each phrase with a
carriage return (`$0D`): the ROM speaks only after the CR. Lowercase,
digits (`123` is read digit by digit), `$` and punctuation are handled by the
ROM; ESC (`$1B`) discards pending text, backspace erases the last character.
Bytes wait in a 4 KiB FIFO and are strobed into the chip's input latch at the
pace the ROM accepts them (at least 450 µs apart, as the datasheet requires),
so a tight `STA $FF52` loop and slow writes produce identical speech.
`$FF53` bit 0 stays set while the chip boots and while text or allophones are
in flight; bit 1 means the FIFO is full and further bytes are dropped. As on
the real chip, a phrase longer than ~1.5 KB without a CR fills the buffer
and stalls until a reset.

Load the **SP0256 Speech** example, enable Speech, then **Run**. The Speech
panel shows LRQ/SBY, the CTS state with pending input/output and the recently
spoken allophones, and can send text through the CTS256 without the 6809
(`Speak` appends the CR).

Mask ROMs (`sp0256-al2.bin`, `cts256a.bin`) are General Instrument / Microchip
IP; fetch them with `scripts/fetch-roms.ps1` and redistribute only where you
have the right to do so. `al2.bin` is bit-reversed on load (public dump order).

## EPROM emulator (EPROM-EMU-NG)

[EPROM-EMU-NG](https://github.com/Kris-Sekula/EPROM-EMU-NG) by Kris Sekula is an
open hardware device that takes the place of an EPROM in a real computer: an Arduino
Nano fills a static RAM over USB and connects it to the EPROM socket. **File → Send to
EPROM emulator…** sends it what you have in 6809Emu:

- **Data**: the memory as the emulated CPU sees it (ROMs and cartridges included), or
  the program in the assembler editor. Unused bytes of a program become `$FF`; code
  outside the EPROM is reported and left out.
- **EPROM type**: 2716, 2732, 2764, 27128, 27256, 27512, 28C64 or 28C256, and the
  address at which the CPU of the target system sees it. By default the EPROM ends at
  `$FFFF`, where the 6809 looks for its vectors. The dialog shows where the CPU will
  start and warns if there is no reset vector.
- **In the device**: on request the image is also stored in the serial EEPROM of the
  device and loaded at power-on.

While the data is sent, the device holds the target system in reset. If the transfer
fails, it stays there, so a half-written EPROM never runs.

Good to know:

- Firmware 2.0 or later is needed (the 28C types need 2.0rc7 or later). The firmware
  itself is not part of 6809Emu; install it as described by the project above.
- The protocol has neither checksums nor a way to read the memory back. 6809Emu notices
  lost bytes by the delayed answer and sends the block again, but it cannot verify the
  contents.
- Opening the serial port restarts the Arduino, and its firmware then clears a byte of
  the image. So do not open the port with a terminal program after sending; if you did,
  send again.
- On Linux you need access to the serial port, usually by being in the group `dialout`.

## Prerequisites

- Rust (stable)
- Node.js 18+
- Windows: WebView2 (pre-installed on Windows 10+), MSVC Build Tools

## Development

```bash
npm install
npm run tauri:dev
```

Stop any running instance with `Ctrl+C` before restarting.

## Build

```bash
npm run build
cargo tauri build
```

## Project Structure

```
crates/m6809-core    — CPU, memory, execution engine
crates/m6809-asm     — Assembler and disassembler
crates/m6809-machine — CoCo 2 / Dragon 32 / MsBasic machines and chips
                       (PIA, SAM, VDG, ACIA, WD179x floppy controllers,
                       TMS9918A, AY-3-8910, SP0256, CTS256A/TMS7000)
crates/eprom-emu     — Protocol of the EPROM emulator EPROM-EMU-NG
src-tauri/           — Tauri backend and commands
src/                 — Svelte frontend
```

## HD6309 Quick Start

1. Select **HD6309** in the CPU dropdown. Like the real chip it starts in 6809
   emulation mode; `LDMD #$01` switches to native mode (faster timing,
   interrupts also stack W).
2. Load the **hd6309** assembler example.
3. Assemble and step through `TFM X+,Y+`, `MULD`, `DIVD`, `DIVQ`, `ADDR W,D`,
   `AIM`/`OIM`/`EIM` and `LDBT`/`STBT`; the results land at `$0800-$0811`
   (listed in the example header).

HD6309 syntax in the assembler:

- `AIM #$F0,<$20` / `OIM #$0F,$1234` / `TIM #$80,5,X` — immediate first, then
  the address (direct, extended or indexed)
- `ADDR src,dst` (also `ADCR SUBR SBCR ANDR ORR EORR CMPR`, `TFR`, `EXG`):
  `dst = dst OP src`; registers `D X Y U S PC W V A B CC DP 0 E F`. As on the
  chip, the destination decides the size: an 8-bit destination takes the low
  byte of a 16-bit source (`ADDR X,A`), a 16-bit one promotes A/B to D, E/F
  to W, CC to `$00:CC` and DP to `DP:$00`
- `DIVD #n` divides D by a signed byte (B = quotient, A = remainder), `DIVQ`
  divides Q = D:W (W = quotient, D = remainder), `MULD` puts D × operand in Q
- `BAND reg,srcbit,dstbit,<addr` (also `BIAND BOR BIOR BEOR BIEOR LDBT`):
  memory bit → bit of `CC`/`A`/`B`; `STBT` copies the register bit to memory
- `TFM X+,Y+` / `X-,Y-` / `X+,Y` / `X,Y+` with `D X Y U S`, W = byte count;
  an interrupt can be taken after every byte, RTI resumes the transfer
- 6309 indexed modes: `,W` `n,W` `,W++` `,--W` `E,X` `F,X` `W,X` (and `[...]`)
- Illegal opcodes, illegal index postbytes (`[,-R]`) and division by zero
  trap through `$FFF0` and set MD bit 6/7; a handler tests and clears them
  with `BITMD #$40` / `BITMD #$80`. `NEGW`, `ASRW` and `ASLW` (MAME-only
  opcodes that trap on real chips) are rejected by the assembler.

Flags and cycle counts follow real HD6309 silicon (Atkinson's reference and
hoglet67's logic-analyser verified 6809Decoder) where it differs from MAME.

## Releases (GitHub Actions)

Automated builds run on every version tag (`v*`). The text of the release is the
section of that version in `CHANGELOG.md` (`## 0.2.0`), so write it first. The release
stays a draft until the installers of all platforms are uploaded and the tests have
passed; if something fails, repeat the failed jobs or delete the draft.

### One-command release (recommended)

```powershell
# Windows: bumps version files, commits, tags v0.2.0, pushes → Actions builds installers
npm run release -- -Version 0.2.0
```

```bash
# macOS / Linux
./scripts/release.sh 0.2.0
```

### Manual / UI

1. **Actions → Release → Run workflow** and enter a version, or  
2. Create and push a tag:

```bash
git tag -a v0.2.0 -m "Release v0.2.0"
git push origin v0.2.0
```

Artifacts (Windows `.msi`/`.exe`, macOS `.dmg`, Linux `.AppImage`/`.deb`) appear on the
[Releases](https://github.com/antibyte/6809Emu/releases) page when the workflow finishes.

## In-App Updates

Installed builds check [GitHub Releases](https://github.com/antibyte/6809Emu/releases)
for updates (silent check ~2s after start, and via **Help → Check for updates…**).

When a newer version is available, a dialog offers install with progress; on confirm
the update is downloaded, signature-verified, installed, and the app restarts.

### Release signing (required for updates)

Tauri signs update artifacts. Without the private key, release builds that produce
updater packages will fail.

1. Generate keys once (re-generate only if the key is lost):

```powershell
# empty password is OK for CI; a password is recommended for local keys
$env:CI = "true"
npx tauri signer generate -w $env:USERPROFILE\.tauri\6809emu.key -f --ci
```

2. Put the **public** key contents into `src-tauri/tauri.conf.json` → `plugins.updater.pubkey`
   (already configured for this project).

3. Add GitHub repository secrets (Settings → Secrets and variables → Actions):

| Secret | Value |
| --- | --- |
| `TAURI_SIGNING_PRIVATE_KEY` | Full contents of `6809emu.key` (or the private key string printed by the CLI) |
| `TAURI_SIGNING_PRIVATE_KEY_PASSWORD` | Password if the key has one; omit or leave empty otherwise |

4. Ship a release as usual (`npm run release`). The workflow uploads installers
   plus `latest.json` and `.sig` files used by the in-app updater.

**Important:** If you lose the private key, existing installs cannot verify new updates
until users reinstall from a full installer signed with a new key pair (and you update
`pubkey` in the app).

### Local signed build (optional)

```powershell
$env:TAURI_SIGNING_PRIVATE_KEY_PATH = "$env:USERPROFILE\.tauri\6809emu.key"
# $env:TAURI_SIGNING_PRIVATE_KEY_PASSWORD = "..."  # if set
npm run tauri build
```

## License

MIT
