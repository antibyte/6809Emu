//! Sends the memory of the emulator or an assembled program to the EPROM emulator
//! EPROM-EMU-NG at a serial port. The protocol is in the crate `eprom-emu`.

use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::Arc;
use std::time::Duration;

use eprom_emu::{Eprom, Error, Image, Keep, Step, Timing};
use m6809_asm::assemble;
use serde::{Deserialize, Serialize};
use serialport::{SerialPort, SerialPortInfo, SerialPortType};
use tauri::{async_runtime, AppHandle, Emitter, State};

use crate::state::AppState;

/// One upload at a time; `cancel` ends it between two frames.
#[derive(Default)]
pub struct EpromSession {
    busy: Arc<AtomicBool>,
    cancel: Arc<AtomicBool>,
}

/// `code` selects the text of the user interface, `detail` fills it in.
#[derive(Debug, Serialize)]
pub struct EpromError {
    code: &'static str,
    detail: String,
}

fn fail(code: &'static str, detail: impl ToString) -> EpromError {
    EpromError { code, detail: detail.to_string() }
}

impl From<Error> for EpromError {
    fn from(e: Error) -> Self {
        match e {
            Error::Io(e) => fail("io", e),
            Error::NotFound => fail("notFound", ""),
            Error::OldFirmware(version) => fail("oldFirmware", version),
            Error::UnknownEprom(eprom) => fail("unknownEprom", eprom.name()),
            Error::NoReply(command) => fail("noReply", command),
            Error::Unstable(address) => fail("unstable", format!("${address:04X}")),
            Error::Cancelled => fail("cancelled", ""),
        }
    }
}

#[derive(Debug, Serialize)]
pub struct EpromPort {
    name: String,
    label: String,
    usb: bool,
    /// Has a USB chip that is found on the Arduino Nano and its copies.
    likely: bool,
}

impl From<SerialPortInfo> for EpromPort {
    fn from(port: SerialPortInfo) -> Self {
        let mut label = String::new();
        let (mut usb, mut likely) = (false, false);
        if let SerialPortType::UsbPort(info) = port.port_type {
            usb = true;
            likely = matches!(
                (info.vid, info.pid),
                (0x1A86, 0x7523 | 0x5523 | 0x7522 | 0x55D4) // CH340, CH341, CH9102
                    | (0x0403, 0x6001 | 0x6015) // FT232, FT231X
                    | (0x10C4, 0xEA60) // CP2102
                    | (0x2341 | 0x2A03, _) // Arduino
            );
            label = info.product.or(info.manufacturer).unwrap_or_default();
            // Windows appends the name of the port.
            if let Some(short) = label.strip_suffix(&format!("({})", port.port_name)) {
                label = short.trim_end().to_string();
            }
        }
        EpromPort { name: port.port_name, label, usb, likely }
    }
}

/// The serial ports, the most promising ones first. None of them is opened.
#[tauri::command]
pub async fn eprom_ports() -> Result<Vec<EpromPort>, String> {
    let ports = async_runtime::spawn_blocking(serialport::available_ports)
        .await
        .map_err(|e| e.to_string())?
        .map_err(|e| e.to_string())?;
    let mut ports: Vec<EpromPort> = ports
        .into_iter()
        // macOS lists every port twice; the tty one waits for a carrier signal.
        .filter(|p| !p.port_name.starts_with("/dev/tty."))
        .map(EpromPort::from)
        .collect();
    ports.sort_by_key(|p| (!p.likely, !p.usb, p.name.len(), p.name.clone()));
    Ok(ports)
}

#[derive(Debug, Deserialize)]
pub struct EpromRequest {
    eprom: String,
    /// The address at which the CPU of the target system sees the first byte.
    base: u32,
    /// The source text to assemble, or `None` for the memory of the emulator.
    source: Option<String>,
}

#[derive(Debug, Serialize)]
pub struct EpromPreview {
    size: usize,
    used: usize,
    outside: usize,
    first_outside: Option<usize>,
    reset_vector: Option<u16>,
}

