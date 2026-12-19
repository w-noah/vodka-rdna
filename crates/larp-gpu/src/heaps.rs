//! Host buffers cut from heaps of ours, for the buffers a frame makes and
//! lets go.
//!
//! A committed buffer is an allocation of the graphics kernel's on
//! Microsoft's runtime (`crate::made`): made and freed every frame by the
//! hundred, they keep the card at paging work. A placed buffer is a piece of
//! a heap that stays: making one maps nothing, and letting it go gives its
//! piece back for the next. vkd3d-proton cuts its buffers so by itself.
//!
//! A piece is whole multiples of 64 KiB, the alignment D3D12 places a
//! buffer on; it is given back when the host destroys the buffer, by a
//! private-data object of the buffer's that the host releases then (as
//! `crate::host`'s `Gone`). The layer lets a buffer go only once the
//! submissions that name it have finished (`crate::host::retire`, a list's
//! reset), so a piece is never taken again while the card may use it.
//!
//! What a piece holds when it is taken again is what the buffer before it
//! held: a committed buffer starts zeroed, a placed one does not. So only
//! buffers whose taker writes every byte it reads later are cut here: upload
//! memory the CPU fills, read-back buffers a copy fills, ray tracing's
//! structures, scratch, decoded inputs, instance arrays and compacted sizes
//! (zeroed by their maker), and a list's indirect arguments. Host copies of
//! title memory, which are read where nothing was written, stay committed
//! (the fed graphics heap's is placed over a heap of its own, new and
//! zeroed: `Host::uav_buffer_in_heap`).
//!
//! A piece may also be taken with no buffer in it ([`Tiles`]): the memory
//! that tiles of a reserved buffer are mapped to, ray tracing's structure
//! memory and positions' pool (`crate::sparse`), whose takers write every
//! byte before it is read too. Those two never move and lie in small card
//! heaps of their own ([`Kind::CardTilesFixed`], [`FIXED_TILE_HEAP`]).
//!
//! **Heaps go back.** A piece is taken from the fullest heap that has room
//! for it, so that pieces gather in few heaps and the others empty. A heap
//! with every piece free is released, but for one spare of each kind kept
//! empty for the next buffers (uploads keep a bounded burst reserve): made and let go every frame, they would
//! otherwise make and release a heap at the boundary. When memory use
//! reaches the target on a tight-budget card, the sweep can release a card
//! spare that has stayed empty for several seconds. A heap's number stays
//! its own while it lives (pieces name it); a released
//! one's number is taken by the next heap made. Releasing is safe once every
//! piece is free: a buffer's piece is given back when the host destroys the
//! buffer, and a [`Tiles`] only once no tile is mapped to it and no
//! submission may use it.
//!
//! **The lock.** `POOLS` protects the table of heaps and their free pieces.
//! The driver call that makes a heap is made outside the pool lock; the heap is
//! installed under the lock afterwards, its number looked for again there
//! ([`take`]). A heap is released after the lock is let go ([`put_back`]).

mod upload;

use std::collections::BTreeMap;
use std::ffi::c_void;
use std::sync::Mutex;
use std::sync::atomic::{AtomicU32, AtomicU64, Ordering};

use windows::Win32::Graphics::Direct3D12::*;
use windows::Win32::Graphics::Dxgi::Common::DXGI_SAMPLE_DESC;
use windows::core::{GUID, HRESULT, IUnknown, Interface};

/// A heap's size, and the largest buffer cut from one (larger ones are
/// committed, as before).
const HEAP: u64 = 128 << 20;
const MOST: u64 = 32 << 20;
/// What a buffer is placed on (`D3D12_DEFAULT_RESOURCE_PLACEMENT_ALIGNMENT`).
const STEP: u64 = 64 << 10;
/// Let buffers made every frame keep reusing the spare under pressure.
const SPARE_IDLE_MS: u64 = 5_000;

/// A heap's size for [`Kind::CardTilesFixed`]. Port of the standalone
/// fixed-heap sizing of LarpCity PR #5692 (commit `15e0c686`), without the
/// PR's chunk moves. Its chunks are the ray tracing structures' single
/// tiles (`crate::rt` `BLOCK_CHUNK`, 64 KiB) and the positions' pool's
/// 1 MiB (`crate::rt` `POOL_CHUNK`), let go in no order and never moved, so
/// a heap goes back only once its last chunk does. Among the frame's
/// buffers in the card's [`HEAP`]s they kept those from emptying; in heaps
/// of 16 MiB of their own a 6 GB card still kept 13 of them with 125-145 MB
/// free after the world loaded. In 4 MiB heaps: 39 heaps holding 15-38 MB
/// free, about 90 MB back to the texture streamer, fps unchanged (#5692).
const FIXED_TILE_HEAP: u64 = 4 << 20;

/// Where a buffer's memory is and how it is reached.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
#[repr(usize)]
pub(crate) enum Kind {
    /// The card's memory; shaders may write it.
    Card = 0,
    /// Upload memory, mapped for writing.
    Upload = 1,
    /// Read-back memory.
    ReadBack = 2,
    /// System memory the CPU maps (write-back) and shaders read and write
    /// (`Host::shared_buffer`'s).
    Shared = 3,
    /// The card's memory for [`Tiles`] of chunks that never move: ray
    /// tracing's structures and positions' pool (`crate::sparse`), in heaps
    /// of [`FIXED_TILE_HEAP`] apart from the buffers a frame makes (LarpCity
    /// #5692). Chosen by [`tiles`] only; callers ask for [`Kind::Card`].
    CardTilesFixed = 4,
}

/// How many [`Kind`]s there are.
const KINDS: usize = 5;

/// A heap's size on a card with under [`SMALL_CARD`] of its own memory. A
/// heap goes back only when every piece of it is free, and the buffers a
/// frame makes come and go a few megabytes at a time: half the size lets a
/// heap empty sooner, and the spare kept empty is half as large.
/// (LarpCity PR #5691.)
const SMALL_CARD_HEAP: u64 = 64 << 20;
const SMALL_CARD: u64 = 10 << 30;

/// The heap size for a card of `dedicated` bytes of its own memory (0:
/// unknown).
/// (LarpCity PR #5691.)
fn heap_size_for(dedicated: u64) -> u64 {
    if dedicated != 0 && dedicated < SMALL_CARD { SMALL_CARD_HEAP } else { HEAP }
}

/// The heaps' size for the run, by the adapter's memory at the first heap.
/// (LarpCity PR #5691.)
fn heap_size() -> u64 {
    static SIZE: std::sync::OnceLock<u64> = std::sync::OnceLock::new();
    if let Some(&size) = SIZE.get() {
        return size;
    }
    // Before the host is made the default, not kept: each heap keeps its own size.
    let Some(host) = crate::host::host() else { return HEAP };
    *SIZE.get_or_init(|| heap_size_for(host.adapter_memory()))
}

