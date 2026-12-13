//! The DualSense's speaker, as the PS5 build drives it.
//!
//! 移植自 Chris346logo/dualsense-ps5-parity 的 `dualsense/speaker.rs`（该实现源自
//! VIctory-xmem 那条线，GPL-3.0-or-later），接在 vodka 自己的 haptics 播放线程上。
//!
//! PS5 版比 Xbox 版多建一个混音组：`Pad`，单声道，在 `PadHaptics` 之前建好并注册
//! （PS5 `0x2ddb4c0`，组放在混音管理器的 +0x3cd38，索引在 `0xe7a7dc6`）。输出选择
//! 器为 6 的声音走这里：手机、通话、警用电台。每一混音帧，输出级把该组的 256 个
//! 采样（钳到 -1..1）交给手柄的扬声器端口，走同一根 USB 音频的通道 2。
//!
//! Xbox 版不建 `Pad` 组，路由总是落到「选择器 6 → 选择器 2 的组（电视）」这条退路，
//! 选择器 6 只剩手柄震动。这里在 DualSense 打开、USB 音频在播时：
//!
//! - 在音频初始化调 `PadHaptics` 制造函数的地方插一脚，先建 `Pad` 再建 `PadHaptics`；
//! - 让那条退路别把选择器 6 改成 2；
//! - 选择器查组表时，选择器 6 返回 `Pad`；
//! - 选择器 6 的分支里补上 PS5 的两路送出：`Pad` 一份（两倍增益、双声道取单声道），
//!   电视一份（原来的声像送出），然后照旧走震动；
//! - 混音输出步里把 `Pad` 的那一帧抄进环形缓冲，由 haptics 的 WASAPI 线程写进
//!   手柄 4 通道音频的通道 2，并把输出报文设成「走扬声器」。
//!
//! `LARP_DS_SPEAKER=0` 关掉扬声器，声音照旧留在电视上。

use std::collections::VecDeque;
use std::sync::Mutex;
use std::sync::atomic::{AtomicBool, AtomicI32, AtomicU32, AtomicU64, AtomicUsize, Ordering};

/// 音频初始化里调 `PadHaptics` 制造函数的那次 call。
const MAKERS_CALL: usize = 0x1d2_dd9d;
const MAKERS_CALL_BYTES: [u8; 5] = [0xe8, 0x2e, 0x52, 0xf8, 0x03];
const PAD_HAPTICS_MAKER: usize = 0x5cb_2fd0;
/// 混音管理器的建组与注册。
const MAKE_GROUP: usize = 0x180_e380;
const REGISTER_GROUP: usize = 0x58f_baa0;
/// 管理器里：组的房间（u32，挨着已建组数）、已注册组数（+0x1240 起的 18 个位置）。
const GROUP_ROOM: usize = 0x10;
const REGISTERED: usize = 0x12d0;
const REGISTER_ROOM: u32 = 18;

/// 混音管理器与组的字段（与 haptics 用的是同一套）。
const MANAGER: usize = 0xa92_4088;
const GROUP_COUNT: usize = 0x14;
const GROUPS: usize = 0x18;
const GROUP_SIZE: usize = 0x820;
const GROUP_BUFFERS: usize = 0x670;
const GROUP_CHANNELS: usize = 0x7d0;
/// 一混音帧的采样数。
const FRAME: usize = 256;

