//! Uploads to a model of the device: the command loop of its firmware, the static RAM
//! with the switched address lines, and the serial EEPROM.

use std::collections::VecDeque;
use std::io::{self, ErrorKind, Read, Write};
use std::sync::atomic::{AtomicBool, Ordering};
use std::thread::sleep;
use std::time::{Duration, Instant};

use eprom_emu::{upload, Device, Eprom, Error, Image, Keep, Step, Timing};

const MS: Duration = Duration::from_millis(1);

#[derive(Clone, Copy, PartialEq)]
enum Version {
    V16,
    Rc4,
    Rc12,
}

enum State {
    Line,
    /// `Serial.parseInt` for the address (none yet) or the length.
    Number { address: Option<u16>, digits: String },
    /// `Serial.readBytes(buffer, length + 1)`: the line end comes first.
    Data { address: u16, bytes: Vec<u8>, missing: usize },
}

struct Nano {
    version: Version,
    state: State,
    line: String,
    out: VecDeque<u8>,
    /// Text still to come, with its time.
    later: VecDeque<(Instant, String)>,
    ready: Instant,
    heard: Instant,
    /// `Serial.setTimeout`, one second in the real firmware.
    patience: Duration,
    ram: Vec<u8>,
    stored: Vec<u8>,
    bus: Eprom,
    save: bool,
    autoload: bool,
    stored_type: Option<Eprom>,
    running: bool,
    /// Lose the bytes with these running numbers on the way to the device.
    lose: Vec<usize>,
    received: usize,
    /// Every so many bytes one gets lost.
    lose_every: usize,
    unplug_after: usize,
}

impl Nano {
    fn new(version: Version) -> Self {
        Nano {
            version,
            state: State::Line,
            line: String::new(),
            out: VecDeque::new(),
            later: VecDeque::new(),
            ready: Instant::now(),
            heard: Instant::now(),
            patience: 300 * MS,
            ram: vec![0; 0x1_0000],
            stored: vec![0xEE; 0x1_0000],
            bus: Eprom::M27512,
            save: false,
            autoload: false,
            stored_type: None,
            running: false,
            lose: vec![],
            received: 0,
            lose_every: usize::MAX,
            unplug_after: usize::MAX,
        }
    }

    /// The Arduino restarts when the port is opened: silence, then the banner.
    fn restarting(mut self) -> Self {
        self.ready = Instant::now() + 60 * MS;
        let banner = format!("-> Bus set to 27512 EPROM Memory\r\nOption: x\r\n\r\nEmulator Started, waiting for computer contol\r\n{}", self.about());
        self.later.push_back((self.ready, banner));
        self
    }

    fn about(&self) -> String {
        let (rate, version) = match self.version {
            Version::V16 => (" @ 115200", "1.6"),
            Version::Rc4 => (" @ 115200", "2.0rc4"),
            Version::Rc12 => ("", "2.0rc12"),
        };
        format!("-> HW: v2.1{rate}, FW: {version}, SPI: 0, Auto: 0, Last EPROM: 27512, mygeekyhobby.com 2020 :)\r\n")
    }

    fn say(&mut self, text: &str) {
        self.out.extend(text.as_bytes());
        self.out.extend(b"\r\n");
    }

    fn set_bus(&mut self, eprom: Eprom) {
        self.bus = eprom;
        self.say(&format!("-> Bus set to {} EPROM Memory", eprom.name()));
    }

    /// Address lines that the type of the EPROM switches off are low.
    fn address(&self, address: usize) -> usize {
        address
            & match self.bus {
                Eprom::M2716 => 0x07FF,
                Eprom::M2732 => 0x0FFF,
                Eprom::M2764 | Eprom::M28C64 => 0x1FFF,
                Eprom::M27128 => 0x3FFF,
                Eprom::M27256 => 0x7FFF,
                Eprom::M27512 => 0xFFFF,
                Eprom::M28C256 => 0xBFFF,
            }
    }

    /// What the target system reads. The socket of a 28C256 has A14 where the device has A15.
    fn socket(&self, address: usize) -> u8 {
        assert!(self.running, "the target system is held in reset");
        let pins = match self.bus {
            Eprom::M28C256 => address & 0x3FFF | (address & 0x4000) << 1 | 0x4000,
            // Pins above the size of the chip carry other signals.
            _ => address | !(self.bus.size() - 1) & 0xFFFF,
        };
        self.ram[self.address(pins)]
    }