/// The size of a new heap of `kind`: [`FIXED_TILE_HEAP`] for tiles that
/// never move, else [`heap_size`] (smaller on a card under [`SMALL_CARD`]).
fn heap_size_of(kind: Kind) -> u64 {
    match kind {
        Kind::CardTilesFixed => FIXED_TILE_HEAP,
        _ => heap_size(),
    }
}

impl Kind {
    /// Where its heaps lie, for `crate::hostmem`.
    fn place(self) -> crate::hostmem::Place {
        if self.on_card() { crate::hostmem::Place::Card } else { crate::hostmem::Place::Pc }
    }

    /// Whether its heaps are in the card's own memory.
    fn on_card(self) -> bool {
        matches!(self, Kind::Card | Kind::CardTilesFixed)
    }
}

struct Heap {
    heap: ID3D12Heap,
    /// Its size ([`heap_size_of`] its kind).
    size: u64,
    /// Free pieces: offset to length, none touching another.
    free: BTreeMap<u64, u64>,
    /// Their bytes.
    free_bytes: u64,
    /// When a DEFAULT or upload heap became completely free, cleared on reuse.
    empty_since: Option<u64>,
}

impl Heap {
    fn empty(&self) -> bool {
        self.free_bytes == self.size
    }
}

#[derive(Default)]
struct Pool {
    /// By number; `None`: released, the number free for the next heap made.
    heaps: Vec<Option<Heap>>,
    growth: Growth,
    flow: upload::Flow,
}

#[derive(Clone, Copy, Default, Debug, PartialEq, Eq)]
enum Growth {
    #[default]
    Ready,
    RetryAfter(u64),
    Unsupported,
}

impl Growth {
    fn allowed(self, now: u64) -> bool {
        match self {
            Self::Ready => true,
            Self::RetryAfter(deadline) => now >= deadline,
            Self::Unsupported => false,
        }
    }

    fn failed(self, error: Option<HRESULT>, now: u64) -> Self {
        if self != Self::Unsupported && error == Some(HRESULT(crate::object::E_OUTOFMEMORY)) {
            Self::RetryAfter(now.saturating_add(1_000))
        } else {
            Self::Unsupported
        }
    }
}

// SAFETY: D3D12 heaps are free-threaded.
unsafe impl Send for Pool {}

static POOLS: Mutex<[Pool; KINDS]> = Mutex::new([const { Pool {
    heaps: Vec::new(), growth: Growth::Ready, flow: upload::Flow::ZERO,
} }; KINDS]);

/// Buffers placed, buffers given back, pieces lost (a buffer that took no
/// private data), heaps released.
static COUNT: [AtomicU64; 4] = [const { AtomicU64::new(0) }; 4];

fn pools() -> std::sync::MutexGuard<'static, [Pool; KINDS]> {
    POOLS.lock().unwrap_or_else(|e| e.into_inner())
}

// Adapted from iPixzl/larp's upload burst handling. Keep VODKA's
// five independent heap kinds, variable sizes and card pressure policy.
static GROWTH: [Mutex<()>; KINDS] = [const { Mutex::new(()) }; KINDS];
const UPLOAD_LIMIT: usize = 8;
const UPLOAD_IDLE_MS: u64 = 10_000;
const HEADROOM: u64 = 3 << 30;

fn adaptive() -> bool {
    static ON: std::sync::OnceLock<bool> = std::sync::OnceLock::new();
    *ON.get_or_init(|| {
        std::env::var("LARP_UPLOAD_ADAPTIVE").is_ok_and(|s| s.trim() == "1")
            && crate::perf_flags::heap_grow_one() && crate::perf_flags::upload_heap_retain()
    })
}

fn chunked() -> bool {
    static ON: std::sync::OnceLock<bool> = std::sync::OnceLock::new();
    *ON.get_or_init(|| std::env::var("LARP_UPLOAD_CHUNKED").is_ok_and(|s| s.trim() == "1"))
}

/// The adaptive worker is the sole caller. Keep the forecast and admission
/// test at nominal scale. Only the cost of one speculative allocation changes.
fn refill_size(block: u64, chunked: bool) -> u64 {
    if chunked { MOST } else { block }
}

fn exact_max() -> bool {
    static ON: std::sync::OnceLock<bool> = std::sync::OnceLock::new();
    *ON.get_or_init(|| std::env::var("LARP_UPLOAD_EXACT_MAX").is_ok_and(|s| s.trim() == "1"))
}

// A whole staging arena can arrive on the submission path immediately
// after another cut consumed part of the last spare. Do not make that
// caller pay for extra unused capacity. Keep smaller cuts and refills
// on their existing policy and preserve the startup reserve.
fn demand_block(block: u64, len: u64, exact: bool, holding: bool) -> u64 {
    if exact && !holding && len == MOST { MOST } else { block }
}

fn large_retain() -> bool {
    static ON: std::sync::OnceLock<bool> = std::sync::OnceLock::new();
    *ON.get_or_init(|| std::env::var("LARP_UPLOAD_LARGE_RETAIN").is_ok_and(|s| s.trim() == "1"))
}

fn space(pool: &Pool) -> upload::Space {
    let mut room = upload::Space::default();
    for h in pool.heaps.iter().flatten() {
        room.empty += usize::from(h.empty());
        for &free in h.free.values() {
            room.add(free);
        }
    }
    room
}

// Record every successful cut exactly once, including the first one in a
// new heap. Do not query the driver or wake the worker under POOLS.
fn after_take(pool: &mut Pool, len: u64, block: u64) -> bool {
    let now = crate::host::now_ms();
    if !pool.flow.take(now, len) || PRESSURE.load(Ordering::Relaxed)
        || pool.growth != Growth::Ready || crate::pipeline::startup_active()
    {
        return false;
    }
    let target = pool.flow.target(now, block);
    if !space(pool).needs(target, block) {
        return false;
    }
    pool.flow.requested(now);
    true
}

// Move a bounded burst of upload allocations to the initial pipeline hold.
// The target counts *all* upload heaps, including those already in use.
const WARM_TARGET: usize = 10;
const WARM_MAX_NEW: usize = 7;
const WARM_START_ROOM: u64 = 5 << 30;
const WARM_COMMIT_FLOOR: u64 = 1536 << 20;
const WARM_WINDOW_MS: u64 = 120_000;
const WARM_PENDING: u64 = u64::MAX;
static WARM_UNTIL: AtomicU64 = AtomicU64::new(0);

// Pipeline startup can take longer than the entire retention window.
// Start the countdown on the first sweep after the hold. A later hold
// cannot extend an already running window. Memory guards still apply.
fn warm_window(until: &AtomicU64, now: u64, holding: bool) -> bool {
    let deadline = until.load(Ordering::Relaxed);
    if deadline != WARM_PENDING || holding {
        return now < deadline;
    }
    let end = now.saturating_add(WARM_WINDOW_MS).min(WARM_PENDING - 1);
    let deadline = match until.compare_exchange(WARM_PENDING, end, Ordering::Relaxed, Ordering::Relaxed) {
        Ok(_) => end,
        Err(other) => other,
    };
    now < deadline
}