/// 路由的退路，`mov edi, 2`（声音的选择器 6 变成 2）。
const FALLBACK: usize = 0x4de_69cf;
const FALLBACK_BYTES: [u8; 5] = [0xbf, 0x02, 0x00, 0x00, 0x00];
/// 选择器查组表的函数，和路由里调它的地方。
const LOOKUP: usize = 0x4de_7250;
const LOOKUP_CALL: usize = 0x4de_6ab3;
const LOOKUP_CALL_BYTES: [u8; 5] = [0xe8, 0x98, 0x07, 0x00, 0x00];
/// 路由跳到选择器 6 分支的那条 `je`，和那个分支。
const SELECTOR_6: usize = 0x4de_6bc0;
const SELECTOR_6_BYTES: [u8; 6] = [0x0f, 0x84, 0xf6, 0x03, 0x00, 0x00];
const SELECTOR_6_CASE: usize = 0x4de_6fbc;
/// 单声道送出：组（ecx）、增益（xmm1）、声音的送出（r8）、通道（r9d）。
const SEND: usize = 0x4de_7800;
const SEND_ENTRY: [u8; 8] = [0x48, 0x83, 0xec, 0x48, 0x83, 0xf9, 0xff, 0x74];
/// 带声像的送出：组（ecx）、增益（xmm1）、声像（r8：路由帧 +0x50）、声音的送出（r9）。
const PAN_SEND: usize = 0x4de_7060;
const PAN_SEND_ENTRY: [u8; 8] = [0x83, 0xf9, 0xff, 0x74, 0x3d, 0xc4, 0xe2, 0x79];

/// 最多攒多少采样（50 ms）。
const BACKLOG: usize = 2400;
/// 播放线程每轮把它收到这么多，免得延迟越积越大（25 ms）。
const CAPPED: usize = 1200;

/// 输出报文的音频字段（SDL 的 `DS5EffectsState_t`）：扬声器音量使能 0x20、
/// 音频控制使能 0x80 在标志字节 0；第 5 字节是音量；第 7 字节的 4-5 位是输出
/// 路径，3 = 右声道走扬声器。
const ENABLE_SPEAKER_VOLUME: u8 = 0x20;
const ENABLE_AUDIO_CONTROL: u8 = 0x80;
const SPEAKER_VOLUME: u8 = 0x64;
const PATH_SPEAKER: u8 = 0x30;

static BASE: AtomicUsize = AtomicUsize::new(0);
static INSTALLED: AtomicBool = AtomicBool::new(false);
/// `Pad`：组本身与它的索引（没建出来时 -1）。
static GROUP: AtomicUsize = AtomicUsize::new(0);
static GROUP_ID: AtomicI32 = AtomicI32::new(-1);
/// 退路桩读它：选择器 6 正走 `Pad` 时是 1；以及它是否曾经走过。
static ROUTED: AtomicU32 = AtomicU32::new(0);
static EVER: AtomicBool = AtomicBool::new(false);
/// 镜像里那几个地址，给 [`stub`] 用。
static LOOKUP_AT: AtomicUsize = AtomicUsize::new(0);
static SEND_AT: AtomicUsize = AtomicUsize::new(0);
static PAN_SEND_AT: AtomicUsize = AtomicUsize::new(0);
/// 正被路由到 `Pad` 的那条声音在电视上的组（-1：没有），
/// 由 [`group_for`] 在同一个路由调用里写给 [`selector_6`] 读。
static TV_GROUP: AtomicI32 = AtomicI32::new(-1);
static CASE_AT: AtomicUsize = AtomicUsize::new(0);
/// 从混音到播放线程的环形缓冲。
static RING: Mutex<VecDeque<f32>> = Mutex::new(VecDeque::new());
/// 上一份报文里的音频状态（[`Audio`] 的 u8）。
static SENT: AtomicU32 = AtomicU32::new(0);
/// 日志计数。
static TAKEN: AtomicU64 = AtomicU64::new(0);

fn lock() -> std::sync::MutexGuard<'static, VecDeque<f32>> {
    RING.lock().unwrap_or_else(|e| e.into_inner())
}

/// `LARP_DS_SPEAKER=0` 时不接扬声器。
pub(super) fn enabled() -> bool {
    std::env::var("LARP_DS_SPEAKER").map_or(true, |v| v.trim() != "0")
}

