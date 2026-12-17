//! Asynchronous paging for committed, read-only textures.
//! Adapted from iPixzl/larp, a0267cf.

use std::sync::atomic::{AtomicBool, AtomicU64, Ordering};
use std::sync::{Mutex, OnceLock};
use std::time::{Duration, Instant};

use windows::Win32::Foundation::HANDLE;
use windows::Win32::Graphics::Direct3D12::*;
use windows::Win32::System::Threading::{CreateEventW, WaitForSingleObject};
use windows::core::Interface;

// Committed read-only textures can be created before paging completes.
// Submitted lists wait on the GPU. A descriptor rewritten in place may
// already be visible to an earlier list, so its writer waits on the CPU.
// Placed resources stay under their heap's existing residency policy.

struct PagingFence {
    fence: ID3D12Fence,
    value: u64,
}

/// Keep the resource alive until its fence signals. Record a wait only
/// once per queue, even across concurrent command list submissions.
struct Pending {
    resource: ID3D12Resource,
    fence: ID3D12Fence,
    value: u64,
    waited: Vec<usize>,
}

struct Paging {
    /// Fences whose last signal came, for the next enqueue (one fence per
    /// enqueue in flight: the paging queue need not signal them in order).
    free: Vec<PagingFence>,
    pending: Vec<Pending>,
}

// VODKA owns one device for the lifetime of the process.
static DEVICE: OnceLock<Option<ID3D12Device3>> = OnceLock::new();
static PAGING: Mutex<Paging> = Mutex::new(Paging {
    free: Vec::new(),
    pending: Vec::new(),
});

/// Entries in [`Paging::pending`]: 0 lets [`gate`] and [`settle`] go by
/// without the lock.
static PENDING: AtomicU64 = AtomicU64::new(0);

/// Textures made resident asynchronously, enqueues refused, CPU waits in
/// [`settle`], queue waits put by [`gate`].
static ASYNC_COUNTS: [AtomicU64; 4] = [const { AtomicU64::new(0) }; 4];

fn paging() -> std::sync::MutexGuard<'static, Paging> {
    PAGING.lock().unwrap_or_else(|e| e.into_inner())
}

/// A resource created with CREATE_NOT_RESIDENT must be enqueued before
/// publication. Older drivers keep the resident creation path.
pub(crate) fn texture_heap_flag(device: &ID3D12Device) -> D3D12_HEAP_FLAGS {
    let paging = DEVICE.get_or_init(|| {
        if !crate::perf_flags::async_resident() {
            return None;
        }
        device
            .cast::<ID3D12Device3>()
            .map_err(|err| {
                tracing::info!(%err, "ID3D12Device3 unavailable, using synchronous texture residency");
            })
            .ok()
    });
    if paging.is_some() {
        D3D12_HEAP_FLAG_CREATE_NOT_RESIDENT
    } else {
        D3D12_HEAP_FLAG_NONE
    }
}

/// Hands `resource`, created not resident ([`texture_heap_flag`]), to the
/// paging queue. `false` where that was refused: the caller lets it go and
/// creates it resident, as before.
pub(crate) fn enqueue(device: &ID3D12Device, resource: &ID3D12Resource) -> bool {
    let Ok(pageable) = resource.cast::<ID3D12Pageable>() else {
        return false;
    };
    let Some(Some(paging_device)) = DEVICE.get() else {
        return false;
    };
    // Creation and enqueue can enter the driver. Keep them out of the lock
    // used by queue submission. The caller has yet to publish the texture.
    let free = paging().free.pop();
    let mut f = match free {
        Some(f) => f,
        // SAFETY: a plain creation.
        None => match unsafe { device.CreateFence::<ID3D12Fence>(0, D3D12_FENCE_FLAG_NONE) } {
            Ok(fence) => PagingFence { fence, value: 0 },
            Err(_) => {
                ASYNC_COUNTS[1].fetch_add(1, Ordering::Relaxed);
                return false;
            }
        },
    };
    let value = f.value + 1;
    // SAFETY: a live pageable of the device and a fence of ours, used by
    // this enqueue alone; the paging queue signals `value` once it is resident.
    let asked = unsafe { paging_device.EnqueueMakeResident(D3D12_RESIDENCY_FLAG_NONE, &[Some(pageable)], &f.fence, value) };
    let mut p = paging();
    if let Err(e) = asked {
        p.free.push(f);
        ASYNC_COUNTS[1].fetch_add(1, Ordering::Relaxed);
        static SAID: AtomicBool = AtomicBool::new(false);
        if !SAID.swap(true, Ordering::Relaxed) {
            tracing::info!(error = %e, "residency: EnqueueMakeResident refused; that texture made resident at its creation (said once)");
        }
        return false;
    }
    f.value = value;
    p.pending.push(Pending {
        resource: resource.clone(),
        fence: f.fence,
        value,
        waited: Vec::new(),
    });
    PENDING.store(p.pending.len() as u64, Ordering::Release);
    ASYNC_COUNTS[0].fetch_add(1, Ordering::Relaxed);
    true
}