fn prewarm() -> bool {
    static ON: std::sync::OnceLock<bool> = std::sync::OnceLock::new();
    adaptive() || *ON.get_or_init(|| std::env::var("LARP_UPLOAD_PREWARM").is_ok_and(|s| s.trim() == "1"))
}

fn warm_room(memory: Option<[u64; 4]>, ram: Option<u64>, commit: Option<u64>, growing: bool) -> bool {
    let extra = if growing { HEAP } else { 0 };
    memory.is_some_and(|[_, _, budget, used]| budget > 0 && used.saturating_add(extra) <= budget / 4 * 3)
        && ram.is_some_and(|n| n >= if growing { WARM_START_ROOM } else { HEADROOM })
        && commit.is_some_and(|n| n >= if growing { WARM_START_ROOM } else { WARM_COMMIT_FLOOR })
}

fn can_warm(total: usize, empty: usize, made: usize) -> bool {
    total < WARM_TARGET && empty < UPLOAD_LIMIT && made < WARM_MAX_NEW
}

fn warm_once() {
    static START: std::sync::Once = std::sync::Once::new();
    if START.is_completed() || !crate::pipeline::startup_active() {
        return;
    }
    let Some(host) = crate::host::host() else { return };
    START.call_once(|| {
        let device = host.device.clone();
        let worker = std::thread::Builder::new().name("larp-upload-warm".into()).spawn(move || {
            let start = std::time::Instant::now();
            let mut made = 0;
            let i = Kind::Upload as usize;
            while made < WARM_MAX_NEW && crate::pipeline::startup_active() {
                // As with request_growth, only a miss waits. Release the growth
                // mutex after each attempt. Never hold POOLS across CreateHeap.
                let _guard = GROWTH[i].lock().unwrap_or_else(|e| e.into_inner());
                if PRESSURE.load(Ordering::Relaxed) || !crate::pipeline::startup_active() {
                    break;
                }
                let ram = crate::host::available_physical_ram();
                let commit = crate::host::available_commit_headroom();
                if !warm_room(host.video_memory(), ram, commit, true) {
                    tracing::info!(?ram, ?commit, made, "upload prewarm limited by memory");
                    break;
                }
                {
                    let pools = pools();
                    let pool = &pools[i];
                    let total = pool.heaps.iter().flatten().count();
                    let empty = pool.heaps.iter().flatten().filter(|h| h.empty()).count();
                    if pool.growth != Growth::Ready || !can_warm(total, empty, made) {
                        break;
                    }
                }
                if grow_sized(&device, Kind::Upload, 0, heap_size_of(Kind::Upload), Purpose::Warm).is_none() {
                    break;
                }
                made += 1;
            }
            tracing::info!(made, ms = start.elapsed().as_millis() as u64, "upload prewarm complete");
        });
        if let Err(e) = worker {
            tracing::warn!(error = %e, "upload prewarm worker unavailable");
        }
    });
}

#[derive(Clone, Copy, PartialEq, Eq)]
enum Purpose {
    Normal,
    Warm,
    Refill,
}

fn publish_warm(holding: bool, pressure: bool, total: usize, empty: usize) -> bool {
    holding && !pressure && can_warm(total, empty, 0)
}

static PRESSURE: std::sync::atomic::AtomicBool = std::sync::atomic::AtomicBool::new(false);

fn needs_room(pool: &Pool) -> bool {
    pool.growth == Growth::Ready && !PRESSURE.load(Ordering::Relaxed)
        && pool.heaps.iter().flatten().flat_map(|h| h.free.values()).map(|n| n / MOST).sum::<u64>() < 2
}

// Called only by the existing single worker. Recheck the forecast after
// waiting for the growth mutex. A synchronous miss may already have won.
fn refill(device: &ID3D12Device) {
    let i = Kind::Upload as usize;
    let block = heap_size_of(Kind::Upload);
    if PRESSURE.load(Ordering::Relaxed) || crate::pipeline::startup_active() {
        return;
    }
    {
        let mut pools = pools();
        let pool = &mut pools[i];
        let target = pool.flow.target(crate::host::now_ms(), block);
        if pool.growth != Growth::Ready || !space(pool).needs(target, block) {
            return;
        }
    }
    let memory = crate::host::host().and_then(|h| h.video_memory());
    let ram = crate::host::available_physical_ram();
    let commit = crate::host::available_commit_headroom();
    let allowed = upload::can_add(memory, ram, commit, block);
    if !allowed {
        pools()[i].flow.denied(crate::host::now_ms());
    } else if !PRESSURE.load(Ordering::Relaxed) && !crate::pipeline::startup_active() {
        let size = refill_size(block, chunked());
        let _ = grow_sized(device, Kind::Upload, 0, size, Purpose::Refill);
    }
}

fn request_growth(device: &ID3D12Device) {
    use std::sync::{OnceLock, mpsc};
    static WORKER: OnceLock<Option<mpsc::SyncSender<()>>> = OnceLock::new();
    let worker = WORKER.get_or_init(|| {
        let (tx, rx) = mpsc::sync_channel(1);
        let device = device.clone();
        let work = move || {
            while rx.recv().is_ok() {
                let _growth = GROWTH[Kind::Upload as usize].lock().unwrap_or_else(|e| e.into_inner());
                if adaptive() {
                    refill(&device);
                    continue;
                }
                let needed = needs_room(&pools()[Kind::Upload as usize]);
                if needed {
                    let _ = grow(&device, Kind::Upload, 0);
                }
            }
        };
        std::thread::Builder::new().name("larp-upload-heaps".into()).spawn(work).ok().map(|_| tx)
    });
    if let Some(tx) = worker {
        let _ = tx.try_send(());
    }
}

fn trim_upload(empty: usize, since: Option<u64>, now: u64, pressure: bool) -> bool {
    pressure || (empty > 2 && since.is_some_and(|t| now.saturating_sub(t) >= UPLOAD_IDLE_MS))
}

// Preserve the original first-fit order when there is no reservation.
fn cold_spare(
    mut cold: impl Iterator<Item = (usize, u64)>, large: usize, reserve: usize,
) -> Option<usize> {
    if reserve == 0 {
        return cold.next().map(|(i, _)| i);
    }
    cold.filter(|&(_, size)| size <= MOST || large > reserve)
        .min_by_key(|&(_, size)| size)
        .map(|(i, _)| i)
}

