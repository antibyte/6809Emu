//! Sounds of a 5.25" floppy drive, made from what the emulated drive does.
//!
//! There are no recordings. The spindle motor hums and whirs with its speed, the
//! disk rubs in its jacket once per turn, and every step of the head knocks on
//! the chassis: a short blow excites a few damped resonances. The chassis keeps
//! ringing between the steps, so a long seek becomes the typical rattle at the
//! step rate, while single steps are heard as clicks.
//!
//! One sample is rendered for every sample of the board sound, so both streams
//! have the same length and stay together.

use std::collections::VecDeque;
use std::f32::consts::TAU;

use crate::ay38910::AUDIO_SAMPLE_RATE;
use crate::board_sound::AUDIO_BUFFER_CAP;

const RATE: f32 = AUDIO_SAMPLE_RATE as f32;
/// 300 turns per minute.
const TURN_HZ: f32 = 5.0;
/// Time constants of the spindle: the motor pulls it up, friction stops it.
const SPIN_UP_S: f32 = 0.12;
const SPIN_DOWN_S: f32 = 0.22;

/// Motor tones: multiples of the turn (so they follow the speed) and level.
const MOTOR_TONES: [(f32, f32); 5] =
    [(12.0, 0.0050), (24.0, 0.0085), (48.0, 0.0060), (72.0, 0.0035), (168.0, 0.0016)];
/// Bearing rumble and rubbing of the disk.
const RUMBLE: f32 = 0.05;
const RUB: f32 = 0.060;

/// Resonances of head carriage and chassis: Hz, decay in ms, level.
const MODES: [(f32, f32, f32); 7] = [
    (112.0, 13.0, 0.0165),
    (228.0, 11.0, 0.0150),
    (415.0, 8.0, 0.0140),
    (790.0, 6.0, 0.0170),
    (1480.0, 4.0, 0.0220),
    (2650.0, 2.6, 0.0260),
    (4300.0, 1.5, 0.0240),
];
/// Longest time anything rings after a blow.
const RING_SAMPLES: u32 = AUDIO_SAMPLE_RATE / 5;
/// Decay of the blow itself.
const BLOW_S: f32 = 0.00025;
/// The four phases of the stepper motor do not pull equally.
const PHASE_LEVEL: [f32; 4] = [1.0, 0.84, 0.95, 0.78];
/// No two drives sound the same.
const DRIVE_PITCH: [f32; 4] = [1.0, 0.92, 1.07, 0.96];

/// A blow on the chassis that starts in `delay` samples.
#[derive(Debug, Clone, Copy, Default)]
struct Blow {
    delay: u32,
    level: f32,
}

/// Damped resonance.
#[derive(Debug, Clone, Copy, Default)]
struct Resonance {
    a1: f32,
    a2: f32,
    gain: f32,
    y1: f32,
    y2: f32,
}

impl Resonance {
    fn tune(&mut self, hz: f32, decay_ms: f32, gain: f32) {
        let w = TAU * hz / RATE;
        let r = (-1000.0 / (decay_ms * RATE)).exp();
        self.a1 = 2.0 * r * w.cos();
        self.a2 = r * r;
        // A single pulse then rings with about `gain`, whatever the frequency.
        self.gain = gain * w.sin();
    }

    fn next(&mut self, input: f32) -> f32 {
        let y = self.a1 * self.y1 - self.a2 * self.y2 + self.gain * input;
        self.y2 = self.y1;
        self.y1 = y;
        y
    }
}

#[derive(Debug, Clone)]
pub(crate) struct FloppySound {
    motor: bool,
    /// Speed of the spindle, 1 = 300 rpm, and its position in the turn.
    speed: f32,
    angle: f32,
    blows: [Blow; 6],
    resonances: [Resonance; MODES.len()],
    /// Samples until the last blow has faded away.
    ringing: u32,
    random: u32,
    /// Low-passed noise: rumble, lower and upper edge of the rubbing.
    rumble: f32,
    rub: [f32; 2],
    buffer: VecDeque<f32>,
}

