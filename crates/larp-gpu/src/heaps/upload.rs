//! Short-horizon demand for the upload pool. All accounting is protected by
//! POOLS. No Windows queries, waiting or heap creation under that lock.
use super::{HEADROOM, MOST, WARM_COMMIT_FLOOR};

const WINDOW_MS: u64 = 125;
const CHECK_BYTES: u64 = 4 << 20;
const BASE: u64 = MOST * 2;

// Holding a spare has a lower commit threshold than growing the pool.
const LARGE_COMMIT_FLOOR: u64 = 1 << 30;
const BURST_HOLD_MS: u64 = 30_000;

pub(super) fn can_hold_large(
    memory: Option<[u64; 4]>, ram: Option<u64>, commit: Option<u64>,
) -> bool {
    memory.is_some_and(|[_, _, budget, used]| budget > 0 && used <= budget / 4 * 3)
        && ram.is_some_and(|n| n >= HEADROOM)
        && commit.is_some_and(|n| n >= LARGE_COMMIT_FLOOR)
}

#[derive(Default)]
pub(super) struct Flow {
    epoch: u64,
    previous: i64,
    current: i64,
    since_check: u64,
    next_request: u64,
    demand: bool,
    burst_until: u64,
}

impl Flow {
    pub(super) const ZERO: Self = Self {
        epoch: 0, previous: 0, current: 0, since_check: 0, next_request: 0,
        demand: false, burst_until: 0,
    };

    pub(super) fn missed(&mut self) {
        self.demand = true;
    }

    // Sample once per sweep. Either a real miss or a refill request
    // (even if it was denied) signals a recent burst.
    pub(super) fn large_reserve(
        &mut self, now: u64, warming: bool, commit: Option<u64>, block: u64,
    ) -> usize {
        if std::mem::take(&mut self.demand) {
            self.burst_until = now.saturating_add(BURST_HOLD_MS);
        }
        let extra = (warming || now < self.burst_until)
            && commit.is_some_and(|n| n >= LARGE_COMMIT_FLOOR + block);
        2 + usize::from(extra)
    }

    fn advance(&mut self, now: u64) {
        let epoch = now / WINDOW_MS;
        if epoch > self.epoch {
            self.previous = if epoch - self.epoch == 1 { self.current } else { 0 };
            self.current = 0;
            self.epoch = epoch;
        }
    }

    // Measure growth in live pieces, not turnover. A run of small cuts
    // triggers the same check as a large one once it crosses 4 MiB.
    pub(super) fn take(&mut self, now: u64, len: u64) -> bool {
        self.advance(now);
        self.current += len as i64;
        self.since_check += len;
        if self.since_check < CHECK_BYTES || now < self.next_request {
            return false;
        }
        self.since_check = 0;
        true
    }

    pub(super) fn give(&mut self, now: u64, len: u64) {
        self.advance(now);
        self.current -= len as i64;
    }

    // Two buckets cover 125..250 ms. Include room for two maximum
    // requests even after a quiet period. Never forecast over two heaps.
    pub(super) fn target(&mut self, now: u64, block: u64) -> u64 {
        self.advance(now);
        let net = (self.previous + self.current).max(0) as u64;
        let span = WINDOW_MS + now % WINDOW_MS;
        (BASE + net.saturating_mul(2 * WINDOW_MS) / span).min(2 * block)
    }

    pub(super) fn requested(&mut self, now: u64) {
        self.demand = true;
        self.next_request = now + 25;
    }

    pub(super) fn denied(&mut self, now: u64) {
        self.next_request = now + 500;
    }
}

#[derive(Default, Debug)]
pub(super) struct Space {
    pub(super) bytes: u64,
    pub(super) usable: u64,
    pub(super) empty: usize,
}

impl Space {
    pub(super) fn add(&mut self, free: u64) {
        self.bytes += free;
        self.usable += free / MOST * MOST;
    }

    // Fragments cannot serve a full-size upload. Bound speculation even
    // when the pool has many holes, and always allow a real miss to grow.
    pub(super) fn needs(&self, target: u64, block: u64) -> bool {
        self.usable < target && self.empty < 2 && self.bytes < 3 * block
    }
}

pub(super) fn can_add(
    memory: Option<[u64; 4]>, ram: Option<u64>, commit: Option<u64>, block: u64,
) -> bool {
    memory.is_some_and(|[_, _, budget, used]| budget > 0 && used.saturating_add(block) <= budget / 4 * 3)
        && ram.is_some_and(|n| n >= HEADROOM + block)
        && commit.is_some_and(|n| n >= WARM_COMMIT_FLOOR + block)
}