/// 放好钩子。
///
/// # Safety
/// `base` 处已映射标题镜像，标题代码还没跑。
pub(super) unsafe fn install(base: usize) -> Result<(), String> {
    if !enabled() {
        return Err("off (LARP_DS_SPEAKER=0); selector 6 stays on the television".into());
    }
    // 全有或全无：每处都先比对，再写。
    let sites: [(usize, &[u8]); 6] = [
        (MAKERS_CALL, &MAKERS_CALL_BYTES),
        (FALLBACK, &FALLBACK_BYTES),
        (LOOKUP_CALL, &LOOKUP_CALL_BYTES),
        (SELECTOR_6, &SELECTOR_6_BYTES),
        (SEND, &SEND_ENTRY),
        (PAN_SEND, &PAN_SEND_ENTRY),
    ];
    for (rva, bytes) in sites {
        // SAFETY: 调用方的保证，代码已映射。
        if unsafe { std::slice::from_raw_parts((base + rva) as *const u8, bytes.len()) } != bytes {
            return Err(format!("title+{rva:#x} is not the expected code"));
        }
    }
    BASE.store(base, Ordering::Release);
    LOOKUP_AT.store(base + LOOKUP, Ordering::Release);
    SEND_AT.store(base + SEND, Ordering::Release);
    PAN_SEND_AT.store(base + PAN_SEND, Ordering::Release);
    CASE_AT.store(base + SELECTOR_6_CASE, Ordering::Release);
    lock().reserve(BACKLOG);
    // SAFETY: 调用方的；每处都在上面比对过。
    unsafe {
        larp_loader::call_site(base + MAKERS_CALL, &MAKERS_CALL_BYTES, make_groups as *const () as usize)
            .map_err(|e| format!("the group makers: {e}"))?;
        larp_loader::call_stub(base + FALLBACK, &FALLBACK_BYTES, &fallback_stub())
            .map_err(|e| format!("the routing's fallback: {e}"))?;
        larp_loader::call_site(base + LOOKUP_CALL, &LOOKUP_CALL_BYTES, group_for as *const () as usize)
            .map_err(|e| format!("the group lookup: {e}"))?;
        larp_loader::replace(base + SELECTOR_6, &SELECTOR_6_BYTES, selector_6 as *const () as usize)
            .map_err(|e| format!("the selector-6 case: {e}"))?;
    }
    INSTALLED.store(true, Ordering::Release);
    Ok(())
}

/// 代替 `mov edi, 2`：选择器 6 走 `Pad` 时给 6（它自己的选择器），否则 2；
/// 其它寄存器和标志位都保持原样。
fn fallback_stub() -> Vec<u8> {
    let mut code = vec![0x50, 0x9c]; // push rax; pushfq
    code.extend_from_slice(&[0x48, 0xb8]); // mov rax, &ROUTED
    code.extend_from_slice(&(&ROUTED as *const AtomicU32 as u64).to_le_bytes());
    code.extend_from_slice(&[0x83, 0x38, 0x00]); // cmp dword [rax], 0
    code.extend_from_slice(&[0xbf, 0x02, 0x00, 0x00, 0x00]); // mov edi, 2
    code.extend_from_slice(&[0x74, 0x05]); // je +5
    code.extend_from_slice(&[0xbf, 0x06, 0x00, 0x00, 0x00]); // mov edi, 6
    code.extend_from_slice(&[0x9d, 0x58, 0xc3]); // popfq; pop rax; ret
    code
}