/// Trim one cold spare per tick, or all empty uploads under memory pressure.
/// Freeing a heap can enter the driver, so release after unlocking the table.
pub(crate) fn second() {
    if !crate::perf_flags::upload_heap_retain() && !crate::perf_flags::heap_grow_one() {
        return;
    }
    let memory = crate::host::host().and_then(|h| h.video_memory());
    let pressure = memory.is_some_and(|[_, _, budget, used]| budget > 0 && used > budget / 4 * 3);
    PRESSURE.store(pressure, Ordering::Relaxed);
    if !crate::perf_flags::upload_heap_retain() {
        return;
    }
    if prewarm() && crate::perf_flags::heap_grow_one() && !pressure {
        warm_once();
    }
    let now = crate::host::now_ms();
    let warming = warm_window(&WARM_UNTIL, now, crate::pipeline::startup_active());
    let active = adaptive();
    let (ram, commit) = if warming || active {
        (crate::host::available_physical_ram(), crate::host::available_commit_headroom())
    } else {
        (None, None)
    };
    let safe = !pressure && warm_room(memory, ram, commit, false);
    let warm = safe && warming;
    let large = active && large_retain();
    let can_hold = large && !pressure && upload::can_hold_large(memory, ram, commit);
    let block = if active { heap_size_of(Kind::Upload) } else { 0 };
    let mut retired = Vec::new();
    {
        let mut pools = pools();
        let pool = &mut pools[Kind::Upload as usize];
        let empty = pool.heaps.iter().flatten().filter(|h| h.empty()).count();
        let reserve = if large {
            let count = pool.flow.large_reserve(now, warming, commit, block);
            if can_hold && empty <= UPLOAD_LIMIT { count } else { 0 }
        } else {
            0
        };
        let keep = active && safe && space(pool).usable < pool.flow.target(now, block) + block;
        if (warm || keep) && empty <= UPLOAD_LIMIT {
            return;
        }
        if pressure {
            for slot in &mut pool.heaps {
                if slot.as_ref().is_some_and(Heap::empty) {
                    retired.extend(slot.take());
                }
            }
        } else {
            let count = if reserve > 0 {
                pool.heaps.iter().flatten().filter(|h| h.empty() && h.size > MOST).count()
            } else {
                0
            };
            let cold = pool.heaps.iter().enumerate().filter_map(|(i, slot)| {
                let h = slot.as_ref()?;
                (h.empty() && trim_upload(empty, h.empty_since, now, false)).then_some((i, h.size))
            });
            if let Some(i) = cold_spare(cold, count, reserve) {
                retired.extend(pool.heaps[i].take());
            }
        }
    }
    if !retired.is_empty() {
        retire_uploads(retired);
    }
}

/// Releasing a 128 MiB heap may block in the driver. Keep the sweep off the
/// presentation thread, with a bounded backlog and a synchronous fallback.
fn retire_uploads(heaps: Vec<Heap>) {
    use std::sync::{OnceLock, mpsc};
    static REAPER: OnceLock<Option<mpsc::SyncSender<Vec<Heap>>>> = OnceLock::new();
    let release_all = |batch: Vec<Heap>| {
        for heap in batch {
            release(Kind::Upload, Some(heap));
        }
    };
    let worker = REAPER.get_or_init(|| {
        let (tx, rx) = mpsc::sync_channel(1);
        std::thread::Builder::new().name("larp-upload-release".into())
            .spawn(move || rx.into_iter().for_each(release_all)).ok().map(|_| tx)
    });
    match worker {
        Some(tx) => match tx.try_send(heaps) {
            Ok(()) => {}
            Err(mpsc::TrySendError::Full(batch) | mpsc::TrySendError::Disconnected(batch)) => release_all(batch),
        },
        None => release_all(heaps),
    }
}

/// A piece of `len` bytes of a heap of `kind`: the heap, its number and the
/// offset. Taken from the fullest heap with a free piece that long (module
/// comment, "Heaps go back"), first fit within it; a heap is made when none
/// has room.
///
/// `POOLS` protects the table only: the heap is made outside the pool lock, so
/// that a creation (a driver call of 128 MiB) never holds up the buffers the
/// host gives back ([`put_back`]) or another take that finds room. The made
/// heap is then installed under the lock, in a free number looked for again
/// (one may have been released meanwhile), with its first piece cut from it.
/// A heap is in `POOLS` only once installed, so nothing cuts from it or
/// releases it before. Only misses serialize, and only within the same kind.
#[track_caller]
fn take(device: &ID3D12Device, kind: Kind, len: u64) -> Option<(ID3D12Heap, usize, u64)> {
    let one = crate::perf_flags::heap_grow_one();
    let active = kind == Kind::Upload && adaptive();
    let block = if active { heap_size_of(kind) } else { 0 };
    let mut growth = None;
    loop {
        let mut pools = pools();
        let pool = &mut pools[kind as usize];
        let fullest = pool
            .heaps
            .iter()
            .enumerate()
            .filter_map(|(i, h)| {
                let h = h.as_ref()?;
                let (&at, &n) = h.free.iter().find(|&(_, &n)| n >= len)?;
                Some((h.free_bytes, i, at, n))
            })
            .min_by_key(|&(free, ..)| free);
        if let Some((_, i, at, n)) = fullest
            && let Some(h) = pool.heaps[i].as_mut()
        {
            h.free.remove(&at);
            if n > len {
                h.free.insert(at + len, n - len);
            }
            h.free_bytes -= len;
            h.empty_since = None;
            let result = (h.heap.clone(), i, at);
            let ahead = if active {
                after_take(pool, len, block)
            } else {
                one && kind == Kind::Upload && len >= MOST / 2 && needs_room(pool)
            };
            drop(pools);
            if ahead {
                request_growth(device);
            }
            return Some(result);
        }
        if pool.growth != Growth::Ready && !pool.growth.allowed(crate::host::now_ms()) {
            return None;
        }
        if !one || growth.is_some() {
            break;
        }
        // Recheck after waiting. Another allocator may have installed a
        // heap or the GPU may have finished using a piece in the meantime.
        drop(pools);
        growth = Some(GROWTH[kind as usize].lock().unwrap_or_else(|e| e.into_inner()));
    }
    let made = grow(device, kind, len)?;
    drop(growth);
    let ahead = if active {
        let mut pools = pools();
        let pool = &mut pools[kind as usize];
        pool.flow.missed();
        after_take(pool, len, block)
    } else {
        one && kind == Kind::Upload && len >= MOST / 2 && heap_size_of(kind) - len < 2 * MOST
    };
    if ahead {
        request_growth(device);
    }
    Some(made)
}

// A zero reservation installs a whole spare. Failure to make a speculative
// heap must never blacklist normal allocations.
fn grow(device: &ID3D12Device, kind: Kind, len: u64) -> Option<(ID3D12Heap, usize, u64)> {
    let block = heap_size_of(kind);
    let size = if kind == Kind::Upload && len != 0 && adaptive() {
        let suggested = upload::miss_size(block, crate::host::available_physical_ram(),
            crate::host::available_commit_headroom(), PRESSURE.load(Ordering::Relaxed));
        demand_block(suggested, len, exact_max(), crate::pipeline::startup_active())
    } else {
        block
    };
    grow_sized(device, kind, len, size, Purpose::Normal)
}