/// Takes the entries whose fence came out of the table, their fences back
/// for the next enqueues.
fn prune(p: &mut Paging, retired: &mut Vec<ID3D12Resource>) {
    let mut i = 0;
    while i < p.pending.len() {
        // SAFETY: a plain query (`u64::MAX` once the device is removed).
        if unsafe { p.pending[i].fence.GetCompletedValue() } >= p.pending[i].value {
            let done = p.pending.swap_remove(i);
            retired.push(done.resource);
            p.free.push(PagingFence {
                fence: done.fence,
                value: done.value,
            });
        } else {
            i += 1;
        }
    }
    PENDING.store(p.pending.len() as u64, Ordering::Release);
}

/// Submit a host command list batch behind pending texture paging work.
///
/// # Safety
/// The lists must be closed, valid for this queue, and their resources
/// kept alive until the GPU completes the batch.
pub(crate) unsafe fn execute(queue: &ID3D12CommandQueue, lists: &[Option<ID3D12CommandList>]) {
    gate(queue);
    // SAFETY: the caller meets ExecuteCommandLists' requirements.
    unsafe { queue.ExecuteCommandLists(lists) };
}

fn gate(queue: &ID3D12CommandQueue) {
    if PENDING.load(Ordering::Acquire) == 0 {
        return;
    }
    let mut retired = Vec::new(); // Release COM references outside the paging lock.
    let key = queue.as_raw() as usize;
    let mut p = paging();
    prune(&mut p, &mut retired);
    let mut fallback = Vec::new();
    for e in &mut p.pending {
        if e.waited.contains(&key) {
            continue;
        }
        // SAFETY: our queue and a fence of ours.
        match unsafe { queue.Wait(&e.fence, e.value) } {
            Ok(()) => {
                e.waited.push(key);
                ASYNC_COUNTS[3].fetch_add(1, Ordering::Relaxed);
            }
            Err(err) => {
                // Never submit a reference to memory that is still being paged in.
                fallback.push((e.fence.clone(), e.value));
                static SAID: AtomicBool = AtomicBool::new(false);
                if !SAID.swap(true, Ordering::Relaxed) {
                    tracing::warn!(error = %err, "residency: a queue could not be told to wait for a texture's residency (said once)");
                }
            }
        }
    }
    drop(p);
    for (fence, value) in fallback {
        wait_for(&fence, value);
    }
}

/// Before a view of `resource` is written where a list already sent may
/// read it: waits (on this thread) until the resource is resident, if its
/// residency is still pending.
pub(crate) fn settle(resource: &ID3D12Resource) {
    if PENDING.load(Ordering::Acquire) == 0 {
        return;
    }
    let mut retired = Vec::new();
    let key = resource.as_raw() as usize;
    let wait = {
        let mut p = paging();
        prune(&mut p, &mut retired);
        p.pending
            .iter()
            .find(|e| e.resource.as_raw() as usize == key)
            .map(|e| (e.fence.clone(), e.value))
    };
    if let Some((fence, value)) = wait {
        ASYNC_COUNTS[2].fetch_add(1, Ordering::Relaxed);
        let _zone = larp_tracy::zone!("residency: a view waits for its texture");
        wait_for(&fence, value);
    }
}

/// How long a paging wait sleeps before it looks again: its heartbeat.
const BEAT: Duration = Duration::from_millis(50);
/// A paging wait this long is said in the log (at most every [`SAY_EVERY`]).
const SLOW: Duration = Duration::from_secs(1);
const SAY_EVERY: Duration = Duration::from_secs(10);

/// Paging waits that outlived one [`BEAT`]: the driver paging textures
/// under VRAM pressure (WDDM). `crate::cardmem`'s pressure reads it as each
/// frame begins and sheds VRAM at once, there and not here: a waiter holds
/// the descriptor heap's lock, and sometimes the submissions', and a trim
/// taken under them is how a paging wait turns into a deadlock.
static STALLS: AtomicU64 = AtomicU64::new(0);