/// 代替音频初始化里对 `PadHaptics` 制造函数的调用：先建 `Pad`（PS5 也是这么建的：
/// 一路单声道，然后注册），再照旧建 `PadHaptics`。
extern "system" fn make_groups() {
    let base = BASE.load(Ordering::Acquire);
    // SAFETY: 标题的混音管理器，音频初始化时、在它自己的线程上；制造与注册用它给
    // 的参数。
    unsafe {
        let manager = *((base + MANAGER) as *const usize);
        if manager != 0 {
            let room = *((manager + GROUP_ROOM) as *const u32);
            let made = *((manager + GROUP_COUNT) as *const u32);
            let registered = *((manager + REGISTERED) as *const u32);
            if made < room && registered < REGISTER_ROOM {
                let make: extern "system" fn(usize, *const u8, u32, u8, u8, i32) -> usize =
                    std::mem::transmute(base + MAKE_GROUP);
                let register: extern "system" fn(usize, usize) = std::mem::transmute(base + REGISTER_GROUP);
                let group = make(manager, c"Pad".as_ptr().cast(), 1, 1, 0, -1);
                let groups = *((manager + GROUPS) as *const usize);
                if let Some(id) = index(group, groups) {
                    register(manager, group);
                    GROUP.store(group, Ordering::Release);
                    GROUP_ID.store(id, Ordering::Release);
                    tracing::info!(group = id, "DualSense: 扬声器：按 PS5 的做法建好了 Pad 混音组");
                }
            } else {
                tracing::warn!(
                    made,
                    room,
                    registered,
                    "DualSense: 扬声器：没有空位建 Pad 组；选择器 6 继续留在电视上"
                );
            }
        }
        let original: extern "system" fn() = std::mem::transmute(base + PAD_HAPTICS_MAKER);
        original();
    }
}

/// 组在管理器里的索引。
fn index(group: usize, groups: usize) -> Option<i32> {
    let offset = group.checked_sub(groups).filter(|_| groups != 0)?;
    (offset % GROUP_SIZE == 0).then(|| i32::try_from(offset / GROUP_SIZE).ok()).flatten()
}

/// 代替路由里对查组表的调用：正路由时选择器 6 给 `Pad`，跟 PS5 的表一样。
extern "system" fn group_for(engine: usize, selector: u32, flag: u8) -> i32 {
    // SAFETY: 原样的查表调用，参数也是它的。
    let original: extern "system" fn(usize, u32, u8) -> i32 =
        unsafe { std::mem::transmute(LOOKUP_AT.load(Ordering::Relaxed)) };
    let id = GROUP_ID.load(Ordering::Relaxed);
    if selector == 6 && id >= 0 && ROUTED.load(Ordering::Relaxed) != 0 {
        // 声音没有扬声器时在电视上的组（选择器 2，退路的那个），给它第二路送出。
        TV_GROUP.store(original(engine, 2, flag), Ordering::Relaxed);
        return id;
    }
    original(engine, selector, flag)
}

/// 路由的选择器 6 分支，从那条 `je` 进来：当声音的组（r15d）是 `Pad` 时，补上
/// PS5 的两路送出 —— `SEND(Pad, 2 × 增益(xmm6), 声音的送出(rdi), 通道 0)` 与电视的
/// `PAN_SEND(TV, 增益(xmm6), 声音的声像(路由帧 +0x50), 声音的送出(rdi))`，然后照旧
/// 走这个分支（带标记的声音的震动）。用到的寄存器都是这个分支自己先前设过的
/// （callee-saved：r14、r15、rbx、rdi、xmm6），调用时栈保持 16 字节对齐。
#[unsafe(naked)]
extern "system" fn selector_6() {
    core::arch::naked_asm!(
        "cmp r15d, dword ptr [rip + {id}]",
        "jne 2f",
        "sub rsp, 0x20",
        "mov ecx, r15d",
        "vaddss xmm1, xmm6, xmm6",
        "mov r8, rdi",
        "xor r9d, r9d",
        "call qword ptr [rip + {send}]",
        "mov ecx, dword ptr [rip + {tv}]",
        "cmp ecx, -1",
        "je 3f",
        "vmovaps xmm1, xmm6",
        "lea r8, [rsp + 0x70]",
        "mov r9, rdi",
        "call qword ptr [rip + {pan_send}]",
        "3:",
        "add rsp, 0x20",
        "2:",
        "jmp qword ptr [rip + {case}]",
        id = sym GROUP_ID,
        send = sym SEND_AT,
        tv = sym TV_GROUP,
        pan_send = sym PAN_SEND_AT,
        case = sym CASE_AT,
    )
}