fn build_image(request: &EpromRequest, state: &AppState) -> Result<Image, EpromError> {
    let eprom = Eprom::from_name(&request.eprom).ok_or_else(|| fail("unknownEprom", &request.eprom))?;
    let mut image = u16::try_from(request.base)
        .ok()
        .and_then(|base| Image::new(eprom, base))
        .ok_or_else(|| fail("range", format!("${:04X}", 0x1_0000 - eprom.size())))?;
    match &request.source {
        None => {
            let emu = state.emulator.lock().map_err(|e| fail("io", e))?;
            // What the CPU sees (ROM, cartridge, I/O), read without side effects.
            let bytes: Vec<u8> = image.range().map(|a| emu.memory.peek8(a as u16)).collect();
            image.place(image.base as usize, &bytes);
        }
        Some(source) => {
            let program = assemble(source).map_err(|e| fail("assemble", e))?;
            for &(address, len) in &program.content {
                let address = address as usize;
                let at = address - program.origin as usize;
                image.place(address, &program.bytes[at..at + len]);
            }
            if image.used == 0 {
                return Err(match image.first_outside {
                    Some(address) => fail("nothingInside", format!("${address:04X}")),
                    None => fail("noProgram", ""),
                });
            }
        }
    }
    Ok(image)
}

/// What would be sent.
#[tauri::command]
pub fn eprom_preview(
    request: EpromRequest,
    state: State<'_, Arc<AppState>>,
) -> Result<EpromPreview, EpromError> {
    let image = build_image(&request, &state)?;
    Ok(EpromPreview {
        size: image.bytes.len(),
        used: image.used,
        outside: image.outside,
        first_outside: image.first_outside,
        reset_vector: image.reset_vector(),
    })
}

#[derive(Debug, Clone, Serialize)]
struct EpromProgress {
    step: &'static str,
    done: usize,
    total: usize,
}

/// Send the image; the target system then runs with it. Returns the firmware version.
#[tauri::command]
pub async fn eprom_upload(
    port: String,
    request: EpromRequest,
    save: bool,
    autoload: bool,
    app: AppHandle,
    state: State<'_, Arc<AppState>>,
    session: State<'_, EpromSession>,
) -> Result<String, EpromError> {
    let image = build_image(&request, &state)?;
    let keep = if save { Keep::Store { autoload } } else { Keep::No };
    if session.busy.swap(true, Ordering::SeqCst) {
        return Err(fail("busy", ""));
    }
    session.cancel.store(false, Ordering::SeqCst);
    let cancel = session.cancel.clone();
    let result = async_runtime::spawn_blocking(move || {
        let mut serial = open(&port)?;
        let device = eprom_emu::upload(&mut serial, &image, keep, Timing::default(), &cancel, &mut |step| {
            let (step, done, total) = match step {
                Step::Connecting => ("connecting", 0, 0),
                Step::Sending { done, total } => ("sending", done, total),
                Step::Starting => ("starting", 0, 0),
            };
            let _ = app.emit("eprom-progress", EpromProgress { step, done, total });
        })?;
        Ok(device.firmware)
    })
    .await;
    session.busy.store(false, Ordering::SeqCst);
    result.unwrap_or_else(|e| Err(fail("io", e)))
}

#[tauri::command]
pub fn eprom_cancel(session: State<'_, EpromSession>) {
    session.cancel.store(true, Ordering::SeqCst);
}

fn open(port: &str) -> Result<Box<dyn SerialPort>, EpromError> {
    let mut serial = serialport::new(port, eprom_emu::BAUD_RATE)
        .timeout(Duration::from_millis(50))
        // This restarts the Arduino, so that it is in a known state.
        .dtr_on_open(true)
        .open()
        .map_err(|e| fail("open", e))?;
    let _ = serial.write_request_to_send(true);
    Ok(serial)
}
