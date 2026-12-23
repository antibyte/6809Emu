mod ay38910;
mod basic_rom;
mod board_pia;
mod board_sound;
mod cassette;
mod coco2;
mod disk_controller;
mod floppy_sound;
mod disk_image;
mod dragon32;
mod keyboard;
mod machine_io;
mod mc6850;
mod peripherals;
mod pia6821;
mod printer;
mod cts256;
mod sam;
mod sp0256;
mod speech;
mod speech_rom;
mod taskdos;
mod tms7000;
mod vdg;
mod vdp;
mod video;
mod wd179x;

use m6809_core::{Emulator, IoRegisterView, LoadConfig, MemoryIo};
use serde::{Deserialize, Serialize};

pub use ay38910::{
    Ay38910, AyConfig, AyStateDto, AUDIO_SAMPLE_RATE, DEFAULT_CHIP_CLOCK_HZ, HOST_CLOCK_HZ,
};
pub use basic_rom::{firmware_info, FirmwareInfo, FirmwareRegion};
pub use coco2::Coco2Machine;
pub use disk_controller::{DiskStateDto, DriveStateDto};
pub use disk_image::{DiskImage, ImageFormat};
pub use dragon32::Dragon32Machine;
pub use machine_io::MachineContainer;
pub use mc6850::{AciaConfig, AciaTerminalDto, Acia6850};
pub use peripherals::{CartridgeStateDto, CassetteStateDto};
pub use pia6821::{Pia6821, PiaConfig, PiaStateDto};
pub use speech::{SpeechBox, SpeechConfig, SpeechStateDto};
pub use vdp::{Vdp, VdpConfig, VDP_DEFAULT_BASE};
pub use video::{VdpFrameDto, VideoFrameDto};

