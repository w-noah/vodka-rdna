//! Opt-in early recording for CPU texture uploads. The original queue stays authoritative.
//! One bounded offer per drain. Only the submitting thread executes command lists.
use super::{FastMap, HOST, Small};
use crate::mips::Op;
use crate::texevents::Hosted;
use std::sync::atomic::{AtomicU64, Ordering::Relaxed};
use std::sync::{Arc, OnceLock, mpsc};
use windows::Win32::Graphics::Direct3D12::*;

const MIN_OPS: usize = 256;
const MIN_UPLOADS: usize = 32;
const MAX_UPLOADS: usize = 256;
const MAX_REGIONS: usize = 4096;

static CHECKED: AtomicU64 = AtomicU64::new(0);
static OFFERED: AtomicU64 = AtomicU64::new(0);
static BUSY: AtomicU64 = AtomicU64::new(0);
static LATE: AtomicU64 = AtomicU64::new(0);
static FAILED: AtomicU64 = AtomicU64::new(0);
static CONFLICT: AtomicU64 = AtomicU64::new(0);
static USED: AtomicU64 = AtomicU64::new(0);
static REGIONS: AtomicU64 = AtomicU64::new(0);

pub(super) fn line() {
    if !enabled() {
        return;
    }
    tracing::info!(
        "mip early cumulative: checked={} offered={} busy={} late={} failed={} conflict={} used={} regions={}",
        CHECKED.load(Relaxed),
        OFFERED.load(Relaxed),
        BUSY.load(Relaxed),
        LATE.load(Relaxed),
        FAILED.load(Relaxed),
        CONFLICT.load(Relaxed),
        USED.load(Relaxed),
        REGIONS.load(Relaxed)
    );
}

fn enabled() -> bool {
    static ENABLE: OnceLock<bool> = OnceLock::new();
    *ENABLE.get_or_init(|| std::env::var("LARP_MIP_EARLY").as_deref() == Ok("1"))
}

pub(super) enum ResolvedOp {
    Upload {
        op_idx: usize,
        into: usize,
    },
    GpuUpload {
        op_idx: usize,
        into: usize,
    },
    Copy {
        op_idx: usize,
        from: usize,
        into: usize,
    },
}

// A candidate must be a fresh COPY_DEST used exactly once, by a CPU
// upload. No source of a copy, shared target, GPU detile, or previously
// readable texture can move ahead of its original position.
fn candidates(ops: &[ResolvedOp], n: usize, fresh: impl Fn(usize) -> bool) -> Vec<(usize, usize)> {
    let mut uses = vec![0u8; n];
    for op in ops {
        match *op {
            ResolvedOp::Upload { into, .. } => uses[into] = uses[into].saturating_add(1),
            ResolvedOp::GpuUpload { into, .. } => uses[into] = 2,
            ResolvedOp::Copy { from, into, .. } => {
                uses[from] = 2;
                uses[into] = 2;
            }
        }
    }
    ops.iter()
        .filter_map(|op| match *op {
            ResolvedOp::Upload { op_idx, into } if uses[into] == 1 && fresh(into) => {
                Some((op_idx, into))
            }
            _ => None,
        })
        .collect()
}

// SAFETY: the caller holds both resources through completion of this
// submission, and is the sole recorder on this open list.
pub(super) unsafe fn record(
    list: &ID3D12GraphicsCommandList,
    texture: &ID3D12Resource,
    buffer: &ID3D12Resource,
    copies: &[(u32, D3D12_PLACED_SUBRESOURCE_FOOTPRINT)],
) {
    for &(subresource, footprint) in copies {
        unsafe {
            let to = D3D12_TEXTURE_COPY_LOCATION {
                pResource: std::mem::transmute_copy(texture),
                Type: D3D12_TEXTURE_COPY_TYPE_SUBRESOURCE_INDEX,
                Anonymous: D3D12_TEXTURE_COPY_LOCATION_0 {
                    SubresourceIndex: subresource,
                },
            };
            let from = D3D12_TEXTURE_COPY_LOCATION {
                pResource: std::mem::transmute_copy(buffer),
                Type: D3D12_TEXTURE_COPY_TYPE_PLACED_FOOTPRINT,
                Anonymous: D3D12_TEXTURE_COPY_LOCATION_0 {
                    PlacedFootprint: footprint,
                },
            };
            list.CopyTextureRegion(&to, 0, 0, 0, &from, None);
        }
    }
}

struct Item {
    index: usize,
    target: Arc<Hosted>,
    texture: ID3D12Resource,
    buffer: ID3D12Resource,
    copies: Vec<(u32, D3D12_PLACED_SUBRESOURCE_FOOTPRINT)>,
}

// Drop a discarded closed list before its allocator and resource references.
struct Ready {
    list: ID3D12GraphicsCommandList,
    lease: crate::allocators::Lease,
    items: Vec<Item>,
}

struct Job {
    items: Vec<Item>,
    done: mpsc::SyncSender<Ready>,
}