    fn byte(&mut self, byte: u8) {
        self.heard = Instant::now();
        match &mut self.state {
            State::Line => match byte {
                b'\r' => {}
                b'\n' => {
                    let line = std::mem::take(&mut self.line);
                    self.execute(&line);
                }
                _ => self.line.push(byte as char),
            },
            State::Number { digits, .. } => {
                if byte.is_ascii_digit() {
                    digits.push(byte as char);
                } else if !digits.is_empty() {
                    // It is only looked at; the next one reads it.
                    self.number_done();
                    self.byte(byte);
                }
            }
            State::Data { bytes, missing, .. } => {
                bytes.push(byte);
                *missing -= 1;
                if *missing == 0 {
                    self.data_done();
                }
            }
        }
    }

    fn number_done(&mut self) {
        let State::Number { address, digits } = &self.state else { unreachable!() };
        let value: usize = digits.parse().unwrap_or(0);
        self.state = match *address {
            None => State::Number { address: Some(value as u16), digits: String::new() },
            Some(address) => {
                assert!(value <= 512, "overruns the buffer");
                State::Data { address, bytes: vec![], missing: value + 1 }
            }
        };
    }

    fn data_done(&mut self) {
        let State::Data { address, mut bytes, missing } = std::mem::replace(&mut self.state, State::Line) else { unreachable!() };
        // The firmware writes all bytes, received or not.
        bytes.extend(vec![0x55; missing]);
        for (i, &b) in bytes[1..].iter().enumerate() {
            let at = address as usize + i;
            let line = self.address(at);
            self.ram[line] = b;
            if self.save {
                self.stored[at] = b;
            }
        }
        self.say("ACK");
    }

    fn execute(&mut self, line: &str) {
        let rc12 = self.version == Version::Rc12;
        let types: &[(&str, Eprom)] = &[
            (":ini16", Eprom::M2716),
            (":ini32", Eprom::M2732),
            (":ini64", Eprom::M2764),
            (":ini128", Eprom::M27128),
            (":ini256", Eprom::M27256),
            (":ini512", Eprom::M27512),
            (":iniE64", Eprom::M28C64),
            (":iniE256", Eprom::M28C256),
        ];
        match line {
            "" if rc12 => self.say(">"),
            ":EMUOFF" if rc12 => self.stop(),
            ":dml" if !rc12 => self.stop(),
            ":EMUON" => {
                self.running = true;
                self.say("-> Emulator Running.");
            }
            ":iniSPI0" | ":iniSPI1" => {
                self.save = line.ends_with('1');
                self.say(if self.save { "-> SPI save ON" } else { "-> SPI save OFF" });
            }
            ":iniAuto0" | ":iniAuto1" => {
                self.autoload = line.ends_with('1');
                self.say(if self.autoload { "-> Auto Load ON" } else { "-> Auto Load OFF" });
            }
            ":SBN" if self.version != Version::V16 => {
                self.say("->in");
                self.state = State::Number { address: None, digits: String::new() };
            }
            _ => {
                if let Some((_, eprom)) = types.iter().find(|(c, _)| *c == line) {
                    if rc12 || !line.contains('E') {
                        self.set_bus(*eprom);
                        if self.save {
                            self.stored_type = Some(*eprom);
                        }
                    }
                }
            }
        }
    }

    fn stop(&mut self) {
        self.running = false;
        let about = self.about();
        self.say(about.trim());
        self.set_bus(Eprom::M27512);
    }
}

impl Write for Nano {
    fn write(&mut self, data: &[u8]) -> io::Result<usize> {
        // A port takes part of the data, or nothing before its time runs out.
        self.received += 1;
        if self.received.is_multiple_of(5) {
            return Err(ErrorKind::TimedOut.into());
        }
        let taken = data.len().min(50);
        for &byte in &data[..taken] {
            self.received += 1;
            if self.received > self.unplug_after {
                return Err(ErrorKind::BrokenPipe.into());
            }
            let in_frame = matches!(self.state, State::Data { .. });
            if in_frame && (self.received.is_multiple_of(self.lose_every) || self.lose.contains(&self.received)) {
                self.heard = Instant::now();
                continue;
            }
            // The boot loader swallows what comes too early.
            if Instant::now() >= self.ready {
                self.byte(byte);
            }
        }
        Ok(taken)
    }

    fn flush(&mut self) -> io::Result<()> {
        Ok(())
    }
}

