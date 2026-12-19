//! Optional manual FSR 2x pacing. Only one prepared original may be outstanding.
//! The interpolation is already queued for presentation when we sample its
//! completion. Use the GPU cadence, not submission jitter, for the next slot.

use std::time::{Duration, Instant};

pub(crate) fn adaptive() -> bool {
    static ENABLED: std::sync::OnceLock<bool> = std::sync::OnceLock::new();
    *ENABLED.get_or_init(|| {
        std::env::var("LARP_FG_PACING").is_ok_and(|s| s.trim().eq_ignore_ascii_case("adaptive"))
    })
}

#[derive(Default)]
pub(crate) struct Clock {
    last_ready: Option<Instant>,
    period: Option<Duration>,
    pending: Option<Pending>,
    wake_lag: Duration,
}

struct Pending {
    generated: u64,
    deadline: Instant,
    anchored: bool,
    last_poll: Instant,
}

impl Clock {
    pub(crate) fn pending(&self) -> bool {
        self.pending.is_some()
    }

    pub(crate) fn start(&mut self, generated: u64, now: Instant, estimate: Duration) {
        debug_assert!(!self.pending());
        self.period
            .get_or_insert(estimate.clamp(Duration::from_millis(8), Duration::from_millis(100)));
        self.pending = Some(Pending {
            generated,
            deadline: now
                + (estimate * 3).clamp(Duration::from_millis(60), Duration::from_millis(160)),
            anchored: false,
            last_poll: now,
        });
    }

    // None means idle or cancelled. Zero means present the prepared original now.
    pub(crate) fn wait(&mut self, completed: u64, now: Instant) -> Option<Duration> {
        // GetCompletedValue returns UINT64_MAX after device removal. It is
        // never a completed copy, including after the first fence sample.
        if completed == u64::MAX {
            *self = Self::default();
            return None;
        }
        let p = self.pending.as_mut()?;
        if !p.anchored {
            if now >= p.deadline {
                self.last_ready = None;
                self.period = None;
                self.wake_lag = Duration::ZERO;
                return Some(Duration::ZERO);
            }
            if completed < p.generated {
                p.last_poll = now;
                return Some(Duration::from_micros(500).min(p.deadline - now));
            }
            // The fence crossed between polls. Limit the correction if this
            // thread was descheduled for much longer than the polling period.
            let uncertainty = now.saturating_duration_since(p.last_poll) / 2;
            let ready = now - uncertainty.min(Duration::from_millis(1));
            let mut period = self.period.expect("started pair");
            if let Some(last) = self.last_ready {
                // Clamp the innovation rather than rejecting persistent rate changes.
                let delta = ready
                    .saturating_duration_since(last)
                    .clamp(period / 2, period * 2);
                period = (period * 3 + delta) / 4;
            }
            self.last_ready = Some(ready);
            self.period = Some(period.clamp(Duration::from_millis(8), Duration::from_millis(100)));
            // Account for scheduler lag and a short driver/queue handoff.
            // Do not busy-spin, or compensate by more than a quarter slot.
            let slot = (period / 2).clamp(Duration::from_millis(4), Duration::from_millis(50));
            let lead = self.wake_lag + Duration::from_micros(950);
            p.deadline = ready + slot - lead.min(slot / 4);
            p.anchored = true;
        } else if now >= p.deadline {
            let lag = (now - p.deadline).min(Duration::from_millis(3));
            self.wake_lag = (self.wake_lag * 7 + lag) / 8;
        }
        Some(p.deadline.saturating_duration_since(now))
    }

    pub(crate) fn finish(&mut self) {
        self.pending = None;
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    fn ms(n: u64) -> Duration {
        Duration::from_millis(n)
    }

    #[test]
    fn late_gpu_does_not_collapse_the_pair() {
        let t = Instant::now();
        let mut clock = Clock::default();
        assert_eq!(clock.wait(0, t), None);
        clock.start(7, t, ms(32));
        assert!(clock.wait(6, t + ms(25)).unwrap() > Duration::ZERO);
        assert_eq!(
            clock.wait(7, t + ms(26)),
            Some(Duration::from_micros(14550))
        );
        assert!(clock.wait(8, t + ms(38)).unwrap() > Duration::ZERO);
        assert_eq!(clock.wait(8, t + ms(42)), Some(Duration::ZERO));
        clock.finish();
        assert!(!clock.pending());
    }

    #[test]
    fn tracks_gpu_rate_and_recovers_from_stalls() {
        let mut t = Instant::now();
        let mut c = Clock::default();
        for i in 1..=30 {
            c.start(i, t, ms(33));
            let gap = c.wait(i, t + ms(7)).unwrap();
            if i == 30 {
                assert!(gap >= ms(10) && gap < ms(11));
            }
            c.finish();
            t += ms(24);
        }
        c.start(31, t, ms(30));
        assert_eq!(c.wait(30, t + ms(91)), Some(Duration::ZERO));
        c.finish();
        c.start(32, t + ms(100), ms(32));
        assert_eq!(c.wait(u64::MAX, t + ms(101)), None);
        assert!(!c.pending());
    }

    #[test]
    fn device_loss_cancels_the_pair_before_and_after_the_anchor() {
        let t = Instant::now();
        for anchored in [false, true] {
            let mut c = Clock::default();
            c.start(5, t, ms(32));
            if anchored {
                assert!(c.wait(5, t + ms(1)).unwrap() > Duration::ZERO);
            }
            assert_eq!(c.wait(u64::MAX, t + ms(20)), None);
            assert!(!c.pending());
            assert_eq!(c.wait(6, t + ms(30)), None);
        }
    }

    #[test]
    fn late_wakeups_are_compensated_but_do_not_collapse_slots() {
        let t = Instant::now();
        let mut c = Clock::default();
        for i in 1..=64 {
            let start = t + ms(i * 32);
            c.start(i, start, ms(32));
            assert!(c.wait(i - 1, start + ms(10)).unwrap() > Duration::ZERO);
            let ready = start + ms(11);
            let gap = c.wait(i, ready).unwrap();
            assert!(gap >= Duration::from_micros(11500));
            if i == 64 {
                assert!(gap < ms(13));
            }
            assert_eq!(c.wait(i, ready + gap + ms(2)), Some(Duration::ZERO));
            c.finish();
        }
    }

    #[test]
    fn follows_large_sustained_rate_changes() {
        let mut c = Clock::default();
        let t = Instant::now();
        for i in 0..32 {
            let now = t + ms(45 * i);
            c.start(i, now, ms(12));
            let delay = c.wait(i, now).unwrap();
            if i == 31 {
                assert!(delay > ms(21) && delay < ms(22));
            }
            c.finish();
        }
    }
}
