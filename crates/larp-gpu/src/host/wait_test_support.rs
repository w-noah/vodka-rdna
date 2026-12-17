use std::sync::mpsc::{Sender, channel};
use std::time::Duration;

use super::*;

pub(crate) struct QueueGate(ID3D12Fence, Sender<()>);

impl QueueGate {
    pub(crate) fn new(host: &Host, queue: usize, timeout: Duration) -> Self {
        Self::on_queue(host, &host.queues[queue], timeout)
    }

    fn on_queue(host: &Host, queue: &ID3D12CommandQueue, timeout: Duration) -> Self {
        let fence: ID3D12Fence =
            unsafe { host.device.CreateFence(0, D3D12_FENCE_FLAG_NONE) }.unwrap();
        unsafe { queue.Wait(&fence, 1) }.unwrap();
        let (cancel, stopped) = channel();
        let watchdog_fence = fence.clone();
        // Keep a synchronous submission from hanging the suite if it
        // incorrectly waits for this queue before the test can resume it.
        std::thread::spawn(move || {
            if stopped.recv_timeout(timeout).is_err() {
                let _ = unsafe { watchdog_fence.Signal(1) };
            }
        });
        Self(fence, cancel)
    }

    pub(crate) fn is_closed(&self) -> bool {
        unsafe { self.0.GetCompletedValue() == 0 }
    }
}

impl Drop for QueueGate {
    fn drop(&mut self) {
        let result = unsafe { self.0.Signal(1) };
        let _ = self.1.send(());
        if !std::thread::panicking() {
            result.expect("release the host queue gate");
        }
    }
}

#[derive(Debug)]
pub(crate) struct QueueState {
    pub signalled: u64,
    pub completed: u64,
    pub waited_for_other: u64,
}

pub(crate) fn queue_state(host: &Host, queue: usize) -> QueueState {
    QueueState {
        signalled: host.signalled[queue].load(Ordering::Acquire),
        completed: unsafe { host.fences[queue].GetCompletedValue() },
        waited_for_other: host.waited.lock().unwrap_or_else(|e| e.into_inner())[queue],
    }
}

pub(crate) fn adapter_name(host: &Host) -> String {
    let adapter = host
        .adapter
        .as_ref()
        .expect("identify the test's D3D12 adapter");
    let description = unsafe { adapter.GetDesc1() }.expect("describe the test's D3D12 adapter");
    String::from_utf16_lossy(&description.Description)
        .trim_end_matches('\0')
        .to_owned()
}

#[test]
#[ignore = "requires a D3D12 adapter with graphics and copy queues"]
fn sparse_unmap_waits_for_pending_copies() {
    let host = host().expect("a D3D12 device with enhanced barriers");
    println!("D3D12 adapter: {}", adapter_name(host));
    let _submission = host.submitted.lock().unwrap();
    let gate = QueueGate::on_queue(host, &host.copy_queue, Duration::from_secs(5));
    let progress: ID3D12Fence =
        unsafe { host.device.CreateFence(0, D3D12_FENCE_FLAG_NONE) }.unwrap();

    // Publish the queued gate through the same fence as an outstanding upload.
    COPIES_UNSIGNALLED.store(true, Ordering::Relaxed);
    host.signal_copies();
    let pending = host.copy_sent.load(Ordering::Acquire);

    host.tiles_send(false, |graphics| {
        unsafe { graphics.Signal(&progress, 1) }.unwrap()
    });
    wait_for_marker(&progress, 1);
    assert!(gate.is_closed(), "a new mapping waited for the copy queue");

    host.tiles_send(true, |graphics| {
        assert_eq!(
            host.copy_waited.lock().unwrap()[crate::queues::GRAPHICS],
            pending,
            "the unmap reached the graphics queue before the copy wait"
        );
        unsafe { graphics.Signal(&progress, 2) }.unwrap();
    });
    assert!(unsafe { host.copy_fence.GetCompletedValue() } < pending);
    assert_eq!(unsafe { progress.GetCompletedValue() }, 1);

    drop(gate);
    wait_for_marker(&progress, 2);
    assert!(unsafe { host.copy_fence.GetCompletedValue() } >= pending);
}