/// [`STALLS`] so far.
pub(crate) fn paging_stalls() -> u64 {
    STALLS.load(Ordering::Relaxed)
}

/// Waits until the paging queue signals `value` on `fence`, in [`BEAT`]
/// slices rather than one wait with no end: each beat looks at the fence
/// again (`u64::MAX` once the device is removed, which ends the wait), the
/// stall watcher sees what this thread waits for (`crate::stall`), and a
/// wait past one beat is counted for the pressure ([`STALLS`]). The view
/// still waits until the texture is resident: reading it before is a page
/// fault, worse than the wait.
fn wait_for(fence: &ID3D12Fence, value: u64) {
    // SAFETY: a plain query.
    let done = || unsafe { fence.GetCompletedValue() } >= value;
    if done() {
        return;
    }
    let _noted = crate::stall::doing(crate::stall::Doing::PagingWait, value);
    let began = Instant::now();
    let event = beat_event();
    // SAFETY: our fence and an event of this thread's, never closed (a late
    // signal only wakes a later wait early; every wait looks at the fence).
    let armed = event.is_some_and(|e| unsafe { fence.SetEventOnCompletion(value, e) }.is_ok());
    beat_wait(
        done,
        || match event.filter(|_| armed) {
            // SAFETY: a live event; a timeout is a beat.
            Some(e) => unsafe {
                WaitForSingleObject(e, BEAT.as_millis() as u32);
            },
            None => std::thread::sleep(Duration::from_millis(1)),
        },
        || began.elapsed(),
        || {
            STALLS.fetch_add(1, Ordering::Relaxed);
        },
    );
    let took = began.elapsed();
    if took >= SLOW {
        static SAID: Mutex<Option<Instant>> = Mutex::new(None);
        let mut said = SAID.lock().unwrap_or_else(|e| e.into_inner());
        if said.is_none_or(|at| at.elapsed() >= SAY_EVERY) {
            *said = Some(Instant::now());
            tracing::warn!(
                ms = took.as_millis() as u64,
                stalls = paging_stalls(),
                "residency: a texture waited for the driver to page it into VRAM (the card is likely over its budget); \
                 far streamed textures are thinned and empty card heaps let go"
            );
        }
    }
}

/// Sleeps (`sleep`, which may wake early) until `done`; calls `stalled`
/// once, the first time `elapsed` reaches a [`BEAT`] with the wait not done.
fn beat_wait(done: impl Fn() -> bool, mut sleep: impl FnMut(), elapsed: impl Fn() -> Duration, mut stalled: impl FnMut()) {
    let mut said = false;
    while !done() {
        sleep();
        if !said && elapsed() >= BEAT {
            said = true;
            stalled();
        }
    }
}

/// This thread's auto-reset event for paging waits, made once and kept:
/// closing one with a signal still due could signal a handle reused for
/// something else. One handle per thread that ever waits here, left open:
/// those are the long-lived submit, recording and texture threads.
fn beat_event() -> Option<HANDLE> {
    thread_local! {
        static EVENT: Option<HANDLE> =
            // SAFETY: a plain unnamed auto-reset event.
            unsafe { CreateEventW(None, false, false, None) }.ok();
    }
    EVENT.with(|e| *e)
}

/// For the line of `crate::made`: textures made resident asynchronously,
/// enqueues refused, views that waited, queue waits.
pub(crate) fn async_counts() -> [u64; 4] {
    ASYNC_COUNTS.each_ref().map(|c| c.load(Ordering::Relaxed))
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::cell::Cell;

    #[test]
    fn a_wait_past_one_beat_is_counted_once_and_still_waits_to_the_end() {
        // Done at the 5th look; each sleep is 30 ms of a fake clock.
        let looks = Cell::new(0);
        let clock = Cell::new(Duration::ZERO);
        let stalled = Cell::new(0);
        beat_wait(
            || {
                looks.set(looks.get() + 1);
                looks.get() >= 5
            },
            || clock.set(clock.get() + Duration::from_millis(30)),
            || clock.get(),
            || stalled.set(stalled.get() + 1),
        );
        assert_eq!(looks.get(), 5, "it waits until done, however long");
        assert_eq!(stalled.get(), 1, "counted once, at the first beat");
    }

    #[test]
    fn a_wait_within_a_beat_is_not_a_stall() {
        let looks = Cell::new(0);
        let stalled = Cell::new(false);
        beat_wait(
            || {
                looks.set(looks.get() + 1);
                looks.get() >= 2
            },
            || {},
            || Duration::from_millis(10),
            || stalled.set(true),
        );
        assert!(!stalled.get());
    }
}