fn grow_sized(
    device: &ID3D12Device, kind: Kind, len: u64, size: u64, purpose: Purpose,
) -> Option<(ID3D12Heap, usize, u64)> {
    let desc = D3D12_HEAP_DESC {
        SizeInBytes: size,
        Properties: match kind {
            Kind::Card | Kind::CardTilesFixed => {
                D3D12_HEAP_PROPERTIES { Type: D3D12_HEAP_TYPE_DEFAULT, ..Default::default() }
            }
            Kind::Upload => D3D12_HEAP_PROPERTIES { Type: D3D12_HEAP_TYPE_UPLOAD, ..Default::default() },
            Kind::ReadBack => D3D12_HEAP_PROPERTIES { Type: D3D12_HEAP_TYPE_READBACK, ..Default::default() },
            Kind::Shared => D3D12_HEAP_PROPERTIES {
                Type: D3D12_HEAP_TYPE_CUSTOM,
                CPUPageProperty: D3D12_CPU_PAGE_PROPERTY_WRITE_BACK,
                MemoryPoolPreference: D3D12_MEMORY_POOL_L0,
                ..Default::default()
            },
        },
        Alignment: 0,
        Flags: D3D12_HEAP_FLAG_ALLOW_ONLY_BUFFERS,
    };
    let mut heap: Option<ID3D12Heap> = None;
    // SAFETY: plain creation.
    let made = unsafe { device.CreateHeap(&desc, &mut heap) };
    let error = made.as_ref().err().map(|e| e.code());
    let Some(heap) = made.ok().and(heap) else {
        if len == 0 {
            if purpose == Purpose::Refill {
                pools()[kind as usize].flow.denied(crate::host::now_ms());
            }
            return None;
        }
        let mut pools = pools();
        let pool = &mut pools[kind as usize];
        let previous = pool.growth;
        pool.growth = previous.failed(error, crate::host::now_ms());
        let state = pool.growth;
        drop(pools);
        if previous == Growth::Ready || (previous != state && state == Growth::Unsupported) {
            tracing::warn!(kind = kind as usize, ?error, ?state, "heap growth failed, falling back to committed buffers");
        }
        return None;
    };
    // The driver can take longer than a maintenance tick. This sample
    // already includes the new heap. Never charge for it a second time.
    if purpose != Purpose::Normal && !warm_room(
        crate::host::host().and_then(|h| h.video_memory()),
        crate::host::available_physical_ram(), crate::host::available_commit_headroom(), false,
    ) {
        if purpose == Purpose::Refill {
            pools()[kind as usize].flow.denied(crate::host::now_ms());
        }
        return None;
    }
    crate::made::at("heap of placed buffers", size);
    crate::hostmem::heap_of_pieces(kind.place(), size);
    crate::residency_priority::set_heap(
        device,
        &heap,
        if kind.on_card() {
            crate::residency_priority::Priority::Critical
        } else {
            crate::residency_priority::Priority::Low
        },
    );
    crate::host::name(&heap, || "a heap of placed buffers".into());
    let mut free = BTreeMap::new();
    if size > len {
        free.insert(len, size - len);
    }
    let made = Heap { heap: heap.clone(), size, free, free_bytes: size - len, empty_since: (len == 0).then(crate::host::now_ms) };
    let nominal = if purpose == Purpose::Refill { heap_size_of(Kind::Upload) } else { 0 };
    let mut pools = pools();
    let pool = &mut pools[kind as usize];
    // A concurrent return may have filled the reserve during CreateHeap.
    // Revalidate while the table is locked. No driver queries in this block.
    if purpose != Purpose::Normal {
        let pressure = PRESSURE.load(Ordering::Relaxed);
        let holding = crate::pipeline::startup_active();
        let admit = match purpose {
            Purpose::Warm => {
                let total = pool.heaps.iter().flatten().count();
                let empty = pool.heaps.iter().flatten().filter(|h| h.empty()).count();
                publish_warm(holding, pressure, total, empty)
            }
            // A concurrent return is not a failed allocation. Keep the
            // normal request interval instead of backing off for 500 ms.
            Purpose::Refill => {
                let target = pool.flow.target(crate::host::now_ms(), nominal);
                !pressure && !holding && space(pool).needs(target, nominal)
            }
            Purpose::Normal => unreachable!(),
        };
        if !admit || pool.growth != Growth::Ready {
            drop(pools);
            release(kind, Some(made));
            return None;
        }
        if purpose == Purpose::Warm {
            // Publish the window and the first spare together. Never rearm it.
            let _ = WARM_UNTIL.compare_exchange(0, WARM_PENDING, Ordering::Relaxed, Ordering::Relaxed);
        }
    }
    if len != 0 && matches!(pool.growth, Growth::RetryAfter(_)) {
        pool.growth = Growth::Ready;
    }
    let number = match pool.heaps.iter().position(Option::is_none) {
        Some(i) => {
            pool.heaps[i] = Some(made);
            i
        }
        None => {
            pool.heaps.push(Some(made));
            pool.heaps.len() - 1
        }
    };
    Some((heap, number, 0))
}

/// Gives a placed buffer's piece back ([`put_back`]), counted.
fn give(kind: Kind, heap: usize, at: u64, len: u64) {
    put_back(kind, heap, at, len);
    COUNT[1].fetch_add(1, Ordering::Relaxed);
}

/// A piece free again: joined with the free pieces beside it. A heap it
/// leaves empty is released unless it is its kind's spare (module comment,
/// "Heaps go back").
fn put_back(kind: Kind, heap: usize, mut at: u64, mut len: u64) {
    let retain = kind == Kind::Upload && crate::perf_flags::upload_heap_retain();
    let released = {
        let mut pools = pools();
        let pool = &mut pools[kind as usize];
        let Some(Some(h)) = pool.heaps.get_mut(heap) else { return };
        if kind == Kind::Upload && adaptive() {
            pool.flow.give(crate::host::now_ms(), len);
        }
        h.free_bytes += len;
        if let Some((&before, &n)) = h.free.range(..at).next_back()
            && before + n == at
        {
            h.free.remove(&before);
            at = before;
            len += n;
        }
        if let Some(&n) = h.free.get(&(at + len)) {
            h.free.remove(&(at + len));
            len += n;
        }
        h.free.insert(at, len);
        if !h.empty() {
            return;
        }
        if kind.on_card() || retain {
            h.empty_since = Some(crate::host::now_ms());
        }
        if retain && pool.heaps.iter().flatten().filter(|h| h.empty()).count() <= UPLOAD_LIMIT {
            return;
        }
        if pool.heaps.iter().enumerate().any(|(i, h)| i != heap && h.as_ref().is_some_and(Heap::empty)) {
            pool.heaps[heap].take()
        } else {
            None
        }
    };
    // Dropped outside the lock: the host's release of the heap.
    release(kind, released);
}