fn wait_for_marker(fence: &ID3D12Fence, value: u64) {
    let deadline = std::time::Instant::now() + Duration::from_secs(5);
    loop {
        let completed = unsafe { fence.GetCompletedValue() };
        assert_ne!(
            completed,
            u64::MAX,
            "device removed waiting for marker {value}"
        );
        if completed >= value {
            return;
        }
        assert!(
            std::time::Instant::now() < deadline,
            "timed out waiting for marker {value}"
        );
        std::thread::sleep(Duration::from_millis(1));
    }
}

fn finish_constant_copies(host: &Host, list: &HostList, queue: usize) {
    list.close();
    let fence: ID3D12Fence = unsafe { host.device.CreateFence(0, D3D12_FENCE_FLAG_NONE) }.unwrap();
    // SAFETY: the list is closed and the caller holds its resources through the wait.
    unsafe {
        host.queues[queue].ExecuteCommandLists(&[Some(list.list.cast().unwrap())]);
        host.queues[queue].Signal(&fence, 1).unwrap();
    }
    wait_for_marker(&fence, 1);
    unsafe { host.device.GetDeviceRemovedReason() }.unwrap();
}

#[test]
#[ignore = "requires an isolated D3D12 test process with graphics and compute queues"]
fn card_constant_pool_reuses_slabs_after_release_reset_and_drop() {
    let host = host().expect("a D3D12 device with enhanced barriers");
    println!("D3D12 adapter: {}", adapter_name(host));
    let _submission = host.submitted.lock().unwrap_or_else(|e| e.into_inner());
    let source = host.uav_buffer(Pool::Diagnostics, 1 << 20).unwrap();
    let shadow = crate::shadow::Shadow::pieces(source, 0x10000, 1 << 20);
    let copy = |list: &HostList, size| list.card_constants_at(&shadow, 0x10000, size).unwrap();
    let list = host.new_list().unwrap();

    let (small, start) = copy(&list, 255);
    let (same, aligned) = copy(&list, (256 << 10) - 256);
    assert_eq!(same, small);
    assert_eq!((start, aligned), (0, 256));
    let (overflow, overflow_start) = copy(&list, 768 << 10);
    assert!(list.card_constants_at(&shadow, 0x10000, 1).is_none());
    finish_constant_copies(host, &list, crate::queues::GRAPHICS);
    list.release();

    let compute = host.new_list_for(true).unwrap();
    let (reused, start) = copy(&compute, 256);
    assert_eq!(reused, small, "an idle list still owns its constants buffer");
    assert_eq!(start, 0);
    assert_eq!(unsafe { small.GetDesc() }.Width, 256 << 10);
    assert_ne!(overflow, small);
    assert_eq!(overflow_start, 0);
    finish_constant_copies(host, &compute, crate::queues::COMPUTE);
    compute.reset();

    for _ in 0..2 {
        let next = host.new_list().unwrap();
        assert_eq!(copy(&next, 256), (small.clone(), 0));
        finish_constant_copies(host, &next, crate::queues::GRAPHICS);
        // The second iteration takes the slab returned by dropping the first list.
    }
    compute.close();
    if host.messages.is_some() {
        assert_eq!(host.log_messages(), None, "D3D12 debug-layer errors");
        println!("D3D12 debug layer reported no errors");
    }
}

#[test]
#[ignore = "requires an isolated D3D12 test process to measure Bind allocations"]
fn card_constant_pool_limits_spare_vram_after_release() {
    let host = host().expect("a D3D12 device with enhanced barriers");
    let _submission = host.submitted.lock().unwrap_or_else(|e| e.into_inner());
    let source = host.uav_buffer(Pool::Diagnostics, 1 << 20).unwrap();
    let shadow = crate::shadow::Shadow::pieces(source, 0x10000, 1 << 20);
    let bind_bytes = || crate::hostmem::now().pools[Pool::Bind as usize][crate::hostmem::Place::Card as usize];
    let before = bind_bytes();
    let lists: Vec<_> = (0..33)
        .map(|_| {
            let list = host.new_list().unwrap();
            list.card_constants_at(&shadow, 0x10000, 1 << 20).unwrap();
            list.close();
            list
        })
        .collect();
    let active = bind_bytes();
    for list in &lists {
        list.release();
    }
    let spare = bind_bytes();
    assert!(active >= 33 << 20, "test must exceed the spare cap");
    assert!(spare <= before + (32 << 20), "{spare} Bind bytes after release");
    assert!(active - spare >= 1 << 20, "excess slabs still live after release");
}