impl Default for FloppySound {
    fn default() -> Self {
        let mut sound = Self {
            motor: false,
            speed: 0.0,
            angle: 0.0,
            blows: [Blow::default(); 6],
            resonances: [Resonance::default(); MODES.len()],
            ringing: 0,
            random: 0x2545_F491,
            rumble: 0.0,
            rub: [0.0; 2],
            buffer: VecDeque::new(),
        };
        sound.tune(1.0);
        sound
    }
}

impl FloppySound {
    /// The head of `drive` moves to `cylinder`.
    pub fn step(&mut self, drive: usize, cylinder: usize) {
        let pitch = DRIVE_PITCH[drive % 4] * (1.0 + 0.02 * self.noise());
        self.tune(pitch);
        let level = PHASE_LEVEL[cylinder % 4] * (1.0 + 0.1 * self.noise());
        self.blow(0.0, level);
        // The rotor overshoots and swings back into its detent.
        let back = 2.4 + 0.3 * self.noise();
        self.blow(back, -0.45 * level);
    }

    /// The lever of `drive` is closed over a new disk or opened.
    pub fn lever(&mut self, drive: usize, closed: bool) {
        self.tune(0.85 * DRIVE_PITCH[drive % 4]);
        if closed {
            self.blow(0.0, 0.5);
            self.blow(55.0, 1.2);
        } else {
            self.blow(0.0, 1.1);
            self.blow(38.0, -0.4);
        }
    }

    fn tune(&mut self, pitch: f32) {
        for (resonance, (hz, decay, gain)) in self.resonances.iter_mut().zip(MODES) {
            resonance.tune(hz * pitch, decay, gain);
        }
    }

    fn blow(&mut self, delay_ms: f32, level: f32) {
        let delay = (delay_ms * RATE / 1000.0) as u32;
        // Six are plenty; otherwise the weakest one gives way.
        if let Some(slot) =
            self.blows.iter_mut().min_by(|a, b| a.level.abs().total_cmp(&b.level.abs()))
        {
            *slot = Blow { delay, level };
        }
        self.ringing = self.ringing.max(delay + RING_SAMPLES);
    }

    /// White noise, -1..1.
    fn noise(&mut self) -> f32 {
        self.random ^= self.random << 13;
        self.random ^= self.random >> 17;
        self.random ^= self.random << 5;
        self.random as f32 / u32::MAX as f32 * 2.0 - 1.0
    }

    /// Render `samples` samples. All motors run together; `disk` tells whether
    /// any of them turns a disk.
    pub fn render(&mut self, samples: u32, motor: bool, disk: bool) {
        if motor != self.motor {
            self.motor = motor;
            // The head goes down on the disk, or up again.
            self.blow(0.0, if motor { 0.45 } else { 0.25 });
        }
        for _ in 0..samples {
            let sample = self.spindle(disk) + self.knocks();
            if self.buffer.len() >= AUDIO_BUFFER_CAP {
                self.buffer.pop_front();
            }
            self.buffer.push_back(sample.clamp(-0.9, 0.9));
        }
    }

    fn spindle(&mut self, disk: bool) -> f32 {
        if self.motor {
            self.speed += (1.0 - self.speed) / (SPIN_UP_S * RATE);
        } else if self.speed > 0.0 {
            self.speed -= (self.speed + 0.05) / (SPIN_DOWN_S * RATE);
        }
        if self.speed <= 0.0 {
            self.speed = 0.0;
            return 0.0;
        }
        self.angle = (self.angle + TURN_HZ * self.speed / RATE).fract();
        let turn = TAU * self.angle;
        // A slightly bent disk loads the motor once per turn.
        let load = 1.0 + 0.15 * turn.sin();
        let mut out = 0.0;
        for (multiple, level) in MOTOR_TONES {
            out += level * (multiple * turn).sin();
        }
        out *= load;

        let noise = self.noise();
        self.rumble += 0.012 * (noise - self.rumble);
        out += RUMBLE * self.rumble;
        if disk {
            self.rub[0] += 0.055 * (noise - self.rub[0]);
            self.rub[1] += 0.30 * (noise - self.rub[1]);
            // It drags at two places of the jacket, at one more than the other.
            let bump = |at: f32| (0.5 + 0.5 * (turn - at).cos()).powi(4);
            let drag = 0.22 + 0.78 * bump(1.0) + 0.30 * bump(4.4);
            out += RUB * drag * (self.rub[1] - self.rub[0]);
        }
        out * self.speed
    }

