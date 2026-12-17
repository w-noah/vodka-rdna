//! Video memory residency priorities (`ID3D12Device1::SetResidencyPriority`).
//! Ported from the jaxe fork of this layer (GPL-3.0-or-later), its
//! `residency` module. Not to be confused with [`crate::residency`], which
//! pages read-only textures in asynchronously (`EnqueueMakeResident`); this
//! module only says which memory the system should evict first.
//!
//! By the system's own defaults (Microsoft's "Residency" page, "Default
//! priority algorithm") a heap or committed resource made with flags that
//! say it is a render target, a depth buffer or written by shaders starts at
//! `D3D12_RESIDENCY_PRIORITY_HIGH` (plus its size in 10 MB units), and every
//! other at `D3D12_RESIDENCY_PRIORITY_NORMAL`. A heap that may hold anything
//! (`D3D12_HEAP_FLAG_NONE`) says no such thing, and a placed resource has no
//! priority of its own. So when the card's memory runs short (8 to 16 GB
//! cards), the system's video memory manager treats the layer's card heaps
//! of buffers like cold streamed textures or upload memory, and may page
//! them out to the PC's memory, which every later frame pays for. The tiers
//! below, all in D3D12's guaranteed range (`LOW` to `HIGH`; `MAXIMUM` is not
//! guaranteed everywhere):
//!
//! - [`Priority::Critical`] (`HIGH`): committed render targets, depth
//!   textures and their twins, the sharpening and frame generation surfaces,
//!   and the card heaps of placed buffers (`crate::heaps`).
//! - [`Priority::Elevated`] (between `NORMAL` and `HIGH`): textures and
//!   buffers shaders write, buffers in the card's memory the CPU maps, and
//!   the heaps of buffers placed for shaders to write (`crate::copyheaps`,
//!   `Host::uav_buffer_in_heap`).
//! - default `NORMAL`, untouched: read-only and streamed textures, so the
//!   system trims cold textures before hot targets.
//! - [`Priority::Low`] (`LOW`): upload, read-back and shared system memory.
//!
//! The alias pool's heaps (`crate::poolheap`) keep their own setting
//! (`LARP_RESIDENCY_ALIAS_POOL`, every heap at `HIGH`);
//! [`for_alias_heap_flags`] is jaxe's finer split, kept for reference.
//!
//! The priorities only matter when the system must evict: on a card with
//! room nothing changes but one call at each heap's or resource's making.
//! A placed resource has no priority of its own; its heap's counts. (jaxe
//! #9: runs on a 16 GB and an 8 GB card at or over the budget fell from
//! about 25 to 5 and from 20 to 10 frames a second and stayed there; that
//! the system moved the targets is inferred, not measured.)
//! On by default; `LARP_RESIDENCY_PRIORITY=0` (or off/false/no) turns it off.
//!
//! `LARP_RESIDENCY_TUNE=1` (default ON) raises the Elevated tier closer to
//! HIGH so that UAV textures/buffers and heaps of buffers shaders write are
//! harder for the driver to evict under VRAM pressure. Whether that reduces
//! frame spikes from re-uploads is a benchmark question, not an invariant.
//!
//! This module has no frame-based LRU or eviction pass. The driver owns
//! eviction; this code only assigns priorities when a resource or heap is
//! made. Its counters therefore describe priority assignments, not actual
//! evictions or resident bytes (which `crate::cardmem` already accounts for).

use std::sync::OnceLock;
use std::sync::atomic::{AtomicBool, AtomicU64, Ordering};

use windows::Win32::Foundation::{E_NOINTERFACE, E_NOTIMPL};
use windows::Win32::Graphics::Direct3D12::{
    D3D12_RESIDENCY_PRIORITY, D3D12_RESIDENCY_PRIORITY_HIGH, D3D12_RESIDENCY_PRIORITY_LOW,
    ID3D12Device, ID3D12Device1, ID3D12Heap, ID3D12Pageable, ID3D12Resource,
};
use windows::core::Interface;