impl Read for Nano {
    fn read(&mut self, buf: &mut [u8]) -> io::Result<usize> {
        if self.heard.elapsed() > self.patience {
            match self.state {
                State::Line => {}
                State::Number { .. } => self.number_done(),
                State::Data { .. } => self.data_done(),
            }
            self.heard = Instant::now();
        }
        while self.later.front().is_some_and(|(t, _)| Instant::now() >= *t) {
            let (_, text) = self.later.pop_front().unwrap();
            self.out.extend(text.as_bytes());
        }
        if self.out.is_empty() {
            sleep(MS);
            return Err(ErrorKind::TimedOut.into());
        }
        // Lines arrive in pieces.
        let n = buf.len().min(7).min(self.out.len());
        for slot in &mut buf[..n] {
            *slot = self.out.pop_front().unwrap();
        }
        Ok(n)
    }
}

/// Shorter than for the real device, in the same proportions.
fn quick() -> Timing {
    Timing { boot: 300 * MS, reply: 250 * MS, ack: 1500 * MS, late: 200 * MS, quiet: 10 * MS }
}

fn image(eprom: Eprom) -> Image {
    let mut image = Image::new(eprom, (0x1_0000 - eprom.size()) as u16).unwrap();
    // All byte values, line ends and digits included, and different in every block.
    let data: Vec<u8> = (0..eprom.size()).map(|i| (i ^ ((i >> 8) * 7)) as u8).collect();
    image.place(image.base as usize, &data);
    image
}

fn send(nano: &mut Nano, image: &Image, keep: Keep) -> Result<Device, Error> {
    upload(nano, image, keep, quick(), &AtomicBool::new(false), &mut |_| {})
}

fn assert_socket(nano: &Nano, image: &Image) {
    let seen: Vec<u8> = (0..image.bytes.len()).map(|a| nano.socket(a)).collect();
    assert!(seen == image.bytes, "{} differs", image.eprom.name());
}

#[test]
fn every_type_arrives_in_the_socket() {
    for version in [Version::Rc4, Version::Rc12] {
        for eprom in Eprom::ALL {
            let mut nano = Nano::new(version).restarting();
            let image = image(eprom);
            let result = send(&mut nano, &image, Keep::No);
            if version == Version::Rc4 && matches!(eprom, Eprom::M28C64 | Eprom::M28C256) {
                assert!(matches!(result, Err(Error::UnknownEprom(e)) if e == eprom));
                assert!(!nano.running);
                continue;
            }
            let device = result.unwrap();
            assert_eq!(device.hardware, "v2.1");
            assert_eq!(device.firmware, if version == Version::Rc4 { "2.0rc4" } else { "2.0rc12" });
            assert_socket(&nano, &image);
        }
    }
}

#[test]
fn works_without_restart_and_with_a_half_command_left_over() {
    for version in [Version::Rc4, Version::Rc12] {
        let mut nano = Nano::new(version);
        nano.bus = Eprom::M2716;
        nano.running = true;
        nano.line = ":SB".into();
        let image = image(Eprom::M27256);
        send(&mut nano, &image, Keep::No).unwrap();
        assert_socket(&nano, &image);
    }
}

#[test]
fn waits_while_the_device_loads_its_stored_image() {
    let mut nano = Nano::new(Version::Rc12);
    let start = Instant::now();
    nano.later.push_back((start, "Option: Auto load\r\n->  Loading 2764 EPROM from SPI\r\n".into()));
    // Three times as long as an answer may take.
    for i in 1..=18 {
        nano.later.push_back((start + 50 * MS * i, if i % 6 == 0 { "..\r\n".into() } else { "..".into() }));
    }
    nano.ready = start + 910 * MS;
    let about = nano.about();
    nano.later.push_back((nano.ready, format!("-> Bus set to 2764 EPROM Memory\r\nDone loading\r\n{about}")));
    let image = image(Eprom::M2764);
    send(&mut nano, &image, Keep::No).unwrap();
    assert!(start.elapsed() > 900 * MS);
    assert_socket(&nano, &image);
}

#[test]
fn lost_bytes_are_sent_again() {
    let image = image(Eprom::M2716);
    let mut nano = Nano::new(Version::Rc12);
    nano.lose = vec![400, 401, 1300];
    send(&mut nano, &image, Keep::No).unwrap();
    assert_socket(&nano, &image);

    let mut nano = Nano::new(Version::Rc12);
    nano.lose_every = 100;
    assert!(matches!(send(&mut nano, &image, Keep::No), Err(Error::Unstable(0))));
    assert!(!nano.running, "a broken image must not run");
}