// Under pressure service the miss with one maximum-size block instead of
// committing a full 64/128 MiB at once. Every legal cut still fits.
pub(super) fn miss_size(block: u64, ram: Option<u64>, commit: Option<u64>, pressure: bool) -> u64 {
    if pressure || ram.is_none_or(|n| n < HEADROOM + block)
        || commit.is_none_or(|n| n < WARM_COMMIT_FLOOR + block)
    {
        MOST
    } else {
        block
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    const MI: u64 = 1 << 20;
    const BIG: u64 = 128 * MI;
    const SMALL: u64 = 64 * MI;
    const BRIDGE: u64 = 12_058_624;

    #[test]
    fn third_large_spare_follows_burst_startup_and_commit() {
        for block in [BIG, SMALL] {
            let mut f = Flow::ZERO;
            let room = Some(LARGE_COMMIT_FLOOR + block);
            assert_eq!(f.large_reserve(0, false, room, block), 2);
            assert_eq!(f.large_reserve(0, true, room, block), 3);
            assert_eq!(f.large_reserve(1, true, None, block), 2);
            f.requested(10);
            assert_eq!(f.large_reserve(11, false, room, block), 3);
            assert_eq!(f.large_reserve(12, false, Some(LARGE_COMMIT_FLOOR + block - 1), block), 2);
            assert_eq!(f.large_reserve(10 + BURST_HOLD_MS, false, room, block), 3);
            assert_eq!(f.large_reserve(11 + BURST_HOLD_MS, false, room, block), 2);
            f.missed();
            assert_eq!(f.large_reserve(12 + BURST_HOLD_MS, false, room, block), 3);
            assert_eq!(f.large_reserve(12 + 2 * BURST_HOLD_MS, false, room, block), 2);
        }
    }

    #[test]
    fn holding_large_spares_requires_known_headroom() {
        let mem = Some([0, 0, 4 * BIG, 3 * BIG]);
        let ram = Some(HEADROOM);
        let commit = Some(LARGE_COMMIT_FLOOR);
        assert!(can_hold_large(mem, ram, commit));
        assert!(!can_add(mem, ram, commit, MOST));
        assert!(!can_hold_large(None, ram, commit));
        assert!(!can_hold_large(mem, None, commit));
        assert!(!can_hold_large(mem, ram, None));
        assert!(!can_hold_large(Some([0; 4]), ram, commit));
        assert!(!can_hold_large(Some([0, 0, 4 * BIG, 3 * BIG + 1]), ram, commit));
        assert!(!can_hold_large(mem, Some(HEADROOM - 1), commit));
        assert!(!can_hold_large(mem, ram, Some(LARGE_COMMIT_FLOOR - 1)));
    }

    #[test]
    fn bridge_size_and_small_bursts_both_reach_the_check() {
        let mut f = Flow::ZERO;
        assert!(f.take(0, BRIDGE));
        assert!(f.target(0, BIG) > BASE);
        for _ in 0..3 {
            assert!(!f.take(1, MI));
        }
        assert!(f.take(1, MI));
        f.requested(1);
        assert!(!f.take(25, BRIDGE));
        assert!(f.take(26, BRIDGE));
        f.denied(26);
        assert!(!f.take(525, BRIDGE));
        assert!(f.take(526, BRIDGE));
    }

    #[test]
    fn every_aligned_request_size_can_trigger_a_check() {
        for len in (super::super::STEP..=MOST).step_by(super::super::STEP as usize) {
            let mut f = Flow::ZERO;
            let cuts = CHECK_BYTES.div_ceil(len);
            for _ in 1..cuts {
                assert!(!f.take(0, len));
            }
            assert!(f.take(0, len));
            assert!(f.target(0, BIG) > BASE);
        }
    }

    #[test]
    fn turnover_cancels_and_spikes_expire() {
        let mut f = Flow::ZERO;
        for _ in 0..64 {
            f.take(1, BRIDGE);
            f.give(2, BRIDGE);
        }
        assert_eq!(f.target(3, BIG), BASE);
        for _ in 0..20 { f.take(100, BRIDGE); }
        assert_eq!(f.target(125, BIG), 2 * BIG);
        assert_eq!(f.target(125, SMALL), 2 * SMALL);
        assert_eq!(f.target(250, BIG), BASE);
        f.give(251, BRIDGE);
        assert_eq!(f.target(252, BIG), BASE);
    }

    #[test]
    fn a_scattered_pool_can_need_room_but_cannot_grow_without_bound() {
        let mut s = Space::default();
        for _ in 0..4 { s.add(24 * MI); }
        assert!(s.needs(BASE, BIG));
        for _ in 0..12 { s.add(24 * MI); }
        assert!(!s.needs(BASE, BIG));
        let mut spare = Space::default();
        spare.add(SMALL);
        assert!(!spare.needs(BASE, SMALL));
        assert!(spare.needs(BASE + MI, SMALL));
    }

    #[test]
    fn both_card_sizes_keep_headroom_and_always_fit_the_largest_cut() {
        for b in [SMALL, BIG] {
            let ram = Some(HEADROOM + b);
            let commit = Some(WARM_COMMIT_FLOOR + b);
            let shared = Some([0, 0, 4 * b, 2 * b]);
            assert!(can_add(shared, ram, commit, b));
            assert!(!can_add(Some([0, 0, 4 * b, 2 * b + 1]), ram, commit, b));
            assert!(!can_add(shared, ram, Some(WARM_COMMIT_FLOOR + b - 1), b));
            assert!(!can_add(shared, None, commit, b));
            assert!(!can_add(None, ram, commit, b));
            assert_eq!(miss_size(b, ram, commit, false), b);
            assert_eq!(miss_size(b, ram, commit, true), MOST);
            assert_eq!(miss_size(b, ram, None, false), MOST);
            assert_eq!(miss_size(b, ram, Some(1), false), MOST);
        }
    }
}