/// Default Elevated: halfway between `D3D12_RESIDENCY_PRIORITY_NORMAL`
/// (`0x7800_0000`) and `D3D12_RESIDENCY_PRIORITY_HIGH` (`0xA001_0000`).
const PRIORITY_ELEVATED_DEFAULT: D3D12_RESIDENCY_PRIORITY =
    D3D12_RESIDENCY_PRIORITY(0x9000_0000_u32 as i32);

/// Tuned Elevated (`LARP_RESIDENCY_TUNE=1`, default ON): closer to HIGH so
/// the driver evicts UAV textures/buffers and heaps of buffers shaders write
/// less readily under VRAM pressure.
const PRIORITY_ELEVATED_TUNED: D3D12_RESIDENCY_PRIORITY =
    D3D12_RESIDENCY_PRIORITY(0x9800_0000_u32 as i32);

/// A residency tier for a committed resource or a heap.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(crate) enum Priority {
    Critical,
    Elevated,
    Low,
}

/// Whether the tuning is active (`LARP_RESIDENCY_TUNE`, on unless 0).
fn tune_enabled() -> bool {
    static ON: OnceLock<bool> = OnceLock::new();
    *ON.get_or_init(|| {
        let on = flag_on(std::env::var("LARP_RESIDENCY_TUNE").ok().as_deref());
        tracing::info!(
            on,
            "residency priority: elevated tier tuning (LARP_RESIDENCY_TUNE)"
        );
        on
    })
}

impl Priority {
    fn raw(self) -> D3D12_RESIDENCY_PRIORITY {
        match self {
            Self::Critical => D3D12_RESIDENCY_PRIORITY_HIGH,
            Self::Elevated => {
                if tune_enabled() {
                    PRIORITY_ELEVATED_TUNED
                } else {
                    PRIORITY_ELEVATED_DEFAULT
                }
            }
            Self::Low => D3D12_RESIDENCY_PRIORITY_LOW,
        }
    }
}

/// Cleared once the runtime says it has no `ID3D12Device1` or no
/// `SetResidencyPriority`.
static SUPPORTED: AtomicBool = AtomicBool::new(true);

/// Counters: priority calls made (resources + heaps), and per-tier counts.
/// [0] = total set_resource calls, [1] = total set_heap calls,
/// [2] = Critical assignments, [3] = Elevated assignments, [4] = Low assignments.
static RESIDENCY_COUNTERS: [AtomicU64; 5] = [const { AtomicU64::new(0) }; 5];

/// Read the residency counters (for diagnostics / memory line).
#[allow(dead_code)]
pub(crate) fn counters() -> [u64; 5] {
    std::array::from_fn(|i| RESIDENCY_COUNTERS[i].load(Ordering::Relaxed))
}

fn flag_on(value: Option<&str>) -> bool {
    value.map(str::trim).is_none_or(|v| {
        v != "0"
            && !v.eq_ignore_ascii_case("off")
            && !v.eq_ignore_ascii_case("false")
            && !v.eq_ignore_ascii_case("no")
    })
}

/// Whether the priorities are set (`LARP_RESIDENCY_PRIORITY`, on unless 0).
fn enabled() -> bool {
    static ON: OnceLock<bool> = OnceLock::new();
    *ON.get_or_init(|| {
        let on = flag_on(std::env::var("LARP_RESIDENCY_PRIORITY").ok().as_deref());
        tracing::info!(
            on,
            "residency priority: card memory priorities by kind (LARP_RESIDENCY_PRIORITY)"
        );
        on
    })
}