pub fn machine_video_frame(emu: &Emulator) -> Option<VideoFrameDto> {
    video::video_frame(emu)
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum MachineKind {
    Bare,
    Coco2,
    Dragon32,
    /// Grant Searle SBC: Microsoft Extended BASIC, console via 6850 ACIA.
    MsBasic,
}

impl MachineKind {
    pub fn id(self) -> &'static str {
        match self {
            Self::Bare => "bare",
            Self::Coco2 => "coco2",
            Self::Dragon32 => "dragon32",
            Self::MsBasic => "ms_basic",
        }
    }

    pub fn from_id(id: &str) -> Option<Self> {
        match id {
            "bare" => Some(Self::Bare),
            "coco2" => Some(Self::Coco2),
            "dragon32" => Some(Self::Dragon32),
            "ms_basic" => Some(Self::MsBasic),
            _ => None,
        }
    }
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct MachineInfo {
    pub kind: MachineKind,
    pub name: String,
    pub load_addr: u16,
    pub reset_pc: u16,
    pub description: String,
}

pub fn list_machines() -> Vec<MachineInfo> {
    let coco_fw = firmware_info(MachineKind::Coco2);
    let dgn_fw = firmware_info(MachineKind::Dragon32);
    let msb_fw = firmware_info(MachineKind::MsBasic);
    vec![
        MachineInfo {
            kind: MachineKind::Bare,
            name: "Bare Metal".into(),
            load_addr: 0x0100,
            reset_pc: 0x0100,
            description: "Flat 64 KB RAM, no I/O mapping.".into(),
        },
        MachineInfo {
            kind: MachineKind::Coco2,
            name: "TRS-80 CoCo 2".into(),
            // $0100-$0111 hold BASIC's RAM interrupt vectors; $0E00 is free RAM.
            load_addr: 0x0E00,
            reset_pc: coco_fw.reset_pc,
            description: format!(
                "CoCo 2 with PIA/SAM/VDG and {} ($8000/$A000).",
                coco_fw.name
            ),
        },
        MachineInfo {
            kind: MachineKind::Dragon32,
            name: "Dragon 32".into(),
            load_addr: 0x0E00,
            reset_pc: dgn_fw.reset_pc,
            description: format!(
                "Dragon 32 with PIA/SAM/VDG and {} ($8000).",
                dgn_fw.name
            ),
        },
        MachineInfo {
            kind: MachineKind::MsBasic,
            name: "Microsoft BASIC (ACIA)".into(),
            load_addr: 0x0100,
            reset_pc: msb_fw.reset_pc,
            description: format!(
                "Grant Searle SBC: {} at $C000, 6850 ACIA at $A000.",
                msb_fw.name
            ),
        },
    ]
}

pub fn create_io(kind: MachineKind) -> Option<Box<dyn MemoryIo>> {
    Some(Box::new(MachineContainer::new(kind)))
}

pub fn machine_container(emu: &m6809_core::Emulator) -> Option<&MachineContainer> {
    emu.memory
        .io
        .as_ref()?
        .as_any()
        .downcast_ref::<MachineContainer>()
}

pub fn machine_container_mut(emu: &mut m6809_core::Emulator) -> Option<&mut MachineContainer> {
    emu.memory
        .io
        .as_mut()?
        .as_any_mut()
        .downcast_mut::<MachineContainer>()
}

pub fn get_acia_config(emu: &m6809_core::Emulator) -> AciaConfig {
    machine_container(emu)
        .map(|c| c.acia_config())
        .unwrap_or_default()
}

pub fn set_acia_config(emu: &mut m6809_core::Emulator, config: AciaConfig) {
    if let Some(c) = machine_container_mut(emu) {
        c.set_acia_config(config);
    }
}

pub fn get_acia_terminal(emu: &m6809_core::Emulator) -> AciaTerminalDto {
    machine_container(emu)
        .map(|c| c.acia_terminal())
        .unwrap_or(AciaTerminalDto {
            tx_text: String::new(),
            rdrf: false,
            tdre: true,
            irq: false,
        })
}

pub fn clear_acia_terminal(emu: &m6809_core::Emulator) {
    if let Some(c) = machine_container(emu) {
        c.clear_acia_terminal();
    }
}

pub fn acia_send_input(emu: &m6809_core::Emulator, text: &str) {
    if let Some(c) = machine_container(emu) {
        c.acia_send_input(text);
    }
}

pub fn get_pia_config(emu: &m6809_core::Emulator) -> Option<PiaConfig> {
    machine_container(emu).and_then(|c| c.pia_config())
}

pub fn set_pia_config(emu: &mut m6809_core::Emulator, config: PiaConfig) {
    if let Some(c) = machine_container_mut(emu) {
        c.set_pia_config(config);
    }
}

pub fn get_pia_state(emu: &m6809_core::Emulator) -> Option<PiaStateDto> {
    machine_container(emu).and_then(|c| c.pia_state())
}

pub fn set_pia_input(emu: &m6809_core::Emulator, port: &str, bit: u8, on: bool) {
    if let Some(c) = machine_container(emu) {
        c.set_pia_input(port, bit, on);
    }
}

// ---- AY-3-8910 helpers ----

pub fn get_ay_config(emu: &m6809_core::Emulator) -> AyConfig {
    machine_container(emu).map(|c| c.ay_config()).unwrap_or_default()
}

pub fn set_ay_config(emu: &mut m6809_core::Emulator, config: AyConfig) {
    if let Some(c) = machine_container_mut(emu) {
        c.set_ay_config(config);
    }
}

pub fn get_ay_state(emu: &m6809_core::Emulator) -> Option<AyStateDto> {
    let c = machine_container(emu)?;
    if c.ay_config().enabled {
        Some(c.ay_state())
    } else {
        None
    }
}

pub fn ay_set_port_input(emu: &m6809_core::Emulator, port: char, value: u8) {
    if let Some(c) = machine_container(emu) {
        c.ay_set_port_input(port, value);
    }
}

pub fn ay_drain_audio(emu: &mut m6809_core::Emulator) -> Vec<f32> {
    match machine_container_mut(emu) {
        Some(c) => c.ay_drain_audio(),
        None => Vec::new(),
    }
}

pub fn ay_fill_audio(emu: &mut m6809_core::Emulator, target_samples: usize) {
    if let Some(c) = machine_container_mut(emu) {
        c.ay_fill_audio_to(target_samples);
    }
}

/// Render exactly `count` continuous samples for wall-clock playback.
pub fn ay_take_samples(emu: &mut m6809_core::Emulator, count: usize) -> Vec<f32> {
    match machine_container_mut(emu) {
        Some(c) => c.ay_take_samples(count),
        None => Vec::new(),
    }
}

// ---- SP0256 / CTS256 speech helpers ----

pub fn get_speech_config(emu: &m6809_core::Emulator) -> SpeechConfig {
    machine_container(emu)
        .map(|c| c.speech_config())
        .unwrap_or_default()
}

pub fn set_speech_config(emu: &mut m6809_core::Emulator, config: SpeechConfig) {
    if let Some(c) = machine_container_mut(emu) {
        c.set_speech_config(config);
    }
}

pub fn get_speech_state(emu: &m6809_core::Emulator) -> Option<SpeechStateDto> {
    let c = machine_container(emu)?;
    if c.speech_config().enabled {
        Some(c.speech_state())
    } else {
        None
    }
}

pub fn speech_say_text(emu: &mut m6809_core::Emulator, text: &str) {
    if let Some(c) = machine_container_mut(emu) {
        c.speech_say_text(text);
    }
}

pub fn speech_drain_audio(emu: &mut m6809_core::Emulator) -> Vec<f32> {
    match machine_container_mut(emu) {
        Some(c) => c.speech_drain_audio(),
        None => Vec::new(),
    }
}

/// Render exactly `count` continuous speech samples (tests / catch-up).
pub fn speech_take_samples(emu: &mut m6809_core::Emulator, count: usize) -> Vec<f32> {
    match machine_container_mut(emu) {
        Some(c) => c.speech_take_samples(count),
        None => Vec::new(),
    }
}

/// Run the speech chip until idle (paused catch-up so an utterance is heard).
pub fn speech_run_until_idle(emu: &mut m6809_core::Emulator, max_samples: usize) {
    if let Some(c) = machine_container_mut(emu) {
        c.speech_run_until_idle(max_samples);
    }
}

/// Paused catch-up: render until idle and return every sample generated.
pub fn speech_run_until_idle_collect(
    emu: &mut m6809_core::Emulator,
    max_samples: usize,
) -> Vec<f32> {
    machine_container_mut(emu)
        .map(|c| c.speech_run_until_idle_collect(max_samples))
        .unwrap_or_default()
}

/// CTS256A "O.K." greeting after reset on/off.
pub fn set_speech_greeting(emu: &mut m6809_core::Emulator, on: bool) {
    if let Some(c) = machine_container_mut(emu) {
        c.set_speech_greeting(on);
    }
}

// ---- TMS9918A helpers ----

pub fn get_vdp_config(emu: &Emulator) -> VdpConfig {
    machine_container(emu).map(|c| c.vdp().config()).unwrap_or_default()
}

pub fn set_vdp_config(emu: &mut Emulator, config: VdpConfig) {
    if let Some(c) = machine_container_mut(emu) {
        c.set_vdp_config(config);
    }
}

/// The last complete picture of the VDP (`None` while it is not plugged in).
pub fn vdp_frame(emu: &Emulator) -> Option<VdpFrameDto> {
    machine_container(emu)?.vdp().frame().map(VdpFrameDto::from)
}

/// The VDP is plugged in and shows a picture.
pub fn vdp_display_on(emu: &Emulator) -> bool {
    machine_container(emu).is_some_and(|c| c.vdp().display_on())
}

// ---- CoCo / Dragon board peripherals ----

/// Board sound (6-bit DAC / single-bit sound) at `AUDIO_SAMPLE_RATE` since the last drain.
pub fn board_drain_audio(emu: &mut Emulator) -> Vec<f32> {
    match machine_container_mut(emu) {
        Some(c) => c.board_drain_audio(),
        None => Vec::new(),
    }
}

/// Mechanical sounds of the disk drives since the last drain, as long as the board
/// sound of the same time. Empty on machines without disk drives.
pub fn disk_drain_audio(emu: &Emulator) -> Vec<f32> {
    machine_container(emu).map(|c| c.disk_drain_audio()).unwrap_or_default()
}

/// Joystick `port` 0 = right, 1 = left; axes 0..63.
pub fn machine_set_joystick(emu: &Emulator, port: usize, x: u8, y: u8, button: bool) {
    if let Some(c) = machine_container(emu) {
        c.set_joystick(port, x.min(63), y.min(63), button);
    }
}

pub fn cassette_insert(emu: &Emulator, name: String, data: Vec<u8>) -> Option<CassetteStateDto> {
    machine_container(emu)?.cassette_insert(name, data)
}

pub fn cassette_eject(emu: &Emulator) -> Option<CassetteStateDto> {
    machine_container(emu)?.cassette_eject()
}

pub fn cassette_rewind(emu: &Emulator) -> Option<CassetteStateDto> {
    machine_container(emu)?.cassette_rewind()
}

pub fn cassette_state(emu: &Emulator) -> Option<CassetteStateDto> {
    machine_container(emu)?.cassette_state()
}

/// The CSAVE output as a .CAS image.
pub fn cassette_recording(emu: &Emulator) -> Vec<u8> {
    machine_container(emu)
        .map(|c| c.cassette_recording())
        .unwrap_or_default()
}

/// The first `length` bytes of the recording are stored in a file.
pub fn cassette_mark_saved(emu: &Emulator, length: usize) -> Option<CassetteStateDto> {
    machine_container(emu)?.cassette_mark_saved(length)
}

/// Put the recording into the deck as the tape to play.
pub fn cassette_use_recording(emu: &Emulator) -> Option<CassetteStateDto> {
    machine_container(emu)?.cassette_use_recording()
}

/// The machine's state is stored in a session file: closing it now loses
/// neither disk changes nor the tape recording.
pub fn mark_session_saved(emu: &Emulator) {
    if let Some(c) = machine_container(emu) {
        c.mark_session_saved();
    }
}

/// Take (and clear) the printer output (LLIST / PRINT #-2).
pub fn printer_take_output(emu: &Emulator) -> String {
    machine_container(emu)
        .map(|c| c.printer_take_output())
        .unwrap_or_default()
}

/// Insert a ROM cartridge and cold-start the machine (as plugging one in does).
pub fn cartridge_insert(
    emu: &mut Emulator,
    name: String,
    data: Vec<u8>,
    autostart: bool,
) -> Option<CartridgeStateDto> {
    let state = machine_container(emu)?.cartridge_insert(name, data, autostart);
    cold_start(emu);
    state
}

/// Remove the cartridge and cold-start the machine.
pub fn cartridge_eject(emu: &mut Emulator) -> Option<CartridgeStateDto> {
    let state = machine_container(emu)?.cartridge_eject();
    cold_start(emu);
    state
}

pub fn cartridge_state(emu: &Emulator) -> Option<CartridgeStateDto> {
    machine_container(emu)?.cartridge_state()
}

/// Reset the way switching the machine on does: BASIC initialises itself (and
/// the ROM in the cartridge slot) instead of resuming at its warm start.
fn cold_start(emu: &mut Emulator) {
    /// `RSTFLG` of Color BASIC and Dragon BASIC: $55 = warm start.
    const WARM_START_FLAG: usize = 0x0071;
    emu.memory.ram[WARM_START_FLAG] = 0;
    emu.reset();
}

// ---- floppy disks ----

const NO_DISK_BOARD: &str = "This machine profile has no floppy disk controller";
const NO_DISK: &str = "There is no disk in this drive";

/// Emulated time after which BASIC waits for input following a cold start.
const BASIC_READY_MS: u32 = 1_500;

pub fn disk_state(emu: &Emulator) -> Option<DiskStateDto> {
    let c = machine_container(emu)?;
    let mut state = c.with_disk(|d| d.state())?;
    state.hides_ay = c.disk_hides_ay();
    Some(state)
}

fn disk_state_or_error(emu: &Emulator) -> Result<DiskStateDto, String> {
    disk_state(emu).ok_or_else(|| NO_DISK_BOARD.to_string())
}

/// Plug the disk controller into the cartridge slot (replacing a ROM
/// cartridge) or take it out, and cold-start the machine. The disks stay in
/// their drives.
pub fn disk_set_controller(emu: &mut Emulator, on: bool) -> Result<DiskStateDto, String> {
    machine_container(emu)
        .and_then(|c| c.plug_disk_controller(on))
        .ok_or(NO_DISK_BOARD)?;
    cold_start(emu);
    disk_state_or_error(emu)
}

/// Put a disk into a drive. Without a controller this also plugs that in and
/// cold-starts the machine.
fn put_disk(emu: &mut Emulator, drive: usize, disk: DiskImage) -> Result<DiskStateDto, String> {
    let state = disk_state_or_error(emu)?;
    if drive >= state.drives.len() {
        return Err(format!("There is no drive {drive}"));
    }
    machine_container(emu).and_then(|c| c.with_disk(|d| d.insert(drive, Some(disk))));
    if state.controller {
        disk_state_or_error(emu)
    } else {
        disk_set_controller(emu, true)
    }
}

/// Insert a disk image file (JVC / DSK, VDK, DMK).
pub fn disk_insert(
    emu: &mut Emulator,
    drive: usize,
    name: String,
    file: &[u8],
) -> Result<DiskStateDto, String> {
    put_disk(emu, drive, DiskImage::load(name, file)?)
}

/// Insert a new disk: formatted for Disk BASIC, or as it comes from the shop.
pub fn disk_insert_blank(
    emu: &mut Emulator,
    drive: usize,
    name: String,
    formatted: bool,
) -> Result<DiskStateDto, String> {
    let disk = if formatted {
        DiskImage::blank_formatted(name)
    } else {
        DiskImage::unformatted(name)
    };
    put_disk(emu, drive, disk)
}

pub fn disk_eject(emu: &Emulator, drive: usize) -> Result<DiskStateDto, String> {
    machine_container(emu)
        .and_then(|c| c.with_disk(|d| d.insert(drive, None)))
        .ok_or(NO_DISK_BOARD)?;
    disk_state_or_error(emu)
}

/// Run `f` on the disk in `drive`.
fn with_disk<R>(
    emu: &Emulator,
    drive: usize,
    f: impl FnOnce(&mut DiskImage) -> R,
) -> Result<R, String> {
    machine_container(emu)
        .and_then(|c| c.with_disk(|d| d.disk_mut(drive).map(f)))
        .ok_or(NO_DISK_BOARD)?
        .ok_or_else(|| NO_DISK.to_string())
}

pub fn disk_write_protect(emu: &Emulator, drive: usize, on: bool) -> Result<DiskStateDto, String> {
    with_disk(emu, drive, |d| d.write_protected = on)?;
    disk_state_or_error(emu)
}

/// Contents of a disk as an image file.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct DiskExport {
    pub file: Vec<u8>,
    /// File type: the original one, or DMK if that cannot hold the disk.
    pub format: String,
    /// Pass it to [`disk_mark_saved`] once the file is written.
    pub revision: u64,
}