/// 现在选择器 6 是否走 `Pad`：播放线程在真的在播手柄 USB 音频（扬声器那一路）时
/// 置上，停下来时清掉。
pub(super) fn route(on: bool) {
    let on = on && INSTALLED.load(Ordering::Acquire) && GROUP_ID.load(Ordering::Acquire) >= 0;
    if ROUTED.swap(u32::from(on), Ordering::AcqRel) != u32::from(on) {
        if on {
            EVER.store(true, Ordering::Relaxed);
            tracing::info!("DualSense: 扬声器：选择器 6（手机、通话、电台）同时走手柄扬声器和电视，和 PS5 一样");
        } else {
            lock().clear();
        }
    }
}

/// 扬声器是否在播（报文要带上它的字段）。
pub(super) fn routed() -> bool {
    ROUTED.load(Ordering::Relaxed) != 0
}

/// 报文里的音频状态。
#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub(super) enum Audio {
    /// 什么都不动：手柄的音频照旧。
    Untouched,
    /// 扬声器音量，输出路径改成扬声器。
    Speaker,
    /// 扬声器用完以后，输出路径还给手柄自己的（耳机）。
    Restored,
}

impl Audio {
    fn code(self) -> u32 {
        match self {
            Audio::Untouched => 0,
            Audio::Speaker => 1,
            Audio::Restored => 2,
        }
    }

    fn from_code(code: u32) -> Self {
        match code {
            1 => Audio::Speaker,
            2 => Audio::Restored,
            _ => Audio::Untouched,
        }
    }
}

/// `before` 之后这一份报文的音频状态：在播时是扬声器，停下来以后那份报文把路径
/// 还回去一次（`ending`：退出时的报文，只要曾经播过就还），平时什么都不动。
pub(super) fn audio(before: Audio, ending: bool) -> Audio {
    if !ending && routed() {
        Audio::Speaker
    } else if before == Audio::Speaker || ending && EVER.load(Ordering::Relaxed) {
        Audio::Restored
    } else {
        Audio::Untouched
    }
}

/// 下一份报文该带的音频状态，顺手记下它。
pub(super) fn next_report() -> Audio {
    let before = Audio::from_code(SENT.load(Ordering::Relaxed));
    let now = audio(before, false);
    SENT.store(now.code(), Ordering::Relaxed);
    now
}

/// 把 `audio` 写进报文的音频字段；`e` 从标志字节 0 开始（USB 报文的第 1 字节）。
pub(super) fn set_report(e: &mut [u8], audio: Audio) {
    if e.len() < 8 {
        return;
    }
    match audio {
        Audio::Untouched => {}
        Audio::Speaker => {
            e[0] |= ENABLE_AUDIO_CONTROL | ENABLE_SPEAKER_VOLUME;
            e[5] = SPEAKER_VOLUME;
            e[7] = (e[7] & !0x30) | PATH_SPEAKER;
        }
        Audio::Restored => {
            e[0] |= ENABLE_AUDIO_CONTROL;
            e[7] &= !0x30;
        }
    }
}

/// 混音输出步里：`group` 是不是 `Pad`。
pub(super) fn is_pad(group: usize) -> bool {
    group != 0 && GROUP.load(Ordering::Relaxed) == group
}

/// 把 `Pad` 的一帧（通道 1，按 PS5 的做法钳到 -1..1）抄进环形缓冲；只在路由时抄。
///
/// # Safety
/// `group` 是 `Pad`，正在它的输出步里。
pub(super) unsafe fn take(group: usize) {
    if !routed() {
        return;
    }
    // SAFETY: 组的第一路缓冲，FRAME 个 float。
    unsafe {
        if *((group + GROUP_CHANNELS) as *const u32) == 0 {
            return;
        }
        let samples = *((group + GROUP_BUFFERS) as *const *const f32);
        if samples.is_null() {
            return;
        }
        let samples = std::slice::from_raw_parts(samples, FRAME);
        let mut ring = lock();
        if ring.is_empty() && samples.iter().all(|&s| s == 0.0) {
            return;
        }
        ring.extend(samples.iter().map(|&s| if s.is_finite() { s.clamp(-1.0, 1.0) } else { 0.0 }));
        let over = ring.len().saturating_sub(BACKLOG);
        if over > 0 {
            ring.drain(..over);
        }
        TAKEN.fetch_add(FRAME as u64, Ordering::Relaxed);
    }
}