fn record_batch(items: Vec<Item>) -> Option<Ready> {
    // Never initiate device creation from the helper.
    let host = HOST.get()?.as_ref()?;
    let (lease, list) = host.small_list()?;
    for item in &items {
        // SAFETY: this worker alone records the dedicated list. Each item pins
        // both resources and owns the exact footprints from the queued op.
        // On adoption the ordinary drain holds them to the submission fence.
        unsafe { record(&list, &item.texture, &item.buffer, &item.copies) };
    }
    // SAFETY: no concurrent user of this open list. Only publish after Close.
    if unsafe { list.Close() }.is_err() {
        drop(list);
        return None;
    }
    Some(Ready { list, lease, items })
}

static WORKER: OnceLock<Option<mpsc::SyncSender<Job>>> = OnceLock::new();

// Called outside OPS, including on an empty drain. Producers never create
// a thread under the queue lock or wait for its initialization.
pub(crate) fn prepare() {
    if !enabled() {
        return;
    }
    WORKER.get_or_init(|| {
        let (tx, rx) = mpsc::sync_channel::<Job>(1);
        std::thread::Builder::new()
            .name("larp-mip-early".into())
            .spawn(move || {
                larp_tracy::thread_name("larp-mip-early");
                for job in rx {
                    if let Some(ready) = record_batch(job.items) {
                        // A late list is simply destroyed, never submitted.
                        let _ = job.done.try_send(ready);
                    }
                }
            })
            .ok()?;
        Some(tx)
    });
}

// A queue and its one-shot completion travel together through take(). No
// global ready slot or recycled generation can leak a result into a later drain.
pub(crate) struct Batch {
    ops: Vec<Op>,
    ticket: Ticket,
}

pub(crate) struct Ticket(Option<mpsc::Receiver<Ready>>);

impl Default for Batch {
    fn default() -> Self {
        Self::new()
    }
}

impl Batch {
    pub(crate) const fn new() -> Self {
        Self {
            ops: Vec::new(),
            ticket: Ticket(None),
        }
    }

    pub(crate) fn extend(&mut self, ops: impl IntoIterator<Item = Op>) {
        let before = self.ops.len();
        self.ops.extend(ops);
        if before < MIN_OPS && self.ops.len() >= MIN_OPS && enabled() {
            CHECKED.fetch_add(1, Relaxed);
            self.ticket.0 = offer(&self.ops[..MIN_OPS]);
        }
    }

    pub(crate) fn take(&mut self) -> (Vec<Op>, Ticket) {
        (std::mem::take(&mut self.ops), Ticket(self.ticket.0.take()))
    }
}

// Mark every occurrence, even a Copy which fails to resolve in the drain.
// Shows is a publication after the copy phase, not another GPU access.
fn uses(ops: &[Op]) -> FastMap<usize, u8> {
    let mut uses = FastMap::default();
    let mut mark = |t: &Arc<Hosted>, count: u8| {
        let entry = uses.entry(Arc::as_ptr(t) as usize).or_insert(0u8);
        *entry = entry.saturating_add(count);
    };
    for op in ops {
        match op {
            Op::Upload { into, .. } => mark(into, 1),
            Op::GpuUpload { into, .. } => mark(into, 2),
            Op::Copy { from, into, .. } => {
                mark(from, 2);
                mark(into, 2);
            }
            Op::Shows { .. } => {}
        }
    }
    uses
}

fn unique(counts: &FastMap<usize, u8>, target: &Arc<Hosted>) -> bool {
    counts.get(&(Arc::as_ptr(target) as usize)) == Some(&1)
}

fn offer(ops: &[Op]) -> Option<mpsc::Receiver<Ready>> {
    let tx = WORKER.get()?.as_ref()?;
    let counts = uses(ops);
    let mut items = Vec::new();
    let mut regions = 0;
    for (index, op) in ops.iter().enumerate() {
        let Op::Upload {
            into,
            buffer,
            copies,
            ..
        } = op
        else {
            continue;
        };
        if !unique(&counts, into) || into.ready() || copies.is_empty() {
            continue;
        }
        let Some(texture) = into.made() else { continue };
        if copies.len() > MAX_REGIONS - regions {
            break;
        }
        regions += copies.len();
        items.push(Item {
            index,
            target: into.clone(),
            texture: texture.clone(),
            buffer: buffer.clone(),
            copies: copies.clone(),
        });
        if items.len() == MAX_UPLOADS {
            break;
        }
    }
    if items.len() < MIN_UPLOADS {
        return None;
    }
    let (done, rx) = mpsc::sync_channel(1);
    OFFERED.fetch_add(1, Relaxed);
    if tx.try_send(Job { items, done }).is_err() {
        BUSY.fetch_add(1, Relaxed);
        return None;
    }
    Some(rx)
}