    fn knocks(&mut self) -> f32 {
        if self.ringing == 0 {
            return 0.0;
        }
        self.ringing -= 1;
        let mut force = 0.0;
        for blow in &mut self.blows {
            if blow.delay > 0 {
                blow.delay -= 1;
            } else {
                force += blow.level;
                blow.level *= 1.0 - 1.0 / (BLOW_S * RATE);
                if blow.level.abs() < 1e-4 {
                    blow.level = 0.0;
                }
            }
        }
        // Metal on metal: the blow is rough, not a clean pulse.
        let force = force * (0.65 + 0.3 * self.noise());
        let out = self.resonances.iter_mut().map(|r| r.next(force)).sum();
        if self.ringing == 0 {
            for resonance in &mut self.resonances {
                (resonance.y1, resonance.y2) = (0.0, 0.0);
            }
        }
        out
    }

    /// Take all rendered samples.
    pub fn drain(&mut self) -> Vec<f32> {
        self.buffer.drain(..).collect()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    const MS: u32 = AUDIO_SAMPLE_RATE / 1000;

    fn peak(samples: &[f32]) -> f32 {
        samples.iter().fold(0.0, |m, s| m.max(s.abs()))
    }

    fn rms(samples: &[f32]) -> f32 {
        (samples.iter().map(|s| s * s).sum::<f32>() / samples.len() as f32).sqrt()
    }

    /// The motor at full speed, without the start.
    fn running(disk: bool) -> (FloppySound, Vec<f32>) {
        let mut sound = FloppySound::default();
        sound.render(AUDIO_SAMPLE_RATE, true, disk);
        sound.drain();
        sound.render(AUDIO_SAMPLE_RATE, true, disk);
        let hum = sound.drain();
        (sound, hum)
    }

    #[test]
    fn a_drive_at_rest_is_silent() {
        let mut sound = FloppySound::default();
        sound.render(1000, false, true);
        assert_eq!(sound.drain(), vec![0.0; 1000]);
        assert!(sound.drain().is_empty());
    }

    #[test]
    fn the_motor_hums_and_runs_down() {
        let (mut sound, hum) = running(true);
        assert!((0.004..0.03).contains(&rms(&hum)), "rms {}", rms(&hum));
        // The disk adds its rubbing.
        assert!(rms(&hum) > 1.05 * rms(&running(false).1));
        sound.render(1200 * MS, false, true);
        let end = sound.drain();
        assert!(rms(&end[(200 * MS) as usize..(300 * MS) as usize]) > 0.0005);
        assert!(end[(1000 * MS) as usize..].iter().all(|s| *s == 0.0));
    }

    #[test]
    fn every_step_is_heard() {
        let (mut sound, hum) = running(true);
        for cylinder in 1..=5 {
            sound.step(0, cylinder);
            sound.render(60 * MS, true, true);
            let step = sound.drain();
            let click = peak(&step[..(5 * MS) as usize]);
            assert!((0.08..0.5).contains(&click), "step {cylinder}: {click}");
            assert!(click > 3.0 * peak(&hum));
            // It has faded before the next one.
            assert!(peak(&step[(50 * MS) as usize..]) < 0.2 * click);
        }
    }

    /// Starting a system inserts several disks at once.
    #[test]
    fn levers_do_not_clip() {
        let mut sound = FloppySound::default();
        sound.lever(0, true);
        sound.lever(1, true);
        sound.render(300 * MS, false, false);
        let level = peak(&sound.drain());
        assert!((0.1..0.7).contains(&level), "{level}");
    }

    #[test]
    fn a_long_seek_does_not_clip() {
        for rate in [3, 6, 12, 20, 30] {
            let (mut sound, _) = running(true);
            for cylinder in 0..80 {
                sound.step(cylinder % 4, cylinder);
                sound.render(rate * MS, true, true);
            }
            let level = peak(&sound.drain());
            assert!((0.1..0.7).contains(&level), "{rate} ms: {level}");
        }
    }

    #[test]
    fn the_buffer_is_bounded() {
        let mut sound = FloppySound::default();
        sound.render(3 * AUDIO_SAMPLE_RATE, true, true);
        assert_eq!(sound.drain().len(), AUDIO_BUFFER_CAP);
    }
}