pub fn disk_export(emu: &Emulator, drive: usize) -> Result<DiskExport, String> {
    with_disk(emu, drive, |d| {
        let (file, format) = d.export();
        DiskExport {
            file,
            format: format.extension().to_string(),
            revision: d.revision(),
        }
    })
}

/// The export with this `revision` is stored in a file.
pub fn disk_mark_saved(
    emu: &Emulator,
    drive: usize,
    revision: u64,
) -> Result<DiskStateDto, String> {
    with_disk(emu, drive, |d| d.mark_saved(revision))?;
    disk_state_or_error(emu)
}

/// Restart the CoCo 2 with `disks` in their drives; `DOS` boots drive 0.
fn boot_disks(emu: &mut Emulator, disks: Vec<(usize, DiskImage)>) -> Result<DiskStateDto, String> {
    let c = machine_container(emu).ok_or(NO_DISK_BOARD)?;
    for (drive, disk) in disks {
        c.with_disk(|d| d.insert(drive, Some(disk)));
    }
    let state = disk_set_controller(emu, true)?;
    if let Some(c) = machine_container_mut(emu) {
        c.type_later(BASIC_READY_MS, "DOS\n");
    }
    Ok(state)
}

/// Start NitrOS-9 on the CoCo 2: fresh copies of the two disks that come with
/// the emulator go into drives 0 and 1.
pub fn disk_start_os9(emu: &mut Emulator) -> Result<DiskStateDto, String> {
    if current_kind(emu) != MachineKind::Coco2 {
        return Err("OS-9 needs the CoCo 2 profile".into());
    }
    let disks = ["nitros9-1", "nitros9-2"]
        .map(disk_controller::builtin_disk)
        .into_iter()
        .collect::<Option<Vec<_>>>()
        .ok_or("Built-in disk image is damaged")?;
    boot_disks(emu, disks.into_iter().enumerate().collect())
}