#[test]
fn stores_the_image_on_request_only() {
    let first = image(Eprom::M27128);
    let mut nano = Nano::new(Version::Rc12);
    send(&mut nano, &first, Keep::Store { autoload: true }).unwrap();
    assert_socket(&nano, &first);
    assert_eq!(nano.stored[..0x4000], first.bytes);
    assert_eq!((nano.stored_type, nano.autoload), (Some(Eprom::M27128), true));

    // Another image for now: the stored one and its type stay.
    let second = Image::new(Eprom::M2732, 0xF000).unwrap();
    send(&mut nano, &second, Keep::No).unwrap();
    assert_socket(&nano, &second);
    assert_eq!(nano.stored[..0x4000], first.bytes);
    assert_eq!((nano.stored_type, nano.autoload), (Some(Eprom::M27128), true));

    send(&mut nano, &second, Keep::Store { autoload: false }).unwrap();
    assert_eq!((nano.stored_type, nano.autoload), (Some(Eprom::M2732), false));
}

#[test]
fn other_devices_are_told_apart() {
    let image = image(Eprom::M2716);
    let mut old = Nano::new(Version::V16).restarting();
    assert!(matches!(send(&mut old, &image, Keep::No), Err(Error::OldFirmware(v)) if v == "1.6"));

    // Something that answers nothing, and something that never stops talking.
    struct Other(&'static [u8]);
    impl Read for Other {
        fn read(&mut self, buf: &mut [u8]) -> io::Result<usize> {
            sleep(MS);
            if self.0.is_empty() {
                return Err(ErrorKind::TimedOut.into());
            }
            buf[..self.0.len()].copy_from_slice(self.0);
            Ok(self.0.len())
        }
    }
    impl Write for Other {
        fn write(&mut self, data: &[u8]) -> io::Result<usize> {
            Ok(data.len())
        }
        fn flush(&mut self) -> io::Result<()> {
            Err(ErrorKind::Unsupported.into())
        }
    }
    for talk in [&b""[..], b"$GPGGA,123519,4807.038,N\r\n"] {
        let start = Instant::now();
        let result = upload(&mut Other(talk), &image, Keep::No, quick(), &AtomicBool::new(false), &mut |_| {});
        assert!(matches!(result, Err(Error::NotFound)));
        assert!(start.elapsed() < Duration::from_secs(5));
    }
}

#[test]
fn can_be_cancelled_and_repeated() {
    let image = image(Eprom::M2764);
    let mut nano = Nano::new(Version::Rc12);
    let cancel = AtomicBool::new(false);
    let mut steps = vec![];
    let result = upload(&mut nano, &image, Keep::No, quick(), &cancel, &mut |step| {
        steps.push(step);
        if matches!(step, Step::Sending { done: 1024, .. }) {
            cancel.store(true, Ordering::Relaxed);
        }
    });
    assert!(matches!(result, Err(Error::Cancelled)));
    assert!(!nano.running);
    assert_eq!(steps[0], Step::Connecting);
    assert_eq!(steps[1], Step::Sending { done: 0, total: 0x2000 });
    assert_eq!(steps.last(), Some(&Step::Sending { done: 1024, total: 0x2000 }));

    send(&mut nano, &image, Keep::No).unwrap();
    assert_socket(&nano, &image);

    // While waiting for the device, too, and at once.
    let start = Instant::now();
    let result = upload(&mut nano, &image, Keep::No, Timing::default(), &AtomicBool::new(true), &mut |_| {});
    assert!(matches!(result, Err(Error::Cancelled)));
    assert!(start.elapsed() < 500 * MS);
}

#[test]
fn unplugging_ends_the_upload() {
    let mut nano = Nano::new(Version::Rc12);
    nano.unplug_after = 1500;
    let result = send(&mut nano, &image(Eprom::M2764), Keep::No);
    assert!(matches!(result, Err(Error::Io(e)) if e.kind() == ErrorKind::BrokenPipe));
}

#[test]
fn images_take_what_lies_in_their_range() {
    assert!(Image::new(Eprom::M2764, 0xE001).is_none());
    assert!(Image::new(Eprom::M27512, 0).is_some());

    let mut image = Image::new(Eprom::M2764, 0xC000).unwrap();
    assert_eq!(image.reset_vector(), None, "the vectors are elsewhere");
    image.place(0xBFFE, &[1, 2, 3, 4]);
    image.place(0xDFFF, &[5, 6]);
    assert_eq!(image.bytes[..3], [3, 4, 0xFF]);
    assert_eq!(image.bytes[0x1FFF], 5);
    assert_eq!((image.used, image.outside, image.first_outside), (3, 3, Some(0xBFFE)));

    let mut image = Image::new(Eprom::M2716, 0xF800).unwrap();
    assert_eq!(image.reset_vector(), Some(0xFFFF));
    image.place(0xFFFE, &[0xF8, 0x10, 0x99]);
    assert_eq!(image.reset_vector(), Some(0xF810));
    assert_eq!((image.outside, image.first_outside), (1, Some(0x1_0000)));
}
