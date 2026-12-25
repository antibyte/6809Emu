//! Sends images to the EPROM emulator [EPROM-EMU-NG] by Kris Sekula.
//!
//! The device takes the place of an EPROM in the target system: an Arduino Nano
//! fills a static RAM over USB and then connects it to the socket. This crate
//! speaks the protocol of its firmware 2.x (115,200 baud, 8N1) over anything that
//! reads and writes like a serial port, so it can be tested without the device.
//!
//! - Commands are lines such as `:EMUOFF`; most are answered with one line.
//! - Data goes in frames of up to 512 bytes: `:SBN`, answer `->in`, address and
//!   length as decimal numbers in lines of their own, the bytes, answer `ACK`.
//!   All firmware 2.x knows this frame. There is no checksum and no way to read
//!   the memory back, but a lost byte shows in a late `ACK` (see [`Timing::late`]).
//! - Opening the port usually restarts the Arduino, which then reports itself.
//!
//! [EPROM-EMU-NG]: https://github.com/Kris-Sekula/EPROM-EMU-NG

use std::fmt;
use std::io::{self, ErrorKind, Read, Write};
use std::ops::Range;
use std::sync::atomic::{AtomicBool, Ordering};
use std::time::{Duration, Instant};

pub const BAUD_RATE: u32 = 115_200;

/// Largest frame that fits into the buffer of the firmware.
const FRAME: usize = 512;

/// The memory chips the device can stand in for.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Eprom {
    M2716,
    M2732,
    M2764,
    M27128,
    M27256,
    M27512,
    /// EEPROMs, known to the firmware since 2.0rc7.
    M28C64,
    M28C256,
}

impl Eprom {
    pub const ALL: [Eprom; 8] = [
        Eprom::M2716,
        Eprom::M2732,
        Eprom::M2764,
        Eprom::M27128,
        Eprom::M27256,
        Eprom::M27512,
        Eprom::M28C64,
        Eprom::M28C256,
    ];

    pub fn name(self) -> &'static str {
        match self {
            Eprom::M2716 => "2716",
            Eprom::M2732 => "2732",
            Eprom::M2764 => "2764",
            Eprom::M27128 => "27128",
            Eprom::M27256 => "27256",
            Eprom::M27512 => "27512",
            Eprom::M28C64 => "28C64",
            Eprom::M28C256 => "28C256",
        }
    }

    pub fn from_name(name: &str) -> Option<Eprom> {
        Self::ALL.into_iter().find(|e| e.name() == name)
    }

    /// Size in bytes.
    pub fn size(self) -> usize {
        match self {
            Eprom::M2716 => 0x0800,
            Eprom::M2732 => 0x1000,
            Eprom::M2764 | Eprom::M28C64 => 0x2000,
            Eprom::M27128 => 0x4000,
            Eprom::M27256 | Eprom::M28C256 => 0x8000,
            Eprom::M27512 => 0x1_0000,
        }
    }

    fn command(self) -> &'static str {
        match self {
            Eprom::M2716 => ":ini16",
            Eprom::M2732 => ":ini32",
            Eprom::M2764 => ":ini64",
            Eprom::M27128 => ":ini128",
            Eprom::M27256 => ":ini256",
            Eprom::M27512 => ":ini512",
            Eprom::M28C64 => ":iniE64",
            Eprom::M28C256 => ":iniE256",
        }
    }

    fn is_eeprom(self) -> bool {
        matches!(self, Eprom::M28C64 | Eprom::M28C256)
    }

    /// Where a byte of the image belongs in the memory of the device. A 28C256 has
    /// its address line A14 on the pin that is A15 of the 27512, so its upper half
    /// is found at `$8000`.
    fn device_address(self, offset: usize) -> u16 {
        match self {
            Eprom::M28C256 if offset >= 0x4000 => (offset + 0x4000) as u16,
            _ => offset as u16,
        }
    }
}