/// Start TaskDOS on the CoCo 2 from a fresh system disk in drive 0. The disks
/// in the other drives stay; if one of them is empty, it gets the disk with the
/// sources of the programs (1) or of the games (2), or BASIC programs (3).
/// The VDP, the AY-3-8910 and the speech synthesizer are plugged in where the
/// kernel looks for them.
pub fn disk_start_taskdos(emu: &mut Emulator) -> Result<DiskStateDto, String> {
    if current_kind(emu) != MachineKind::Coco2 {
        return Err("TaskDOS needs the CoCo 2 profile".into());
    }
    let mut disks = vec![(0, "TaskDOS.dsk", taskdos::system_disk()?)];
    let drives = disk_state_or_error(emu)?.drives;
    if !drives[1].loaded {
        disks.push((1, "TaskDOS-Source.dsk", taskdos::source_disk()?));
    }
    if !drives[2].loaded {
        disks.push((2, "TaskDOS-Games.dsk", taskdos::games_disk()?));
    }
    if !drives[3].loaded {
        disks.push((3, "TaskDOS-Basic.dsk", taskdos::basic_disk()?));
    }
    let disks = disks
        .into_iter()
        .map(|(drive, name, file)| Ok((drive, DiskImage::load(name.into(), &file)?)))
        .collect::<Result<Vec<_>, String>>()?;
    set_vdp_config(emu, VdpConfig { enabled: true, ..VdpConfig::default() });
    set_ay_config(
        emu,
        AyConfig { enabled: true, base_addr: taskdos::AY_BASE, ..AyConfig::default() },
    );
    set_speech_config(
        emu,
        SpeechConfig {
            enabled: true,
            base_addr: taskdos::SPEECH_BASE,
            cts_enabled: true,
            ..get_speech_config(emu)
        },
    );
    boot_disks(emu, disks)
}

/// Drive a control line of the bare-metal 6821 ("ca1" | "ca2" | "cb1" | "cb2").
pub fn set_pia_control_line(emu: &Emulator, line: &str, level: bool) {
    if let Some(c) = machine_container(emu) {
        c.set_pia_control_line(line, level);
    }
}

pub fn restore_io(kind_id: &str, state: &serde_json::Value) -> Option<Box<dyn MemoryIo>> {
    let kind = MachineKind::from_id(kind_id)?;
    let mut io = create_io(kind)?;
    io.restore(state);
    Some(io)
}

pub fn current_kind(emu: &Emulator) -> MachineKind {
    emu.memory
        .io
        .as_ref()
        .and_then(|io| MachineKind::from_id(io.kind_id()))
        .unwrap_or(MachineKind::Bare)
}

pub fn apply_machine(emu: &mut Emulator, kind: MachineKind) -> LoadConfig {
    let info = list_machines()
        .into_iter()
        .find(|m| m.kind == kind)
        .expect("machine info");

    emu.memory.io = create_io(kind);
    emu.memory.reset(true);

    let reset_pc = match kind {
        MachineKind::Bare => info.reset_pc,
        MachineKind::Coco2 | MachineKind::Dragon32 | MachineKind::MsBasic => {
            basic_rom::install_firmware(&mut emu.memory.ram, kind, info.reset_pc)
        }
    };

    let config = LoadConfig {
        load_addr: info.load_addr,
        reset_pc,
    };
    emu.memory.config = config.clone();
    // Vectors already written by firmware install; re-assert reset vector.
    if kind != MachineKind::Bare {
        emu.memory.ram[0xFFFE] = (reset_pc >> 8) as u8;
        emu.memory.ram[0xFFFF] = (reset_pc & 0xFF) as u8;
    } else {
        emu.memory.write16(0xFFFE, reset_pc);
    }
    emu.cpu.breakpoints.clear();
    emu.memory.clear_all_watchpoints();
    emu.reset();
    config
}

/// Inject a host keyboard event into the active CoCo/Dragon matrix.
pub fn machine_host_key(emu: &mut Emulator, code: &str, down: bool) {
    machine_host_key_event(emu, code, None, down);
}

/// Inject a host keyboard event with the typed character (`KeyboardEvent.key`),
/// so the matrix can map characters independent of the host keyboard layout.
pub fn machine_host_key_event(emu: &mut Emulator, code: &str, key: Option<&str>, down: bool) {
    if let Some(c) = machine_container_mut(emu) {
        c.host_key_event(code, key, down);
    }
}