fn release(kind: Kind, released: Option<Heap>) {
    if let Some(h) = released {
        crate::hostmem::heap_of_pieces_gone(kind.place(), h.size);
        COUNT[3].fetch_add(1, Ordering::Relaxed);
        drop(h);
    }
}

/// Shorter idle threshold for empty card heaps once VRAM exceeds the OS budget.
const OVER_BUDGET_IDLE_MS: u64 = 1_000;

fn spare_idle_for(empty_since: Option<u64>, now: u64, idle_ms: u64) -> bool {
    empty_since.is_some_and(|since| now.saturating_sub(since) >= idle_ms)
}

#[cfg(test)]
fn spare_idle(empty_since: Option<u64>, now: u64) -> bool {
    spare_idle_for(empty_since, now, SPARE_IDLE_MS)
}

/// Releases cold, fully empty DEFAULT heaps (`Card` and `CardTilesFixed`)
/// under local memory pressure. The pool lock covers the age check and
/// removal, so a racing allocation either gets the heap and clears its age
/// or searches for another one.
pub(crate) fn trim_idle_card_spare() {
    // A texture waited for the driver's paging (`crate::cardmem`
    // `take_urgent_trim`): every empty card heap goes now, not after 1 s.
    // (taken only with figures: without them the request waits for a sweep
    // that has some)
    let Some(f) = crate::cardmem::figures() else { return };
    let urgent = crate::cardmem::take_urgent_trim();
    let over_budget = urgent || f.used > f.budget;
    if !over_budget && (!crate::cardmem::tight_budget() || f.used < f.target()) {
        return;
    }
    let now = crate::host::now_ms();
    let idle_ms = if urgent {
        0
    } else if over_budget {
        OVER_BUDGET_IDLE_MS
    } else {
        SPARE_IDLE_MS
    };
    // Even an urgent trim must leave recently recycled list buffers alone.
    // Drop cold buffers before locking the heaps they may return pieces to.
    if crate::perf_flags::trim_list_buffers() {
        crate::host::trim_idle_list_buffers(now, idle_ms.max(OVER_BUDGET_IDLE_MS));
    }
    let mut released: Vec<(Kind, Heap)> = Vec::new();
    {
        let mut pools = pools();
        for kind in [Kind::Card, Kind::CardTilesFixed] {
            for slot in &mut pools[kind as usize].heaps {
                if slot.as_ref().is_some_and(|h| spare_idle_for(h.empty_since, now, idle_ms))
                    && let Some(h) = slot.take()
                {
                    released.push((kind, h));
                    if !over_budget {
                        break;
                    }
                }
            }
        }
    }
    for (kind, h) in released {
        release(kind, Some(h));
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn transient_memory_pressure_does_not_disable_a_pool_for_the_session() {
        let oom = Some(HRESULT(crate::object::E_OUTOFMEMORY));
        let cooling = Growth::Ready.failed(oom, 100);
        assert!(!cooling.allowed(1099));
        assert!(cooling.allowed(1100));
        let unsupported = cooling.failed(None, 1100);
        assert!(!unsupported.allowed(u64::MAX));
        assert_eq!(unsupported.failed(oom, 1200), Growth::Unsupported);
    }

    #[test]
    fn upload_bursts_hold_spares_only_while_useful() {
        assert!(!trim_upload(3, Some(20), UPLOAD_IDLE_MS + 19, false));
        assert!(trim_upload(3, Some(20), UPLOAD_IDLE_MS + 20, false));
        assert!(!trim_upload(2, Some(20), UPLOAD_IDLE_MS + 20, false));
        assert!(trim_upload(1, Some(20), 20, true));
    }

    #[test]
    fn warm_window_survives_a_slow_start_and_never_rearms() {
        let deadline = AtomicU64::new(0);
        assert!(!warm_window(&deadline, 5, true));
        deadline.store(WARM_PENDING, Ordering::Relaxed);
        assert!(warm_window(&deadline, 200_000, true));
        assert!(warm_window(&deadline, 210_000, false));
        assert_eq!(deadline.load(Ordering::Relaxed), 330_000);
        assert!(warm_window(&deadline, 329_999, true));
        assert!(!warm_window(&deadline, 330_000, false));
        assert!(!warm_window(&deadline, 340_000, true));
    }

    #[test]
    fn twenty_minute_pipeline_hold_keeps_the_full_play_window() {
        let deadline = AtomicU64::new(WARM_PENDING);
        const RELEASE: u64 = 20 * 60 * 1000;
        // A sweep once per second throughout a cold start must not consume
        // the in-game allowance. Budget checks remain independent of time.
        for now in (0..RELEASE).step_by(1000) {
            assert!(warm_window(&deadline, now, true));
            assert_eq!(deadline.load(Ordering::Relaxed), WARM_PENDING);
        }
        assert!(warm_window(&deadline, RELEASE, false));
        assert!(warm_window(&deadline, RELEASE + 119_999, false));
        assert!(!warm_window(&deadline, RELEASE + 120_000, false));
        assert!(!warm_window(&deadline, RELEASE + 120_001, true));
    }

    #[test]
    fn prewarm_includes_live_heaps_and_limits_spares_and_work() {
        assert!(can_warm(9, 7, 6));
        assert!(!can_warm(10, 0, 0));
        assert!(!can_warm(9, 8, 6));
        assert!(!can_warm(9, 7, 7));
    }

    #[test]
    fn prewarm_needs_room_before_driver_call_and_while_holding() {
        let gb = 1u64 << 30;
        let ok = Some([0, 0, 8 * gb, 6 * gb - HEAP]);
        let room = Some(5 * gb);
        assert!(warm_room(ok, room, room, true));
        assert!(!warm_room(ok, room, Some(4 * gb), true));
        assert!(!warm_room(ok, Some(4 * gb), room, true));
        assert!(!warm_room(Some([0, 0, 8 * gb, 6 * gb]), room, room, true));
        assert!(!warm_room(None, room, room, false));
        assert!(!warm_room(ok, room, None, false));
        assert!(!warm_room(ok, None, room, false));
        assert!(warm_room(ok, Some(3 * gb), Some(WARM_COMMIT_FLOOR), false));
        assert!(!warm_room(ok, room, Some(WARM_COMMIT_FLOOR - 1), false));
        assert!(!warm_room(ok, Some(HEADROOM - 1), room, false));
    }

    #[test]
    fn prewarm_rechecks_budget_before_creation_and_capacity_at_publication() {
        let limit = 6 << 30;
        let ram = Some(5 << 30);
        let room = |used| Some([0, 0, 8 << 30, used]);
        assert!(warm_room(room(limit - HEAP), ram, ram, true));
        assert!(!warm_room(room(limit), ram, ram, true));
        assert!(warm_room(room(limit), ram, ram, false));
        assert!(!warm_room(room(limit + 1), ram, ram, false));
        assert!(publish_warm(true, false, 9, 7));
        assert!(!publish_warm(true, false, 9, 8));
        assert!(!publish_warm(true, false, 10, 7));
        assert!(!publish_warm(true, true, 9, 7));
        assert!(!publish_warm(false, false, 9, 7));
    }

    #[test]
    fn chunked_refill_always_fits_the_largest_request() {
        for block in [HEAP, SMALL_CARD_HEAP] {
            assert_eq!(refill_size(block, false), block);
            assert_eq!(refill_size(block, true), MOST);
            assert_eq!(refill_size(block, true) % STEP, 0);
        }
    }

    #[test]
    fn exact_max_limits_only_the_largest_live_upload_miss() {
        for size in [MOST, SMALL_CARD_HEAP, HEAP] {
            for len in (0..=MOST).step_by(STEP as usize) {
                assert_eq!(demand_block(size, len, false, false), size);
                assert_eq!(demand_block(size, len, true, true), size);
                let expected = if len == MOST { MOST } else { size };
                assert_eq!(demand_block(size, len, true, false), expected);
                assert!(expected >= len);
            }
        }
    }

    #[test]
    fn large_spares_only_change_the_choice_when_enabled() {
        let cold = [(7, HEAP), (9, SMALL_CARD_HEAP), (11, MOST)];
        assert_eq!(cold_spare(cold.into_iter(), 2, 0), Some(7));
        assert_eq!(cold_spare(cold.into_iter(), 2, 2), Some(11));
        assert_eq!(cold_spare(cold[..2].iter().copied(), 2, 2), None);
        assert_eq!(cold_spare(cold[..2].iter().copied(), 3, 2), Some(9));
        assert_eq!(cold_spare(cold[..2].iter().copied(), 3, 3), None);
    }

    #[test]
    fn trim_requires_a_continuously_empty_spare() {
        assert!(!spare_idle(None, 20_000));
        assert!(!spare_idle(Some(1_000), 999));
        assert!(!spare_idle(Some(1_000), 1_000 + SPARE_IDLE_MS - 1));
        assert!(spare_idle(Some(1_000), 1_000 + SPARE_IDLE_MS));
        assert!(!spare_idle(Some(6_001), 6_001));
        assert!(!spare_idle_for(Some(1_000), 1_000 + OVER_BUDGET_IDLE_MS - 1, OVER_BUDGET_IDLE_MS));
        assert!(spare_idle_for(Some(1_000), 1_000 + OVER_BUDGET_IDLE_MS, OVER_BUDGET_IDLE_MS));
    }

    #[test]
    fn fixed_chunks_have_small_card_heaps_of_their_own() {
        assert!(Kind::CardTilesFixed.on_card() && Kind::Card.on_card());
        assert!(!Kind::Upload.on_card() && !Kind::ReadBack.on_card() && !Kind::Shared.on_card());
        assert!(matches!(Kind::CardTilesFixed.place(), crate::hostmem::Place::Card));
        assert_eq!(Kind::CardTilesFixed as usize, KINDS - 1);
        assert_eq!(heap_size_of(Kind::CardTilesFixed), FIXED_TILE_HEAP);
        assert_eq!(heap_size_of(Kind::Card), heap_size());
        // (LarpCity PR #5691: HEAP on a large card, SMALL_CARD_HEAP under 10 GiB.)
        assert!(heap_size() == HEAP || heap_size() == SMALL_CARD_HEAP);
        // The fixed chunks (a structure's 64 KiB tile, the positions' pool's 1 MiB) fit,
        // several of the largest to a heap.
        assert!(FIXED_TILE_HEAP < HEAP && FIXED_TILE_HEAP.is_multiple_of(STEP));
        assert!(FIXED_TILE_HEAP >= 4 * (1 << 20));
        assert_eq!(fixed_kind(Kind::Card, crate::hostmem::Pool::RayTracing, 1 << 20), Kind::CardTilesFixed);
        assert_eq!(fixed_kind(Kind::Card, crate::hostmem::Pool::RayTracing, 64 << 10), Kind::CardTilesFixed);
        // Geometry's chunks keep the card's buffer heaps (they are not fixed upstream either),
        // and so does anything larger than a fixed heap.
        assert_eq!(fixed_kind(Kind::Card, crate::hostmem::Pool::Geometry, 4 << 20), Kind::Card);
        assert_eq!(fixed_kind(Kind::Card, crate::hostmem::Pool::RayTracing, 8 << 20), Kind::Card);
        assert_eq!(fixed_kind(Kind::Upload, crate::hostmem::Pool::RayTracing, 1 << 20), Kind::Upload);
    }

    #[test]
    fn small_cards_get_smaller_buffer_heaps_that_still_hold_the_largest_buffer() {
        // (LarpCity PR #5691.)
        assert_eq!(heap_size_for(6 << 30), SMALL_CARD_HEAP);
        assert_eq!(heap_size_for(12 << 30), HEAP);
        assert_eq!(heap_size_for(0), HEAP);
        assert!(SMALL_CARD_HEAP >= 2 * MOST);
        assert_eq!(SMALL_CARD_HEAP % STEP, 0);
    }
}

/// The piece a placed buffer lies in, given back when the host destroys the
/// buffer: private data of the buffer, a minimal COM object (its first
/// field the table of `IUnknown`'s three methods). Its bytes are counted in
/// `pool` (`crate::hostmem`) while it is taken.
#[repr(C)]
struct Piece {
    methods: &'static Methods,
    refs: AtomicU32,
    pool: crate::hostmem::Pool,
    kind: Kind,
    heap: usize,
    at: u64,
    len: u64,
}

#[repr(C)]
struct Methods {
    query: unsafe extern "system" fn(*mut c_void, *const GUID, *mut *mut c_void) -> HRESULT,
    add_ref: unsafe extern "system" fn(*mut c_void) -> u32,
    release: unsafe extern "system" fn(*mut c_void) -> u32,
}

static METHODS: Methods = Methods { query: Piece::query, add_ref: Piece::add_ref, release: Piece::release };

/// The key of a [`Piece`] in a buffer's private data.
const KEY: GUID = GUID::from_u128(0x8f3a_2c51_6d0b_4e7a_9c14_5b2e_71d8_a6f3);

impl Piece {
    unsafe extern "system" fn query(this: *mut c_void, iid: *const GUID, out: *mut *mut c_void) -> HRESULT {
        if out.is_null() {
            return windows::Win32::Foundation::E_POINTER;
        }
        // SAFETY: the caller's pointers; `this` is a live `Piece`.
        unsafe {
            if !iid.is_null() && *iid == IUnknown::IID {
                Piece::add_ref(this);
                *out = this;
                return windows::Win32::Foundation::S_OK;
            }
            *out = std::ptr::null_mut();
        }
        windows::Win32::Foundation::E_NOINTERFACE
    }

    unsafe extern "system" fn add_ref(this: *mut c_void) -> u32 {
        // SAFETY: a live `Piece`.
        unsafe { &*this.cast::<Piece>() }.refs.fetch_add(1, Ordering::Relaxed) + 1
    }

    unsafe extern "system" fn release(this: *mut c_void) -> u32 {
        // SAFETY: a live `Piece`.
        let left = unsafe { &*this.cast::<Piece>() }.refs.fetch_sub(1, Ordering::AcqRel) - 1;
        if left == 0 {
            // SAFETY: the last reference: made by `Box::into_raw` in `buffer`.
            let piece = unsafe { Box::from_raw(this.cast::<Piece>()) };
            crate::hostmem::piece_back(piece.pool, piece.kind.place(), piece.len);
            give(piece.kind, piece.heap, piece.at, piece.len);
        }
        left
    }
}

/// A buffer of `size` bytes of `kind` for `pool`, placed in a heap of ours,
/// starting in `state` with `flags`; `None` where it is too large for one
/// or no heap can be made (the caller makes a committed one, as before).
/// Its bytes are not zeroed.
#[track_caller]
pub(crate) fn buffer(
    device: &ID3D12Device,
    kind: Kind,
    pool: crate::hostmem::Pool,
    size: u64,
    state: D3D12_RESOURCE_STATES,
    flags: D3D12_RESOURCE_FLAGS,
) -> Option<ID3D12Resource> {
    let len = size.max(1).next_multiple_of(STEP);
    if len > MOST {
        return None;
    }
    let (heap, number, at) = take(device, kind, len)?;
    let desc = D3D12_RESOURCE_DESC {
        Dimension: D3D12_RESOURCE_DIMENSION_BUFFER,
        Width: size.max(1),
        Height: 1,
        DepthOrArraySize: 1,
        MipLevels: 1,
        SampleDesc: DXGI_SAMPLE_DESC { Count: 1, Quality: 0 },
        Layout: D3D12_TEXTURE_LAYOUT_ROW_MAJOR,
        Flags: flags,
        ..Default::default()
    };
    let mut made: Option<ID3D12Resource> = None;
    // SAFETY: a heap of ours and a piece of it nothing else lies in.
    let placed = unsafe { device.CreatePlacedResource(&heap, at, &desc, state, None, &mut made) };
    let Some(buffer) = placed.as_ref().ok().and(made) else {
        give(kind, number, at, len);
        static SAID: std::sync::Once = std::sync::Once::new();
        SAID.call_once(|| {
            tracing::warn!(
                error = ?placed.err(),
                size,
                kind = kind as usize,
                "a buffer could not be placed in a heap of ours: committed instead (said once)"
            );
        });
        return None;
    };
    let piece = Box::into_raw(Box::new(Piece {
        methods: &METHODS,
        refs: AtomicU32::new(1),
        pool,
        kind,
        heap: number,
        at,
        len,
    }));
    // SAFETY: a COM object of ours, its first field its method table; the
    // `IUnknown` made here owns the reference it was made with.
    let unknown = unsafe { IUnknown::from_raw(piece.cast()) };
    // SAFETY: a plain call on a live buffer; the host takes a reference of
    // its own, and releases it when it destroys the buffer.
    if unsafe { buffer.SetPrivateDataInterface(&KEY, &unknown) }.is_err() {
        // The piece is given back when `unknown` goes, right here: keep it
        // out of the heap instead, so that nothing else is placed in it
        // while this buffer lives.
        std::mem::forget(unknown);
        COUNT[2].fetch_add(1, Ordering::Relaxed);
    }
    // Counted while taken; a lost piece stays counted, as it stays taken.
    crate::hostmem::piece(pool, kind.place(), len);
    COUNT[0].fetch_add(1, Ordering::Relaxed);
    Some(buffer)
}

/// A piece of a heap of ours with no buffer placed in it: memory that tiles of a reserved
/// resource are mapped to (`crate::sparse`). Counted in its pool (`crate::hostmem`) while it is
/// held, and given back when it is dropped: its holder drops it only once no tile is mapped to
/// it and no submission that may use it is running, so a piece is never another buffer's while
/// the card may reach it through a mapping.
/// A piece that was one buffer's is another's only in a later submission: D3D12 needs no
/// aliasing barrier there ("the synchronization definition of ExecuteCommandLists is equivalent
/// to an aliasing barrier", `CreatePlacedResource`), and a buffer needs no initialization.
pub(crate) struct Tiles {
    heap: ID3D12Heap,
    number: usize,
    at: u64,
    len: u64,
    kind: Kind,
    pool: crate::hostmem::Pool,
}

// SAFETY: D3D12 heaps are free-threaded.
unsafe impl Send for Tiles {}
// SAFETY: as above.
unsafe impl Sync for Tiles {}

impl Tiles {
    /// The heap it lies in.
    pub(crate) fn heap(&self) -> &ID3D12Heap {
        &self.heap
    }

    /// Its offset in the heap, in bytes (on 64 KiB, a tile's size).
    pub(crate) fn at(&self) -> u64 {
        self.at
    }
}

impl Drop for Tiles {
    fn drop(&mut self) {
        crate::hostmem::piece_back(self.pool, self.kind.place(), self.len);
        put_back(self.kind, self.number, self.at, self.len);
    }
}

/// A piece of `len` bytes (whole 64 KiB tiles, at most the largest piece a buffer is cut from)
/// of a heap of `kind` for `pool`, with no buffer in it; `None` where it is larger or no heap
/// has room and none can be made.
pub(crate) fn tiles(device: &ID3D12Device, kind: Kind, pool: crate::hostmem::Pool, len: u64) -> Option<Tiles> {
    if len == 0 || !len.is_multiple_of(STEP) || len > MOST {
        return None;
    }
    let kind = fixed_kind(kind, pool, len);
    let (heap, number, at) = take(device, kind, len)?;
    crate::hostmem::piece(pool, kind.place(), len);
    Some(Tiles { heap, number, at, len, kind, pool })
}

/// The kind a chunk of `len` bytes for `pool` asked of `kind` is taken from: the card's
/// chunks of ray tracing (the structures' and positions' pool's, `crate::sparse`, which never
/// move) go to heaps of their own of [`FIXED_TILE_HEAP`] (LarpCity #5692, `15e0c686`); the
/// rest as asked.
fn fixed_kind(kind: Kind, pool: crate::hostmem::Pool, len: u64) -> Kind {
    match kind {
        Kind::Card if matches!(pool, crate::hostmem::Pool::RayTracing) && len <= FIXED_TILE_HEAP => {
            Kind::CardTilesFixed
        }
        kind => kind,
    }
}

/// For the line of `crate::made`: buffers placed and given back since the
/// start, pieces lost, heaps held, heaps released since the start.
pub(crate) fn counts() -> [u64; 5] {
    let heaps = pools().iter().map(|p| p.heaps.iter().flatten().count() as u64).sum();
    [
        COUNT[0].load(Ordering::Relaxed),
        COUNT[1].load(Ordering::Relaxed),
        COUNT[2].load(Ordering::Relaxed),
        heaps,
        COUNT[3].load(Ordering::Relaxed),
    ]
}