/// The contents of an EPROM that the CPU sees from address `base` on.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Image {
    pub eprom: Eprom,
    pub base: u16,
    pub bytes: Vec<u8>,
    /// How many bytes were put into the image; the others are `$FF` (erased).
    pub used: usize,
    /// How many bytes did not fit, and the address of the first one.
    pub outside: usize,
    pub first_outside: Option<usize>,
}

impl Image {
    /// An erased EPROM. `None` if it reaches beyond the 64 KB of the CPU.
    pub fn new(eprom: Eprom, base: u16) -> Option<Image> {
        (base as usize + eprom.size() <= 0x1_0000).then(|| Image {
            eprom,
            base,
            bytes: vec![0xFF; eprom.size()],
            used: 0,
            outside: 0,
            first_outside: None,
        })
    }

    /// CPU addresses covered by the EPROM.
    pub fn range(&self) -> Range<usize> {
        self.base as usize..self.base as usize + self.bytes.len()
    }

    /// Put bytes where the CPU expects them; what lies outside the EPROM is counted.
    pub fn place(&mut self, address: usize, data: &[u8]) {
        let range = self.range();
        for (i, &byte) in data.iter().enumerate() {
            let at = address + i;
            if range.contains(&at) {
                self.bytes[at - range.start] = byte;
                self.used += 1;
            } else {
                self.outside += 1;
                self.first_outside.get_or_insert(at);
            }
        }
    }

    /// The address where the CPU starts after a reset, if the EPROM holds it.
    pub fn reset_vector(&self) -> Option<u16> {
        (self.range().end == 0x1_0000).then(|| {
            let n = self.bytes.len();
            u16::from_be_bytes([self.bytes[n - 2], self.bytes[n - 1]])
        })
    }
}

/// What the device does with the image besides showing it to the target system.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Keep {
    /// Only until the power goes off. A copy stored earlier stays as it is.
    No,
    /// Also store it in the serial EEPROM of the device; with `autoload` it is
    /// loaded from there at power-on, otherwise with the button of the device.
    Store { autoload: bool },
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Step {
    /// Waiting for the Arduino to start and to answer.
    Connecting,
    Sending { done: usize, total: usize },
    /// All bytes are there, the target system gets its EPROM.
    Starting,
}

/// How the device introduces itself.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Device {
    pub hardware: String,
    pub firmware: String,
}

#[derive(Debug)]
pub enum Error {
    /// The port fails, for example because the device was unplugged.
    Io(io::Error),
    /// Nothing on this port answers like the EPROM emulator.
    NotFound,
    /// The firmware is older than 2.0 and has no binary frames.
    OldFirmware(String),
    /// The firmware does not know this memory chip.
    UnknownEprom(Eprom),
    /// A command stayed without an answer.
    NoReply(&'static str),
    /// Bytes got lost on the way to this address again and again.
    Unstable(u16),
    Cancelled,
}

impl fmt::Display for Error {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Error::Io(e) => write!(f, "serial port: {e}"),
            Error::NotFound => write!(f, "no EPROM emulator answers on this port"),
            Error::OldFirmware(v) => write!(f, "firmware {v} is too old, 2.0 or later is needed"),
            Error::UnknownEprom(e) => write!(f, "the firmware does not know the {}", e.name()),
            Error::NoReply(c) => write!(f, "no answer to {c}"),
            Error::Unstable(a) => write!(f, "bytes get lost on the way to ${a:04X}"),
            Error::Cancelled => write!(f, "cancelled"),
        }
    }
}

impl std::error::Error for Error {}

impl From<io::Error> for Error {
    fn from(e: io::Error) -> Self {
        Error::Io(e)
    }
}

/// How long to wait for what. The defaults suit the real device.
#[derive(Debug, Clone, Copy)]
pub struct Timing {
    /// For the first sign of life after opening the port: the boot loader of an
    /// Arduino Nano takes up to two seconds. Without auto-reset nothing comes.
    pub boot: Duration,
    /// For the answer to a command.
    pub reply: Duration,
    /// For the `ACK` of a frame.
    pub ack: Duration,
    /// When bytes of a frame are missing, the firmware waits one second for them
    /// and then answers `ACK` all the same. An `ACK` later than this is such one;
    /// normally it takes some 50 ms, a little more when the frame is also stored.
    pub late: Duration,
    /// Silence after which an answer is considered complete.
    pub quiet: Duration,
}

