//! Frame generation paused while the camera moves fast (a driven vehicle):
//! there the shadow and lower edge of what the camera follows stay put on
//! the screen over ground that streams past, the motion vectors carry the
//! ground's motion under them, and FSR's generated pictures draw them out
//! behind it. While the camera's speed in the world is over
//! `LARP_FG_PAUSE_SPEED` units a second (the title's units, metres: 10 by
//! default, `0` or `off`: never), the title's own frames are shown as they
//! are; generation comes back once the speed has stayed under 70% of that
//! for [`HOLD`] frames, so it does not flap at the threshold.

use std::sync::OnceLock;
use std::time::{Duration, Instant};

/// The default threshold, units (metres) a second: about 36 km/h, over a
/// run on foot, under a vehicle at speed.
const DEFAULT_THRESHOLD: f32 = 10.0;
/// Generation resumes under this share of the threshold.
const RESUME_SHARE: f32 = 0.7;
/// Frames under the resume speed before generation resumes.
const HOLD: u32 = 30;
/// The smoothing's weight of each new sample.
const ALPHA: f32 = 0.25;
/// A move longer than this between two frames is a jump (a cut, a
/// teleport), not a speed.
const JUMP: f32 = 30.0;
/// Samples further apart than this start the measure again.
const GAP: Duration = Duration::from_millis(500);

/// The threshold `LARP_FG_PAUSE_SPEED` asks for; `None`: never paused.
pub(crate) fn threshold() -> Option<f32> {
    static THRESHOLD: OnceLock<Option<f32>> = OnceLock::new();
    *THRESHOLD.get_or_init(|| {
        let asked = std::env::var("LARP_FG_PAUSE_SPEED").unwrap_or_default();
        let t = parse(&asked);
        match t {
            Some(t) => tracing::info!(
                threshold = t,
                resume = t * RESUME_SHARE,
                "frame generation: paused while the camera moves faster than this (units a second, \
                 LARP_FG_PAUSE_SPEED; 0 turns it off)"
            ),
            None => tracing::info!("frame generation: never paused for the camera's speed (LARP_FG_PAUSE_SPEED=0)"),
        }
        t
    })
}

fn parse(asked: &str) -> Option<f32> {
    let asked = asked.trim().to_ascii_lowercase();
    match asked.as_str() {
        "" | "default" | "on" => Some(DEFAULT_THRESHOLD),
        "0" | "off" | "false" | "no" => None,
        n => match n.parse::<f32>() {
            Ok(v) if v.is_finite() && v > 0.0 => Some(v),
            Ok(_) => None,
            Err(_) => {
                tracing::warn!(asked = n, default = DEFAULT_THRESHOLD, "frame generation: LARP_FG_PAUSE_SPEED is no number; the default is taken");
                Some(DEFAULT_THRESHOLD)
            }
        },
    }
}

/// The camera's speed, smoothed, and whether generation is paused for it.
#[derive(Default)]
pub(crate) struct Speed {
    last: Option<([f32; 3], Instant)>,
    smoothed: f32,
    paused: bool,
    calm: u32,
    /// Since the last report: the fastest smoothed speed, and frames seen
    /// and paused.
    peak: f32,
    seen: u64,
    held: u64,
}

impl Speed {
    /// The camera at `position` at `now`: whether this frame is shown as it
    /// is for the camera's speed over `threshold`.
    pub(crate) fn observe(&mut self, position: [f32; 3], now: Instant, threshold: f32) -> bool {
        if let Some((at, then)) = self.last.replace((position, now)) {
            let dt = now.saturating_duration_since(then);
            let moved = (0..3).map(|i| (position[i] - at[i]).powi(2)).sum::<f32>().sqrt();
            if dt > GAP {
                self.smoothed = 0.0;
            } else if moved <= JUMP && !dt.is_zero() {
                let speed = moved / dt.as_secs_f32().max(1e-3);
                self.smoothed += ALPHA * (speed - self.smoothed);
            }
        }
        if self.smoothed > threshold {
            self.paused = true;
            self.calm = 0;
        } else if self.paused {
            if self.smoothed < threshold * RESUME_SHARE {
                self.calm += 1;
                if self.calm >= HOLD {
                    self.paused = false;
                    self.calm = 0;
                }
            } else {
                self.calm = 0;
            }
        }
        self.peak = self.peak.max(self.smoothed);
        self.seen += 1;
        self.held += u64::from(self.paused);
        self.paused
    }

    /// The fastest speed and the share of frames paused since the last
    /// call, if any frame was seen.
    pub(crate) fn take_report(&mut self) -> Option<(f32, f32)> {
        if self.seen == 0 {
            return None;
        }
        let report = (self.peak, self.held as f32 / self.seen as f32);
        (self.peak, self.seen, self.held) = (0.0, 0, 0);
        Some(report)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Drives `s` at `speed` units a second for `frames` frames of 1/60 s
    /// along x, from `x` at `t`: whether each was paused.
    fn drive(s: &mut Speed, speed: f32, frames: u32, x: &mut f32, t: &mut Instant) -> Vec<bool> {
        let step = Duration::from_micros(16_667);
        (0..frames)
            .map(|_| {
                *x += speed * step.as_secs_f32();
                *t += step;
                s.observe([*x, 0.0, 0.0], *t, 10.0)
            })
            .collect()
    }

    #[test]
    fn walking_is_never_paused() {
        let (mut s, mut x, mut t) = (Speed::default(), 0.0, Instant::now());
        assert!(drive(&mut s, 6.0, 300, &mut x, &mut t).iter().all(|p| !p));
    }

    #[test]
    fn driving_pauses_and_stopping_resumes_after_the_hold() {
        let (mut s, mut x, mut t) = (Speed::default(), 0.0, Instant::now());
        let fast = drive(&mut s, 20.0, 60, &mut x, &mut t);
        assert!(!fast[0]);
        assert!(*fast.last().unwrap());
        // Slowing just under the threshold keeps it paused.
        assert!(drive(&mut s, 9.0, 60, &mut x, &mut t).iter().all(|p| *p));
        // Stopped: resumes, but not at once.
        let stopped = drive(&mut s, 0.0, 60, &mut x, &mut t);
        assert!(stopped[0]);
        assert!(!*stopped.last().unwrap());
    }

    #[test]
    fn a_jump_or_a_gap_is_no_speed() {
        let mut s = Speed::default();
        let t = Instant::now();
        s.observe([0.0; 3], t, 10.0);
        assert!(!s.observe([500.0, 0.0, 0.0], t + Duration::from_millis(16), 10.0));
        assert!(!s.observe([520.0, 0.0, 0.0], t + Duration::from_secs(2), 10.0));
    }

    #[test]
    fn the_switch() {
        assert_eq!(parse(""), Some(DEFAULT_THRESHOLD));
        assert_eq!(parse("0"), None);
        assert_eq!(parse("off"), None);
        assert_eq!(parse("15"), Some(15.0));
        assert_eq!(parse("-3"), None);
    }
}