/// The tier of a committed texture by its `D3D12_RESOURCE_FLAGS`, `None` to
/// leave a read-only or streamed texture at the default.
pub(crate) fn for_texture_flags(flags: u32) -> Option<Priority> {
    const ALLOW_RENDER_TARGET: u32 = 0x1;
    const ALLOW_DEPTH_STENCIL: u32 = 0x2;
    const ALLOW_UNORDERED_ACCESS: u32 = 0x4;
    if flags & (ALLOW_RENDER_TARGET | ALLOW_DEPTH_STENCIL) != 0 {
        Some(Priority::Critical)
    } else if flags & ALLOW_UNORDERED_ACCESS != 0 {
        Some(Priority::Elevated)
    } else {
        None
    }
}

/// The tier of a heap of the alias pool's host copies (`crate::poolheap`)
/// by the `D3D12_HEAP_FLAGS` it was made with: its heap of targets, or its
/// one heap (which holds the targets too), is critical; its heaps of other
/// textures and of buffers hold what its passes write.
///
/// Not used here yet: `crate::poolheap` keeps every heap of the pool at
/// `HIGH` (`LARP_RESIDENCY_ALIAS_POOL`), which this split would lower for
/// the heaps of other textures and of buffers on a resource heap tier 1 host.
#[allow(dead_code)]
pub(crate) fn for_alias_heap_flags(flags: u32) -> Priority {
    // `D3D12_HEAP_FLAG_DENY_RT_DS_TEXTURES`: in both `ALLOW_ONLY_BUFFERS`
    // and `ALLOW_ONLY_NON_RT_DS_TEXTURES`, in neither `ALLOW_ONLY_RT_DS_TEXTURES`
    // nor `NONE`.
    const DENY_RT_DS_TEXTURES: u32 = 0x40;
    if flags & DENY_RT_DS_TEXTURES != 0 {
        Priority::Elevated
    } else {
        Priority::Critical
    }
}

/// The raw value of `priority` for a heap made by another's code (D3D12
/// Memory Allocator's pools, `crate::texheap`), which sets it itself; 0
/// (no priority set) when the priorities are off or not supported.
///
/// Not used here yet: this layer's D3D12 Memory Allocator shim
/// (`d3d12ma/shim.cpp`) takes no priority for its pools.
#[allow(dead_code)]
pub(crate) fn raw_for_heaps(priority: Priority) -> i32 {
    if enabled() && SUPPORTED.load(Ordering::Relaxed) {
        priority.raw().0
    } else {
        0
    }
}

fn count(priority: Priority) {
    let tier = match priority {
        Priority::Critical => 2,
        Priority::Elevated => 3,
        Priority::Low => 4,
    };
    RESIDENCY_COUNTERS[tier].fetch_add(1, Ordering::Relaxed);
}

/// Sets the priority of a committed resource (never a placed one: set its
/// heap's, [`set_heap`]).
pub(crate) fn set_resource(device: &ID3D12Device, resource: &ID3D12Resource, priority: Priority) {
    if !enabled() || !SUPPORTED.load(Ordering::Relaxed) {
        return;
    }
    RESIDENCY_COUNTERS[0].fetch_add(1, Ordering::Relaxed);
    count(priority);
    if let Ok(pageable) = resource.cast::<ID3D12Pageable>() {
        set_pageable(device, &pageable, priority);
    }
}

/// Sets the priority of a heap, for every resource placed in it.
pub(crate) fn set_heap(device: &ID3D12Device, heap: &ID3D12Heap, priority: Priority) {
    if !enabled() || !SUPPORTED.load(Ordering::Relaxed) {
        return;
    }
    RESIDENCY_COUNTERS[1].fetch_add(1, Ordering::Relaxed);
    count(priority);
    if let Ok(pageable) = heap.cast::<ID3D12Pageable>() {
        set_pageable(device, &pageable, priority);
    }
}