impl Default for Timing {
    fn default() -> Self {
        Timing {
            boot: Duration::from_millis(3000),
            reply: Duration::from_millis(1000),
            ack: Duration::from_millis(4000),
            late: Duration::from_millis(800),
            quiet: Duration::from_millis(100),
        }
    }
}

/// Send an image and let the target system run with it.
///
/// `port` was just opened; a read must return `TimedOut` after a short while
/// (some 10 ms) when nothing arrives. While the data is sent and after an error the
/// device holds the target system in reset, also when `cancel` was set.
pub fn upload<P: Read + Write>(
    port: &mut P,
    image: &Image,
    keep: Keep,
    timing: Timing,
    cancel: &AtomicBool,
    progress: &mut dyn FnMut(Step),
) -> Result<Device, Error> {
    let mut link = Link { port, buffer: Vec::new(), timing, cancel, connecting: true };
    progress(Step::Connecting);
    let device = link.connect()?;
    link.connecting = false;

    // Settings first: the firmware stores the type of the EPROM only when saving is on.
    let save = matches!(keep, Keep::Store { .. });
    link.command(if save { ":iniSPI1" } else { ":iniSPI0" }, "SPI save")?;
    if image.eprom.is_eeprom() {
        match link.command(image.eprom.command(), "Bus set to") {
            Err(Error::NoReply(_)) => return Err(Error::UnknownEprom(image.eprom)),
            other => other?,
        }
    }
    // With a smaller type set, the upper address lines are off while writing, too.
    link.command(Eprom::M27512.command(), "Bus set to")?;

    let total = image.bytes.len();
    let mut done = 0;
    progress(Step::Sending { done, total });
    for frame in image.bytes.chunks(FRAME) {
        if cancel.load(Ordering::Relaxed) {
            return Err(Error::Cancelled);
        }
        link.frame(image.eprom.device_address(done), frame)?;
        done += frame.len();
        progress(Step::Sending { done, total });
    }

    progress(Step::Starting);
    if let Keep::Store { autoload } = keep {
        link.command(if autoload { ":iniAuto1" } else { ":iniAuto0" }, "Auto Load")?;
    }
    link.command(image.eprom.command(), "Bus set to")?;
    link.command(":EMUON", "Emulator Running")?;
    Ok(device)
}

struct Link<'a, P> {
    port: &'a mut P,
    /// Received, but not yet looked at.
    buffer: Vec<u8>,
    timing: Timing,
    cancel: &'a AtomicBool,
    /// Waiting may be cancelled. Later a frame has to be complete, or the device
    /// would take the next command for data.
    connecting: bool,
}