// Both sets are in original op order. Reject the entire list before mutating
// the fallback path if even one item became dependent, stale or unresolved.
fn all_match(
    indices: impl IntoIterator<Item = usize>,
    allowed: &[(usize, usize)],
    mut same: impl FnMut(usize, usize) -> bool,
) -> bool {
    let mut left = allowed.iter().copied().peekable();
    for index in indices {
        while left.peek().is_some_and(|&(op, _)| op < index) {
            left.next();
        }
        let Some((op, into)) = left.next() else {
            return false;
        };
        if op != index || !same(op, into) {
            return false;
        }
    }
    true
}

impl Ticket {
    pub(super) fn adopt(
        self,
        ops: &mut [Op],
        resolved: &[ResolvedOp],
        n: usize,
        fresh: impl Fn(usize) -> bool,
        texture_matches: impl Fn(usize, &ID3D12Resource) -> bool,
    ) -> Option<Small> {
        let ready = match self.0?.try_recv() {
            Ok(ready) => ready,
            Err(mpsc::TryRecvError::Empty) => {
                LATE.fetch_add(1, Relaxed);
                return None;
            }
            Err(mpsc::TryRecvError::Disconnected) => {
                FAILED.fetch_add(1, Relaxed);
                return None;
            }
        };
        let allowed = candidates(resolved, n, fresh);
        let counts = uses(ops);
        let mut items = ready.items.iter();
        let valid = all_match(
            ready.items.iter().map(|i| i.index),
            &allowed,
            |index, slot| {
                let Some(i) = items.next() else { return false };
                let Some(Op::Upload {
                    into,
                    buffer,
                    copies,
                    ..
                }) = ops.get(index)
                else {
                    return false;
                };
                // The Batch is append-only before take. No footprints have been
                // moved or modified yet. The same indices still own the originals.
                Arc::ptr_eq(&i.target, into)
                    && unique(&counts, into)
                    && !into.ready()
                    && *buffer == i.buffer
                    && texture_matches(slot, &i.texture)
                    && copies.len() == i.copies.len()
            },
        );
        if !valid {
            CONFLICT.fetch_add(1, Relaxed);
            return None;
        }
        let mut regions = 0;
        for item in &ready.items {
            if let Op::Upload { copies, .. } = &mut ops[item.index] {
                regions += copies.len() as u64;
                copies.clear();
            }
        }
        USED.fetch_add(1, Relaxed);
        REGIONS.fetch_add(regions, Relaxed);
        Some((ready.lease, ready.list))
    }
}

#[cfg(test)]
mod tests {
    use super::ResolvedOp::*;
    use super::*;
    #[test]
    fn only_isolated_new_cpu_targets_can_move() {
        let ops = [
            Upload { op_idx: 0, into: 0 },
            Upload { op_idx: 2, into: 1 },
            Upload { op_idx: 3, into: 2 },
            Copy {
                op_idx: 4,
                from: 1,
                into: 2,
            },
            GpuUpload { op_idx: 5, into: 3 },
            Upload { op_idx: 6, into: 3 },
            Upload { op_idx: 7, into: 4 },
            Upload { op_idx: 8, into: 4 },
            Upload { op_idx: 9, into: 5 },
            Upload {
                op_idx: 12,
                into: 6,
            },
        ];
        assert_eq!(candidates(&ops, 7, |i| i != 5), [(0, 0), (12, 6)]);
    }

    #[test]
    fn prior_reads_and_large_numbers_of_writes_exclude_the_entire_target() {
        let mut ops = vec![Copy {
            op_idx: 0,
            from: 0,
            into: 1,
        }];
        ops.extend((1..=256).map(|op_idx| Upload { op_idx, into: 0 }));
        ops.push(Upload {
            op_idx: 257,
            into: 1,
        });
        assert!(candidates(&ops, 2, |_| true).is_empty());
    }

    #[test]
    fn only_a_complete_ordered_subset_can_be_adopted() {
        let allowed = [(2, 0), (3, 5), (7, 9), (8, 10)];
        assert!(all_match([2, 7], &allowed, |op, slot| matches!(
            (op, slot),
            (2, 0) | (7, 9)
        )));
        for bad in [[2, 6], [3, 9], [7, 2], [2, 2]] {
            assert!(!all_match(bad, &allowed, |_, _| true));
        }
        assert!(!all_match([2, 7], &allowed, |_, slot| slot != 9));
    }

    #[test]
    fn late_or_failed_work_never_spills_into_another_drain() {
        let mut batch = Batch::new();
        let (sender, rx) = mpsc::sync_channel(1);
        batch.ticket = Ticket(Some(rx));
        let (_, late) = batch.take();
        assert!(batch.take().1.0.is_none());
        assert!(
            late.adopt(&mut [], &[], 0, |_| panic!(), |_, _| panic!())
                .is_none()
        );
        drop(sender);
        let (sender, rx) = mpsc::sync_channel(1);
        drop(sender);
        let failed = Ticket(Some(rx));
        assert!(
            failed
                .adopt(&mut [], &[], 0, |_| panic!(), |_, _| panic!())
                .is_none()
        );
    }
}