/// 播放线程每轮取一次：把缓冲收到 [`CAPPED`] 以内，再尽量填满 `out`，返回填了多少。
pub(super) fn fill(out: &mut [f32]) -> usize {
    let mut ring = lock();
    let over = ring.len().saturating_sub(CAPPED);
    if over > 0 {
        ring.drain(..over);
    }
    let n = out.len().min(ring.len());
    for (slot, s) in out.iter_mut().zip(ring.drain(..n)) {
        *slot = s;
    }
    n
}

/// 缓冲里等着多少采样。
pub(super) fn queued() -> usize {
    lock().len()
}

/// 取走的累计算法（日志用）。
pub(super) fn taken() -> u64 {
    TAKEN.swap(0, Ordering::Relaxed)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_sites_line_up() {
        // 带声像的送出以 `cmp ecx, -1; je` 开头（没有组就没有送出）。
        assert_eq!(PAN_SEND_ENTRY[..4], [0x83, 0xf9, 0xff, 0x74]);
        // 调用位移指到的就是它调的函数。
        let target = |site: usize, bytes: &[u8]| {
            (site + 5).wrapping_add_signed(i32::from_le_bytes(bytes[1..5].try_into().unwrap()) as isize)
        };
        assert_eq!(target(MAKERS_CALL, &MAKERS_CALL_BYTES), PAD_HAPTICS_MAKER);
        assert_eq!(target(LOOKUP_CALL, &LOOKUP_CALL_BYTES), LOOKUP);
        let je = (SELECTOR_6 + 6).wrapping_add_signed(i32::from_le_bytes(SELECTOR_6_BYTES[2..].try_into().unwrap()) as isize);
        assert_eq!(je, SELECTOR_6_CASE);
    }

    #[test]
    fn group_indices_as_the_title_counts_them() {
        assert_eq!(index(0x1000 + 3 * GROUP_SIZE, 0x1000), Some(3));
        assert_eq!(index(0x1000, 0x1000), Some(0));
        assert_eq!(index(0x1001, 0x1000), None);
        assert_eq!(index(0x800, 0x1000), None);
        assert_eq!(index(0x1000, 0), None);
    }

    #[test]
    fn the_fallback_stub_fits_a_slot_and_picks_the_selector() {
        let code = fallback_stub();
        assert!(code.len() <= 48);
        assert_eq!(code[..2], [0x50, 0x9c]);
        assert_eq!(code[code.len() - 3..], [0x9d, 0x58, 0xc3]);
        // `je` 正好跳过那条 `mov edi, 6`。
        let je = code.iter().position(|&b| b == 0x74).unwrap();
        assert_eq!(code[je + 1], 5);
        assert_eq!(code[je + 2..je + 7], [0xbf, 0x06, 0, 0, 0]);
    }

    #[test]
    fn report_fields() {
        let mut e = [0u8; 47];
        e[0] = 0x0d;
        e[10] = 0x21;
        set_report(&mut e, Audio::Speaker);
        assert_eq!((e[0], e[5], e[7], e[10]), (0x0d | 0xa0, 0x64, 0x30, 0x21));
        set_report(&mut e, Audio::Restored);
        assert_eq!(e[7] & 0x30, 0);
        assert_eq!(e[0] & 0x80, 0x80);
        // 不动：手柄音频照旧。
        let mut e = [0u8; 47];
        set_report(&mut e, Audio::Untouched);
        assert!(e.iter().all(|&b| b == 0));
    }

    #[test]
    fn the_path_is_given_back_once() {
        // 没路由（测试里没人路由）：什么都不动，除非上一份报文是扬声器。
        assert_eq!(audio(Audio::Untouched, false), Audio::Untouched);
        assert_eq!(audio(Audio::Speaker, false), Audio::Restored);
        assert_eq!(audio(Audio::Restored, false), Audio::Untouched);
    }
}