impl<P: Read + Write> Link<'_, P> {
    /// Wait for the device and stop the emulation.
    fn connect(&mut self) -> Result<Device, Error> {
        // Text sent to the boot loader would delay the start, so let it finish. If the
        // device loads a stored image first, dots arrive until it is done.
        self.wait(self.timing.boot, |l| l.contains("HW: "))?;
        for _ in 0..3 {
            // Firmware up to 2.0rc4 calls it :dml. The empty line ends what may be left
            // of an interrupted command.
            for command in ["\n:EMUOFF", ":dml"] {
                self.send_line(command)?;
                let Some(line) = self.wait(self.timing.reply, |l| l.contains("HW: "))? else {
                    continue;
                };
                self.settle()?;
                let device = Device { hardware: field(&line, "HW: "), firmware: field(&line, "FW: ") };
                return if device.firmware.starts_with(['0', '1']) {
                    Err(Error::OldFirmware(device.firmware))
                } else {
                    Ok(device)
                };
            }
        }
        Err(Error::NotFound)
    }

    fn command(&mut self, command: &'static str, answer: &str) -> Result<(), Error> {
        self.send_line(command)?;
        match self.wait(self.timing.reply, |l| l.contains(answer))? {
            Some(_) => Ok(()),
            None => Err(Error::NoReply(command)),
        }
    }

    /// Write bytes into the memory of the device.
    fn frame(&mut self, address: u16, data: &[u8]) -> Result<(), Error> {
        for _ in 0..3 {
            if let Err(e) = self.command(":SBN", "->in") {
                match e {
                    // A stray byte before the command may have spoilt it.
                    Error::NoReply(_) => self.send(b"\n")?,
                    e => return Err(e),
                }
                continue;
            }
            let mut frame = format!("{address}\n{}\n", data.len()).into_bytes();
            frame.extend_from_slice(data);
            self.send(&frame)?;
            let sent = Instant::now();
            let ack = self.wait(self.timing.ack, |l| l.contains("ACK"))?;
            if ack.is_some() && sent.elapsed() < self.timing.late {
                return Ok(());
            }
        }
        Err(Error::Unstable(address))
    }

    fn send_line(&mut self, text: &str) -> Result<(), Error> {
        self.send(format!("{text}\r\n").as_bytes())
    }

    fn send(&mut self, data: &[u8]) -> Result<(), Error> {
        // Serial ports give up a write after their timeout, so small pieces.
        let give_up = Instant::now() + Duration::from_secs(3);
        let mut rest = data;
        while !rest.is_empty() {
            match self.port.write(&rest[..rest.len().min(64)]) {
                Ok(n) => rest = &rest[n..],
                Err(e) if is_timeout(&e) => {}
                Err(e) => return Err(e.into()),
            }
            if !rest.is_empty() && Instant::now() > give_up {
                return Err(io::Error::from(ErrorKind::TimedOut).into());
            }
        }
        // Not every driver can do it; the time limits have room for the transfer.
        let _ = self.port.flush();
        Ok(())
    }

    /// Skip lines up to the wanted one. `None` if it does not come in time.
    fn wait(&mut self, time: Duration, wanted: impl Fn(&str) -> bool) -> Result<Option<String>, Error> {
        let mut give_up = Instant::now() + time;
        loop {
            while let Some(end) = self.buffer.iter().position(|&b| b == b'\n') {
                let line: Vec<u8> = self.buffer.drain(..=end).collect();
                let line = String::from_utf8_lossy(&line).trim().to_string();
                if wanted(&line) {
                    return Ok(Some(line));
                }
            }
            if self.connecting && self.cancel.load(Ordering::Relaxed) {
                return Err(Error::Cancelled);
            }
            if Instant::now() > give_up {
                return Ok(None);
            }
            if self.receive()? && self.buffer.iter().all(|b| b".\r\n".contains(b)) {
                // One dot for every 128 bytes that the device loads from its EEPROM.
                give_up = Instant::now() + time;
            }
        }
    }

    /// Let the rest of an answer arrive and drop it.
    fn settle(&mut self) -> Result<(), Error> {
        let start = Instant::now();
        let mut last = start;
        while last.elapsed() < self.timing.quiet && start.elapsed() < self.timing.reply {
            if self.receive()? {
                last = Instant::now();
            }
        }
        self.buffer.clear();
        Ok(())
    }

    /// Read what is there. `false` if nothing came.
    fn receive(&mut self) -> Result<bool, Error> {
        let mut bytes = [0; 256];
        match self.port.read(&mut bytes) {
            Ok(n) => {
                self.buffer.extend_from_slice(&bytes[..n]);
                Ok(n > 0)
            }
            Err(e) if is_timeout(&e) => Ok(false),
            Err(e) => Err(e.into()),
        }
    }
}

fn is_timeout(e: &io::Error) -> bool {
    matches!(e.kind(), ErrorKind::TimedOut | ErrorKind::Interrupted | ErrorKind::WouldBlock)
}

/// `-> HW: v2.1, FW: 2.0rc12, SPI: 0, …`; older versions add ` @ 115200` to the first.
fn field(line: &str, name: &str) -> String {
    let rest = line.split_once(name).map_or("", |(_, rest)| rest);
    rest.split([',', '@']).next().unwrap_or("").trim().to_string()
}