/// Clear all keys on the active machine keyboard matrix.
pub fn machine_clear_keys(emu: &mut Emulator) {
    if let Some(c) = machine_container_mut(emu) {
        c.clear_keys();
    }
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct MachineStateDto {
    pub kind: MachineKind,
    pub io_registers: Vec<IoRegisterView>,
    pub acia: AciaConfig,
    pub pia: Option<PiaConfig>,
    #[serde(default)]
    pub ay: AyConfig,
    #[serde(default)]
    pub speech: SpeechConfig,
    #[serde(default)]
    pub vdp: VdpConfig,
    #[serde(default)]
    pub firmware: Option<FirmwareInfo>,
}

pub fn machine_state(emu: &Emulator) -> MachineStateDto {
    let kind = current_kind(emu);
    let io_registers = emu
        .memory
        .io
        .as_ref()
        .map(|io| io.io_registers())
        .unwrap_or_default();
    let acia = get_acia_config(emu);
    let pia = get_pia_config(emu);
    let ay = get_ay_config(emu);
    let speech = get_speech_config(emu);
    let vdp = get_vdp_config(emu);
    let firmware = if kind == MachineKind::Bare {
        None
    } else {
        Some(firmware_info(kind))
    };
    MachineStateDto {
        kind,
        io_registers,
        acia,
        pia,
        ay,
        speech,
        vdp,
        firmware,
    }
}

pub fn restore_machine_io(emu: &mut Emulator, kind_id: &str, state: &serde_json::Value) {
    emu.memory.io = restore_io(kind_id, state);
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Write to a VDP register through the ports.
    fn vdp_register(emu: &mut Emulator, number: u8, value: u8) {
        emu.memory.write8(VDP_DEFAULT_BASE + 1, value);
        emu.memory.write8(VDP_DEFAULT_BASE + 1, 0x80 | number);
    }

    fn plug_vdp(emu: &mut Emulator) {
        set_vdp_config(emu, VdpConfig { enabled: true, ..VdpConfig::default() });
    }

    /// The interrupt of the VDP arrives through CART* (PIA1 CB1) as /FIRQ.
    #[test]
    fn vdp_interrupts_the_coco_through_the_cartridge_line() {
        for kind in [MachineKind::Coco2, MachineKind::Dragon32] {
            let mut emu = Emulator::new();
            apply_machine(&mut emu, kind);
            assert!(vdp_frame(&emu).is_none());
            assert_eq!(emu.memory.read8(VDP_DEFAULT_BASE + 1), 0xFF);
            plug_vdp(&mut emu);
            emu.memory.write8(0xFF23, 0x05); // CB1: falling edge, interrupt on
            vdp_register(&mut emu, 1, 0xE0);
            let mut firq = 0;
            // Two pictures of 57 x 262 cycles each.
            for _ in 0..2 * 57 * 262 {
                let io = emu.memory.io.as_mut().unwrap();
                io.tick(1);
                assert!(!io.poll_irq());
                if io.poll_firq() {
                    firq += 1;
                    assert_eq!(emu.memory.read8(VDP_DEFAULT_BASE + 1) & 0x80, 0x80);
                    emu.memory.read8(0xFF22); // acknowledge at the PIA as well
                }
            }
            assert_eq!(firq, 2, "{kind:?}");
        }
    }

    #[test]
    fn vdp_interrupts_a_bare_machine_directly() {
        let mut emu = Emulator::new();
        apply_machine(&mut emu, MachineKind::Bare);
        plug_vdp(&mut emu);
        vdp_register(&mut emu, 1, 0xE0);
        let io = emu.memory.io.as_mut().unwrap();
        io.tick(20_000);
        assert!(io.poll_irq());
        emu.memory.read8(VDP_DEFAULT_BASE + 1);
        assert!(!emu.memory.io.as_mut().unwrap().poll_irq());
    }

    #[test]
    fn vdp_picture_follows_the_registers() {
        let mut emu = Emulator::new();
        apply_machine(&mut emu, MachineKind::Bare);
        plug_vdp(&mut emu);
        let off = vdp_frame(&emu).unwrap();
        assert_eq!((off.mode.as_str(), off.display_on), ("off", false));
        vdp_register(&mut emu, 1, 0xD0);
        assert!(vdp_display_on(&emu));
        let on = vdp_frame(&emu).unwrap();
        assert_eq!((on.mode.as_str(), on.cols, on.rows), ("Text", 40, 24));
        assert_ne!(on.hash, off.hash);
        assert_eq!((on.width, on.height, on.palette.len()), (320, 240, 16));
        assert_eq!(on.pixels.len(), 320 * 240 / 3 * 4);
        // All eight registers, the status and the data port are on the I/O panel.
        let views = machine_state(&emu).io_registers;
        assert_eq!(views.iter().filter(|r| r.name.starts_with("VDP")).count(), 10);
    }

    #[test]
    fn coco2_io_read_pia() {
        let mut emu = Emulator::new();
        apply_machine(&mut emu, MachineKind::Coco2);
        let v = emu.memory.read8(0xFF00);
        assert_eq!(v, 0x00);
    }

    #[test]
    fn coco2_loads_microsoft_basic_and_reset_vector() {
        let mut emu = Emulator::new();
        let cfg = apply_machine(&mut emu, MachineKind::Coco2);
        assert_eq!(cfg.reset_pc, 0xA027);
        assert_eq!(emu.cpu.pc, 0xA027);
        assert_eq!(emu.memory.read16(0xFFFE), 0xA027);
        // Color BASIC signature region + Extended BASIC present
        assert_ne!(emu.memory.read8(0xA000), 0x00);
        assert_ne!(emu.memory.read8(0x8000), 0x00);
        // ROM write-protect
        emu.memory.write8(0xA000, 0x00);
        assert_ne!(emu.memory.read8(0xA000), 0x00);
    }

    #[test]
    fn coco2_keyboard_defaults_no_keys() {
        let mut emu = Emulator::new();
        apply_machine(&mut emu, MachineKind::Coco2);
        // Configure PIA0 data access, DDRB all outputs, DDRA all inputs
        emu.memory.write8(0xFF01, 0x00);
        emu.memory.write8(0xFF00, 0x00); // DDRA inputs
        emu.memory.write8(0xFF01, 0x04);
        emu.memory.write8(0xFF03, 0x00);
        emu.memory.write8(0xFF02, 0xFF); // DDRB outputs
        emu.memory.write8(0xFF03, 0x04);
        emu.memory.write8(0xFF02, 0x00); // select all columns
        // No keys → rows high
        // PA7 is the joystick comparator; the keyboard rows are PA0-PA6.
        assert_eq!(emu.memory.read8(0xFF00) & 0x7F, 0x7F);
    }

    #[test]
    fn coco2_basic_prints_banner() {
        let mut emu = Emulator::new();
        apply_machine(&mut emu, MachineKind::Coco2);
        // Run cold start long enough to reach READY/OK prompt.
        for _ in 0..2_000_000 {
            emu.step();
            if emu.cpu.halted {
                break;
            }
        }
        let frame = machine_video_frame(&emu).expect("frame");
        let screen: String = frame.rows_text.join("");
        let upper = screen.to_ascii_uppercase();
        assert!(
            upper.contains("BASIC") || upper.contains("OK") || upper.contains("MICROSOFT"),
            "expected BASIC banner on screen, got: {screen:?}"
        );
    }

    #[test]
    fn dragon32_loads_basic_and_reset_vector() {
        let mut emu = Emulator::new();
        let cfg = apply_machine(&mut emu, MachineKind::Dragon32);
        assert_eq!(cfg.reset_pc, 0xB3B4);
        assert_eq!(emu.cpu.pc, 0xB3B4);
        assert_eq!(emu.memory.read16(0xFFFE), 0xB3B4);
    }

    #[test]
    fn dragon32_basic_prints_banner() {
        let mut emu = Emulator::new();
        apply_machine(&mut emu, MachineKind::Dragon32);
        for _ in 0..2_000_000 {
            emu.step();
            if emu.cpu.halted {
                break;
            }
        }
        let frame = machine_video_frame(&emu).expect("frame");
        let screen: String = frame.rows_text.join("");
        let upper = screen.to_ascii_uppercase();
        assert!(
            upper.contains("BASIC") || upper.contains("OK") || upper.contains("DRAGON"),
            "expected Dragon BASIC banner, got: {screen:?}"
        );
    }

    #[test]
    fn msbasic_loads_rom_and_reset_vector() {
        let mut emu = Emulator::new();
        let cfg = apply_machine(&mut emu, MachineKind::MsBasic);
        assert_eq!(cfg.reset_pc, 0xDB46);
        assert_eq!(emu.cpu.pc, 0xDB46);
        assert_eq!(emu.memory.read16(0xFFFE), 0xDB46);
        let acia = get_acia_config(&emu);
        assert!(acia.enabled);
        assert_eq!(acia.base_addr, 0xA000);
        assert!(acia.motorola);
    }

    #[test]
    fn msbasic_prints_banner_on_acia_and_evals() {
        let mut emu = Emulator::new();
        apply_machine(&mut emu, MachineKind::MsBasic);

        let mut banner = String::new();
        for _ in 0..2_000_000 {
            emu.step();
            banner = get_acia_terminal(&emu).tx_text;
            if banner.to_ascii_uppercase().contains("OK") {
                break;
            }
            if emu.cpu.halted {
                break;
            }
        }
        let upper = banner.to_ascii_uppercase();
        assert!(
            upper.contains("COLOR BASIC") || upper.contains("OK"),
            "expected BASIC banner on ACIA, got: {banner:?}"
        );

        acia_send_input(&emu, "PRINT 1+1\r");
        let mut after = String::new();
        for _ in 0..400_000 {
            emu.step();
            after = get_acia_terminal(&emu).tx_text;
            if after.contains('2') && after.to_ascii_uppercase().matches("OK").count() >= 2 {
                break;
            }
        }
        assert!(
            after.contains('2'),
            "expected PRINT 1+1 to output 2, got: {after:?}"
        );
    }

    fn boot_msbasic() -> Emulator {
        let mut emu = Emulator::new();
        apply_machine(&mut emu, MachineKind::MsBasic);
        for _ in 0..2_000_000 {
            emu.step();
            if get_acia_terminal(&emu).tx_text.to_ascii_uppercase().contains("OK") {
                break;
            }
            if emu.cpu.halted {
                break;
            }
        }
        emu
    }

    fn msbasic_type_line(emu: &mut Emulator, line: &str) {
        for &b in line.as_bytes() {
            acia_send_input(emu, std::str::from_utf8(&[b]).unwrap());
            for _ in 0..20_000 {
                emu.step();
            }
        }
        if !line.ends_with('\r') {
            acia_send_input(emu, "\r");
            for _ in 0..400_000 {
                emu.step();
            }
        } else {
            for _ in 0..400_000 {
                emu.step();
            }
        }
    }

    #[test]
    fn msbasic_let_and_print_uppercase() {
        let mut emu = boot_msbasic();
        msbasic_type_line(&mut emu, "LET X=2\r");
        let after_let = get_acia_terminal(&emu).tx_text;
        assert!(
            !after_let.to_ascii_uppercase().contains("SN ERROR"),
            "LET X=2 should be accepted, got: {after_let:?}"
        );

        msbasic_type_line(&mut emu, "PRINT X\r");
        let after = get_acia_terminal(&emu).tx_text;
        assert!(
            !after.to_ascii_uppercase().contains("SN ERROR"),
            "PRINT X should be accepted, got: {after:?}"
        );
        assert!(
            after.contains('2'),
            "expected PRINT X to output 2, got: {after:?}"
        );
    }

    #[test]
    fn msbasic_char_by_char_print() {
        let mut emu = boot_msbasic();
        for ch in "PRINT 1+1".chars() {
            acia_send_input(&emu, &ch.to_string());
            for _ in 0..20_000 {
                emu.step();
            }
        }
        acia_send_input(&emu, "\r");
        let mut after = String::new();
        for _ in 0..400_000 {
            emu.step();
            after = get_acia_terminal(&emu).tx_text;
            if after.contains('2') && after.to_ascii_uppercase().matches("OK").count() >= 2 {
                break;
            }
        }
        assert!(
            after.contains('2'),
            "char-by-char PRINT 1+1 should output 2, got: {after:?}"
        );
    }

    #[test]
    fn msbasic_lowercase_keywords_are_syntax_errors() {
        let mut emu = boot_msbasic();

        acia_send_input(&emu, "print 1+1\r");
        let mut after = String::new();
        for _ in 0..400_000 {
            emu.step();
            after = get_acia_terminal(&emu).tx_text;
            if after.to_ascii_uppercase().contains("SN ERROR") {
                break;
            }
        }
        assert!(
            after.to_ascii_uppercase().contains("SN ERROR"),
            "Grant Searle BASIC tokenizes uppercase keywords only, got: {after:?}"
        );
    }

    #[test]
    fn coco2_video_frame_reads_text_at_0400() {
        let mut emu = Emulator::new();
        apply_machine(&mut emu, MachineKind::Coco2);
        emu.memory.write8(0xFFC9, 0x00); // SAM F1: text page at $0400 (SAM powers up all-zero)
        emu.memory.write8(0x0400, b'H');
        emu.memory.write8(0x0401, b'I');
        let frame = machine_video_frame(&emu).expect("frame");
        assert_eq!(frame.base_addr, 0x0400);
        assert_eq!(frame.mode, "Text32x16");
        assert!(frame.rows_text[0].starts_with("HI"));
    }

    #[test]
    fn frontend_coco2video_example_draws_banner() {
        use m6809_asm::assemble;
        use std::path::Path;

        let text = std::fs::read_to_string(
            Path::new(env!("CARGO_MANIFEST_DIR")).join("../../src/lib/examples.ts"),
        )
        .expect("examples.ts");
        let after = text
            .split("id: \"coco2video\"")
            .nth(1)
            .expect("coco2video example");
        let source = after
            .split("source: `")
            .nth(1)
            .expect("source")
            .split('`')
            .next()
            .expect("end");
        let program = assemble(source).expect("assemble coco2video");
        assert!(
            program.bytes.len() < 0x300,
            "example must not span into VRAM @ $0400 (len={})",
            program.bytes.len()
        );

        let mut emu = Emulator::new();
        apply_machine(&mut emu, MachineKind::Coco2);
        emu.load_program(program.origin, &program.bytes)
            .expect("load");
        emu.cpu.pc = 0x0100;
        emu.cpu.halted = false;

        // Init draws CLS+border+banner then enters the frame loop.
        for _ in 0..50_000 {
            emu.step();
        }
        let frame = machine_video_frame(&emu).expect("frame");
        assert_eq!(frame.mode, "Text32x16");
        assert_eq!(frame.base_addr, 0x0400);
        let screen = frame.rows_text.join("");
        assert!(
            screen.contains("6809EMU"),
            "banner missing, row0={:?}",
            frame.rows_text.first()
        );
        assert!(
            screen.contains('*') || screen.contains("TEXT MODE"),
            "sprite or third banner line missing"
        );
    }

    #[test]
    fn coco2_sam_relocates_video_base() {
        let mut emu = Emulator::new();
        apply_machine(&mut emu, MachineKind::Coco2);
        emu.memory.write8(0xFFC9, 0x00); // SAM F1 as BASIC sets it ($0400)
        emu.memory.write8(0xFFCB, 0x00); // set screen addr bit 2
        emu.memory.write8(0x0C00, b'X');
        let frame = machine_video_frame(&emu).expect("frame");
        assert_eq!(frame.base_addr, 0x0C00);
        assert!(frame.rows_text[0].starts_with('X'));
    }

    #[test]
    fn bare_acia_echo_via_irq() {
        use m6809_asm::assemble;

        let mut emu = Emulator::new();
        apply_machine(&mut emu, MachineKind::Bare);
        set_acia_config(
            &mut emu,
            AciaConfig {
                enabled: true,
                base_addr: 0xFFA0,
                baud: 1_000_000,
                e_clock_hz: 1_000_000,
                ..AciaConfig::default()
            },
        );

        let source = r#"
        ORG $0100
        LDS  #$0400
        ANDCC #$EF
        LDA  #$95
        STA  $FFA1
idle    BRA  idle
        ORG $0200
irq     LDA  $FFA1
        ANDA #$01
        BEQ  no_rx
        LDA  $FFA0
        STA  $FFA0
no_rx   RTI
        END
"#;
        let program = assemble(source).expect("assemble");
        emu.memory
            .load_binary(program.origin, &program.bytes)
            .expect("load");
        emu.memory.write16(0xFFF8, 0x0200);
        assert_eq!(emu.memory.read16(0xFFF8), 0x0200);
        assert_eq!(emu.memory.read8(0x0200), 0xB6, "irq handler should start with LDA");
        emu.cpu.pc = 0x0100;
        emu.cpu.halted = false;

        for _ in 0..7 {
            emu.step();
        }
        acia_send_input(&emu, "E");
        for _ in 0..5000 {
            if get_acia_terminal(&emu).tx_text.contains('E') {
                break;
            }
            emu.step();
        }
        assert!(
            get_acia_terminal(&emu).tx_text.contains('E'),
            "expected echo in TX buffer"
        );
    }

    #[test]
    fn frontend_acia_echo_example_assembles() {
        use m6809_asm::assemble;
        // Mirrors src/lib/examples.ts aciaecho (core flow).
        let source = r#"
        ORG $0100
START   LDS  #$01FF
        LDA  #$03
        STA  $FFA1
        LDA  #$95
        STA  $FFA1
        ANDCC #$EF
        LDX  #$0180
PUTS    LDA  ,X+
        BEQ  IDLE
WAITTX  LDB  $FFA1
        ANDB #$02
        BEQ  WAITTX
        STA  $FFA0
        BRA  PUTS
IDLE    BRA  IDLE
        ORG $0180
        FCB $41,$43,$49,$41,$00
        ORG $0200
IRQ     LDA  $FFA1
        ANDA #$01
        BEQ  NORX
        LDA  $FFA0
W2      LDB  $FFA1
        ANDB #$02
        BEQ  W2
        STA  $FFA0
NORX    RTI
        ORG $FFF8
        FDB  $0200
        END
"#;
        let program = assemble(source).expect("frontend acia example");
        assert_eq!(program.origin, 0x0100);
        assert!(program.bytes.len() > 10);
        assert_eq!(program.bytes[0x0200 - 0x0100], 0xB6, "IRQ handler LDA ext");
    }

    #[test]
    fn frontend_ay_music_example_from_examples_ts_assembles() {
        use m6809_asm::assemble;
        use std::path::Path;

        let text = std::fs::read_to_string(
            Path::new(env!("CARGO_MANIFEST_DIR")).join("../../src/lib/examples.ts"),
        )
        .expect("examples.ts");
        let after = text
            .split("id: \"aymusic\"")
            .nth(1)
            .expect("aymusic example");
        let source = after
            .split("source: `")
            .nth(1)
            .expect("source")
            .split('`')
            .next()
            .expect("end");
        let program = assemble(source).expect("assemble aymusic from examples.ts");
        assert_eq!(program.origin, 0x0100);
        assert!(program.bytes.len() > 10);
    }

    #[test]
    fn frontend_ay_music_example_assembles_and_plays() {
        use m6809_asm::assemble;

        let mut emu = Emulator::new();
        apply_machine(&mut emu, MachineKind::Bare);
        set_ay_config(
            &mut emu,
            AyConfig {
                enabled: true,
                base_addr: 0xFF40,
                chip_clock_hz: 1_000_000,
            },
        );

        // Mirrors src/lib/examples.ts aymusic (core flow).
        let source = r#"
        ORG $0100
START    LDS  #$01FF
         LDA  #7
         STA  $FF40
         LDA  #$1C
         STA  $FF41
         LDA  #6
         STA  $FF40
         LDA  #8
         STA  $FF41
         LDA  #8
         STA  $FF40
         LDA  #$10
         STA  $FF41
         LDA  #9
         STA  $FF40
         LDA  #$0C
         STA  $FF41
         LDA  #10
         STA  $FF40
         LDA  #$0A
         STA  $FF41
         LDA  #11
         STA  $FF40
         LDA  #$E8
         STA  $FF41
         LDA  #12
         STA  $FF40
         LDA  #$03
         STA  $FF41
         LDA  #13
         STA  $FF40
         LDA  #$0A
         STA  $FF41
         LDA  #2
         STA  $FF40
         LDA  #$BC
         STA  $FF41
         LDA  #3
         STA  $FF40
         LDA  #$03
         STA  $FF41
         CLRA
         STA  $0200
         STA  $0201
         LDA  #40
         STA  $0202
MAIN     LDA  $0201
         ADDA #1
         STA  $0201
         LDA  $0202
         SUBA #1
         STA  $0202
         BNE  SKIPNOTE
         LDA  #40
         STA  $0202
         LDA  $0200
         ADDA #1
         STA  $0200
         LDA  $0200
         ANDA #$07
         STA  $0200
         LDB  $0200
         ASLB
         LDX  #$0280
         ABX
         LDA  ,X
         PSHS B
         LDB  #0
         STB  $FF40
         STA  $FF41
         LDA  1,X
         LDB  #1
         STB  $FF40
         STA  $FF41
         PULS B
         LDA  #13
         STA  $FF40
         LDA  #$0A
         STA  $FF41
SKIPNOTE BSR  DELAY
         BRA  MAIN
DELAY    PSHS A,B
         LDA  #$20
D1       LDB  #$FF
D2       SUBB #1
         BNE  D2
         SUBA #1
         BNE  D1
         PULS A,B,PC
         ORG $0280
NOTETAB  FCB $EE,$00, $BD,$00, $9F,$00, $77,$00
         FCB $5F,$00, $50,$00, $3C,$00, $2F,$00
         END
"#;
        let program = assemble(source).expect("frontend ay example");
        assert_eq!(program.origin, 0x0100);
        emu.memory
            .load_binary(program.origin, &program.bytes)
            .expect("load");
        emu.cpu.pc = 0x0100;
        emu.cpu.halted = false;

        // Run enough steps to pass the init and enter the main loop.
        for _ in 0..50_000 {
            emu.step();
        }

        // Verify AY registers were programmed correctly.
        let state = get_ay_state(&emu).expect("ay state");
        assert_eq!(state.registers[7], 0x1C, "mixer register");
        assert_eq!(state.registers[6], 0x08, "noise period");
        assert_eq!(state.registers[8], 0x10, "amp A = env-enabled");
        assert_eq!(state.registers[9], 0x0C, "amp B = 12");
        assert_eq!(state.registers[10], 0x0A, "amp C = 10");
        assert_eq!(state.registers[13], 0x0A, "envelope shape");

        // Wall-clock render path (CPU steps only write registers).
        let audio = ay_take_samples(&mut emu, 2000);
        assert_eq!(audio.len(), 2000, "take_samples should return the requested length");
        assert!(
            audio.iter().any(|&s| s.abs() > 1e-6),
            "audio should contain non-zero samples (tone is playing)"
        );
    }

    fn extract_example_source<'a>(text: &'a str, id: &str) -> &'a str {
        let marker = format!("id: \"{id}\"");
        text.split(&marker)
            .nth(1)
            .expect("example id present")
            .split("source: `")
            .nth(1)
            .expect("source start")
            .split('`')
            .next()
            .expect("source end")
    }

    #[test]
    fn frontend_speech_hello_example_from_examples_ts_assembles() {
        use m6809_asm::assemble;
        use std::path::Path;

        let text = std::fs::read_to_string(
            Path::new(env!("CARGO_MANIFEST_DIR")).join("../../src/lib/examples.ts"),
        )
        .expect("examples.ts");
        let source = extract_example_source(&text, "speechhello");
        let program = assemble(source).expect("assemble speechhello from examples.ts");
        assert_eq!(program.origin, 0x0100);
        assert!(program.bytes.len() > 10);
    }

    #[test]
    fn frontend_speech_hello_assembles_and_plays() {
        use m6809_asm::assemble;
        use std::path::Path;

        let mut emu = Emulator::new();
        apply_machine(&mut emu, MachineKind::Bare);
        set_speech_config(
            &mut emu,
            SpeechConfig {
                enabled: true,
                base_addr: 0xFF50,
                xtal_hz: 3_120_000,
                cts_enabled: true,
            },
        );

        let text = std::fs::read_to_string(
            Path::new(env!("CARGO_MANIFEST_DIR")).join("../../src/lib/examples.ts"),
        )
        .expect("examples.ts");
        let source = extract_example_source(&text, "speechhello");
        let program = assemble(source).expect("assemble speechhello");
        emu.memory
            .load_binary(program.origin, &program.bytes)
            .expect("load");
        emu.cpu.pc = 0x0100;
        emu.cpu.halted = false;

        // The CPU polls LRQ and feeds allophones; ticking the machine advances
        // the speech chip, so running steps both queues and renders speech.
        for _ in 0..400_000 {
            emu.step();
        }

        // The chip should have accepted the last allophone in the list.
        let state = get_speech_state(&emu).expect("speech state");
        assert_eq!(state.last_allophone, 2, "last queued allophone is PA3");

        // Any audio buffered by the tick path plus a short catch-up must be
        // audible (a real utterance, not silence).
        let mut audio = speech_drain_audio(&mut emu);
        audio.extend(speech_take_samples(&mut emu, 4000));
        let peak = audio.iter().fold(0.0_f32, |m, &s| m.max(s.abs()));
        assert!(peak > 0.15, "speech should be audible (peak={peak})");
    }

    fn enable_speech(emu: &mut Emulator) {
        set_speech_config(
            emu,
            SpeechConfig {
                enabled: true,
                base_addr: 0xFF50,
                xtal_hz: 3_120_000,
                cts_enabled: true,
            },
        );
        // Drain the reset "O.K." greeting so the test utterance is isolated.
        speech_run_until_idle(emu, 400_000);
        let _ = speech_drain_audio(emu);
    }

    #[test]
    fn speech_say_text_without_6809_is_audible() {
        let mut emu = Emulator::new();
        apply_machine(&mut emu, MachineKind::Bare);
        enable_speech(&mut emu);

        speech_say_text(&mut emu, "Hello");
        speech_run_until_idle(&mut emu, 200_000);
        let audio = speech_drain_audio(&mut emu);
        let peak = audio.iter().fold(0.0_f32, |m, &s| m.max(s.abs()));
        assert!(peak > 0.15, "say_text should be audible (peak={peak})");
        let state = get_speech_state(&emu).expect("speech state");
        assert!(state.standby, "chip should return to standby");
        assert!(!state.cts_busy, "CTS should be idle");
    }

    #[test]
    fn frontend_speech_cts_mmio_hello_program() {
        use m6809_asm::assemble;

        let mut emu = Emulator::new();
        apply_machine(&mut emu, MachineKind::Bare);
        enable_speech(&mut emu);

        let program = assemble(
            r#"
        ORG $0100
        LDA  #$48
        STA  $FF52
        LDA  #$49
        STA  $FF52
        LDA  #$0D
        STA  $FF52
DONE    BRA  DONE
        END
"#,
        )
        .expect("assemble CTS MMIO poke");
        emu.memory
            .load_binary(program.origin, &program.bytes)
            .expect("load");
        emu.cpu.pc = 0x0100;
        emu.cpu.halted = false;

        for _ in 0..64 {
            emu.step();
        }
        let busy = get_speech_state(&emu)
            .expect("speech")
            .cts_busy;
        assert!(busy, "CTS should be converting after $FF52 writes + CR");
    }

    #[test]
    fn msbasic_board_decode_matches_grant_searle_map() {
        let mut emu = Emulator::new();
        apply_machine(&mut emu, MachineKind::MsBasic);
        // $8000-$9FFF is not decoded on the board.
        emu.memory.write8(0x8000, 0x12);
        assert_eq!(emu.memory.read8(0x8000), 0xFF);
        assert_eq!(emu.memory.peek8(0x9FFF), 0xFF);
        // The 6850 is minimally decoded across $A000-$BFFF (RS = A0).
        assert_eq!(emu.memory.peek8(0xA002), emu.memory.peek8(0xA000));
        assert_eq!(emu.memory.peek8(0xBFFE), emu.memory.peek8(0xA000));
        // RAM below $8000, ROM write-protected.
        emu.memory.write8(0x7FFF, 0x5A);
        assert_eq!(emu.memory.read8(0x7FFF), 0x5A);
        let rom = emu.memory.read8(0xC000);
        emu.memory.write8(0xC000, !rom);
        assert_eq!(emu.memory.read8(0xC000), rom);
    }

    #[test]
    fn msbasic_add_on_devices_are_not_swallowed_by_rom_protection() {
        let mut emu = Emulator::new();
        apply_machine(&mut emu, MachineKind::MsBasic);
        set_ay_config(
            &mut emu,
            AyConfig {
                enabled: true,
                base_addr: 0xFF40,
                ..AyConfig::default()
            },
        );
        emu.memory.write8(0xFF40, 0x07); // latch R7
        emu.memory.write8(0xFF41, 0x38); // mixer
        assert_eq!(emu.memory.read8(0xFF41), 0x38);
    }

    #[test]
    fn msbasic_runs_at_the_sbc_clock() {
        let mut emu = Emulator::new();
        apply_machine(&mut emu, MachineKind::MsBasic);
        assert_eq!(emu.cpu_clock_hz(), Some(1_843_200));
        let mut coco = Emulator::new();
        apply_machine(&mut coco, MachineKind::Coco2);
        assert_eq!(coco.cpu_clock_hz(), Some(894_886));
        let mut dragon = Emulator::new();
        apply_machine(&mut dragon, MachineKind::Dragon32);
        assert_eq!(dragon.cpu_clock_hz(), Some(888_625));
    }
}