fn set_pageable(device: &ID3D12Device, pageable: &ID3D12Pageable, priority: Priority) {
    let Ok(device1) = device.cast::<ID3D12Device1>() else {
        if SUPPORTED.swap(false, Ordering::Relaxed) {
            tracing::info!("residency priority: no ID3D12Device1; the default priorities stay");
        }
        return;
    };
    let objects = [Some(pageable.clone())];
    let priorities = [priority.raw()];
    // SAFETY: one live object and one priority, as the counts say.
    match unsafe { device1.SetResidencyPriority(1, objects.as_ptr(), priorities.as_ptr()) } {
        Ok(()) => {}
        Err(e) if e.code() == E_NOTIMPL || e.code() == E_NOINTERFACE => {
            if SUPPORTED.swap(false, Ordering::Relaxed) {
                tracing::info!(error = %e, "residency priority: SetResidencyPriority not supported; the default priorities stay");
            }
        }
        Err(e) => {
            static SAID: AtomicBool = AtomicBool::new(false);
            if !SAID.swap(true, Ordering::Relaxed) {
                tracing::debug!(error = %e, ?priority, "residency priority: SetResidencyPriority failed (said once)");
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::{Priority, flag_on, for_texture_flags};
    use windows::Win32::Graphics::Direct3D12::{
        D3D12_RESIDENCY_PRIORITY_MAXIMUM, D3D12_RESIDENCY_PRIORITY_MINIMUM,
        D3D12_RESIDENCY_PRIORITY_NORMAL,
    };

    #[test]
    fn on_unless_turned_off() {
        assert!(flag_on(None));
        assert!(flag_on(Some("1")));
        assert!(flag_on(Some("")));
        for off in ["0", "off", "OFF", "false", "no", " 0 ", "off\r\n"] {
            assert!(!flag_on(Some(off)), "{off:?}");
        }
    }

    #[test]
    fn tiers_in_order_within_the_guaranteed_range() {
        let [min, low, normal, elevated, critical, max] = [
            D3D12_RESIDENCY_PRIORITY_MINIMUM,
            Priority::Low.raw(),
            D3D12_RESIDENCY_PRIORITY_NORMAL,
            Priority::Elevated.raw(),
            Priority::Critical.raw(),
            D3D12_RESIDENCY_PRIORITY_MAXIMUM,
        ]
        .map(|p| p.0 as u32);
        assert!(
            min < low && low < normal && normal < elevated && elevated < critical && critical < max
        );
    }

    #[test]
    fn alias_heap_tiers() {
        use super::for_alias_heap_flags;
        use windows::Win32::Graphics::Direct3D12::{
            D3D12_HEAP_FLAG_ALLOW_ONLY_BUFFERS, D3D12_HEAP_FLAG_ALLOW_ONLY_NON_RT_DS_TEXTURES,
            D3D12_HEAP_FLAG_ALLOW_ONLY_RT_DS_TEXTURES, D3D12_HEAP_FLAG_NONE,
        };
        // The heap of targets, and the one heap that holds every kind.
        assert_eq!(
            for_alias_heap_flags(D3D12_HEAP_FLAG_ALLOW_ONLY_RT_DS_TEXTURES.0 as u32),
            Priority::Critical
        );
        assert_eq!(
            for_alias_heap_flags(D3D12_HEAP_FLAG_NONE.0 as u32),
            Priority::Critical
        );
        assert_eq!(
            for_alias_heap_flags(D3D12_HEAP_FLAG_ALLOW_ONLY_NON_RT_DS_TEXTURES.0 as u32),
            Priority::Elevated
        );
        assert_eq!(
            for_alias_heap_flags(D3D12_HEAP_FLAG_ALLOW_ONLY_BUFFERS.0 as u32),
            Priority::Elevated
        );
    }

    #[test]
    fn texture_tiers() {
        assert_eq!(for_texture_flags(0), None);
        assert_eq!(for_texture_flags(0x8), None);
        assert_eq!(for_texture_flags(0x1), Some(Priority::Critical));
        assert_eq!(for_texture_flags(0x2 | 0x4), Some(Priority::Critical));
        assert_eq!(for_texture_flags(0x4), Some(Priority::Elevated));
    }
}
