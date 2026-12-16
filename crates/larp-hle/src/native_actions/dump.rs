//! Read-only control-table dump for mapping the game's native `INPUT_*` actions.
//!
//! Enabled with `LARP_DUMP_CONTROLS=1`. Once the control system is populated, the
//! table is dumped automatically after ~5 s, and again on every F11 press while
//! the game window is in front (up to [`MAX_DUMPS`] per run). Press F11 on foot,
//! in a car, in a plane, in menus, ... and diff the files to see which context
//! (mapping owner) each action belongs to.
//!
//! The snapshot is taken under the control system's own lock (`SYSTEM_LOCK`) and
//! only reads memory; formatting and file I/O happen after the lock is released.
//! Output: `controls_dump_<run>_<nn>_<reason>.txt` in `LARP_DATA_DIR`, else next to
//! the executable. Extra names: `control_names.txt` in the same folder, one
//! `INPUT_NAME` or `0xHASH label` per line.

use std::collections::{BTreeMap, HashMap};
use std::fmt::Write as _;
use std::path::PathBuf;
use std::sync::atomic::{AtomicBool, AtomicU32, AtomicU64, Ordering};
use std::sync::{Mutex, OnceLock};

use windows_sys::Win32::UI::Input::KeyboardAndMouse::GetAsyncKeyState;

use super::{
    BUILD, BUTTON_SRC_BASE, CLASS_PLAIN, CLASS_STEPS, CLASS_THRESHOLD, COMBO_SRC_BASE, CONTROL_ENABLED_BIT,
    CONTROL_FLAGS_OFFSET, CONTROL_SIZE, LEFT_X, LEFT_Y, NO_SOURCE, RIGHT_X, RIGHT_Y, SLOT_COUNT, SOURCES_CAP,
    control_names, controls_header, joaat, ptr_ok,
};

const VK_F11: i32 = 0x7A;
/// Frames (~60 Hz input updates) between controls first existing and the auto dump.
const AUTO_DELAY_FRAMES: u64 = 300;
const MAX_DUMPS: u32 = 64;
const MAX_OWN_MAPPINGS: usize = 64;
const MAX_LIST: usize = 256;
const MAX_SET_ENTRIES: usize = 32;

/// `LARP_DUMP_CONTROLS=1` (also `true` / `on` / `yes`).
pub(super) fn enabled() -> bool {
    static ON: OnceLock<bool> = OnceLock::new();
    *ON.get_or_init(|| {
        let on = std::env::var("LARP_DUMP_CONTROLS")
            .is_ok_and(|v| matches!(v.trim().to_ascii_lowercase().as_str(), "1" | "true" | "on" | "yes"));
        if on {
            tracing::info!("native actions: control-table dump on (auto after ~5 s, then F11)");
        }
        on
    })
}

/// Returns why a dump is due this frame (`"auto"` / `"f11"`), if one is.
pub(super) fn due(frame: u64, have_controls: bool, in_front: bool) -> Option<&'static str> {
    static FIRST: AtomicU64 = AtomicU64::new(u64::MAX);
    static AUTO_DONE: AtomicBool = AtomicBool::new(false);
    static F11_HELD: AtomicBool = AtomicBool::new(false);
    static COUNT: AtomicU32 = AtomicU32::new(0);

    // SAFETY: plain Win32 key-state query.
    let held = in_front && unsafe { GetAsyncKeyState(VK_F11) } < 0;
    let pressed = held && !F11_HELD.swap(held, Ordering::Relaxed);
    if !held {
        F11_HELD.store(false, Ordering::Relaxed);
    }
    if !have_controls || COUNT.load(Ordering::Relaxed) >= MAX_DUMPS {
        return None;
    }
    let first = match FIRST.compare_exchange(u64::MAX, frame, Ordering::Relaxed, Ordering::Relaxed) {
        Ok(_) => frame,
        Err(v) => v,
    };
    if pressed {
        COUNT.fetch_add(1, Ordering::Relaxed);
        return Some("f11");
    }
    if !AUTO_DONE.load(Ordering::Relaxed) && frame >= first.saturating_add(AUTO_DELAY_FRAMES) {
        AUTO_DONE.store(true, Ordering::Relaxed);
        COUNT.fetch_add(1, Ordering::Relaxed);
        return Some("auto");
    }
    None
}

// ---------------------------------------------------------------------------
// Snapshot (taken under SYSTEM_LOCK)
// ---------------------------------------------------------------------------

#[derive(Default)]
pub(super) struct Snapshot {
    controls: Vec<CtlSnap>,
    mappings: BTreeMap<u64, MapSnap>,
}

struct CtlSnap {
    hash: u32,
    flags: u8,
    own: Vec<u64>,
}

struct MapSnap {
    vt_rva: u64,
    owner: u64,
    ctl: u16,
    active: bool,
    entries: Vec<(u32, u32, u32)>,
    listed: Vec<u32>,
}

unsafe fn rd8(at: u64) -> u8 {
    unsafe { (at as *const u8).read_volatile() }
}
unsafe fn rd16(at: u64) -> u16 {
    unsafe { (at as *const u16).read_unaligned() }
}
unsafe fn rd32(at: u64) -> u32 {
    unsafe { (at as *const u32).read_unaligned() }
}
unsafe fn rd64(at: u64) -> u64 {
    unsafe { (at as *const u64).read_unaligned() }
}

impl Snapshot {
    unsafe fn add_mapping(&mut self, image_base: u64, m: u64, listed: Option<u32>) {
        if let Some(e) = self.mappings.get_mut(&m) {
            if let Some(k) = listed
                && !e.listed.contains(&k)
            {
                e.listed.push(k);
            }
            return;
        }
        let vt = unsafe { rd64(m) };
        let owner = unsafe { rd64(m + 0x08) };
        let set = unsafe { rd64(m + 0x10) };
        let ctl = unsafe { rd16(m + 0x18) };
        let active = unsafe { rd8(m + 0x41) } == 1;
        let mut entries = Vec::new();
        if ptr_ok(set) {
            let cnt = unsafe { rd32(set + 4) } as usize;
            let eptr = unsafe { rd64(set + 8) };
            if cnt <= MAX_SET_ENTRIES && ptr_ok(eptr) {
                for j in 0..cnt {
                    let at = eptr + (j * 12) as u64;
                    entries.push(unsafe { (rd32(at), rd32(at + 4), rd32(at + 8)) });
                }
            }
        }
        self.mappings.insert(
            m,
            MapSnap {
                vt_rva: vt.wrapping_sub(image_base),
                owner,
                ctl,
                active,
                entries,
                listed: listed.into_iter().collect(),
            },
        );
    }
}

/// Reads the live control table and source map. Call with `SYSTEM_LOCK` held.
pub(super) unsafe fn take(image_base: u64) -> Snapshot {
    let Some((count, cptr)) = (unsafe { controls_header(image_base) }) else {
        return Snapshot::default();
    };
    let hdr = (image_base as usize + SOURCES_CAP) as *const u8;
    let groups = (unsafe { hdr.cast::<u32>().read_unaligned() } & 0x0fff_ffff) as usize;
    let gptr = unsafe { hdr.add(8).cast::<u64>().read_unaligned() };
    unsafe { take_from(image_base, count, cptr, groups, gptr) }
}

/// Pointer-level reader split out so tests can drive it with a synthetic arena.
unsafe fn take_from(image_base: u64, count: usize, cptr: u64, groups: usize, gptr: u64) -> Snapshot {
    let mut snap = Snapshot::default();
    if ptr_ok(cptr) {
        for i in 0..count {
            let obj = cptr + (i * CONTROL_SIZE) as u64;
            let hash = unsafe { rd32(obj + 0x128) };
            let flags = unsafe { rd8(obj + CONTROL_FLAGS_OFFSET) };
            let n = unsafe { rd32(obj + 4) } as usize;
            let mptr = unsafe { rd64(obj + 8) };
            let mut own = Vec::new();
            if n > 0 && n <= MAX_OWN_MAPPINGS && ptr_ok(mptr) {
                for k in 0..n {
                    let m = unsafe { rd64(mptr + (k * 8) as u64) };
                    if ptr_ok(m) {
                        own.push(m);
                        unsafe { snap.add_mapping(image_base, m, None) };
                    }
                }
            }
            snap.controls.push(CtlSnap { hash, flags, own });
        }
    }
    if groups > 0 && groups < 4096 && ptr_ok(gptr) {
        for g in 0..groups {
            let blk = gptr + (g * 0x790) as u64;
            for j in 0..16u64 {
                if unsafe { rd8(blk + j) } >= 0x80 {
                    continue;
                }
                let rec = blk + 0x10 + j * 0x78;
                let key = unsafe { rd32(rec) };
                for (cnt_off, ptr_off) in [(0x0cu64, 0x10u64), (0x1cu64, 0x20u64)] {
                    let n = unsafe { rd32(rec + cnt_off) } as usize;
                    let p = unsafe { rd64(rec + ptr_off) };
                    if n == 0 || n > MAX_LIST || !ptr_ok(p) {
                        continue;
                    }
                    for q in 0..n {
                        let m = unsafe { rd64(p + (q * 8) as u64) };
                        if ptr_ok(m) {
                            unsafe { snap.add_mapping(image_base, m, Some(key)) };
                        }
                    }
                }
            }
        }
    }
    snap
}

// ---------------------------------------------------------------------------
// Formatting & output (after SYSTEM_LOCK is released)
// ---------------------------------------------------------------------------

fn out_dir() -> PathBuf {
    std::env::var_os("LARP_DATA_DIR")
        .map(PathBuf::from)
        .filter(|p| p.is_dir())
        .or_else(|| std::env::current_exe().ok().and_then(|p| p.parent().map(PathBuf::from)))
        .unwrap_or_else(|| PathBuf::from("."))
}

/// Parses `control_names.txt`: `INPUT_NAME` or `0xHASH label` per line, `#` comments.
fn parse_names(text: &str, into: &mut HashMap<u32, String>) {
    for line in text.lines() {
        let line = line.split('#').next().unwrap_or("").trim();
        if line.is_empty() {
            continue;
        }
        let mut parts = line.split_whitespace();
        let first = parts.next().unwrap_or("");
        let hex = first.strip_prefix("0x").or_else(|| first.strip_prefix("0X"));
        if let Some(hex) = hex
            && let Ok(h) = u32::from_str_radix(hex, 16)
        {
            let label: Vec<&str> = parts.collect();
            if !label.is_empty() {
                into.insert(h, label.join(" "));
            }
        } else {
            into.insert(joaat(first), first.to_ascii_uppercase());
        }
    }
}

fn names() -> &'static HashMap<u32, String> {
    static NAMES: OnceLock<HashMap<u32, String>> = OnceLock::new();
    NAMES.get_or_init(|| {
        let mut map: HashMap<u32, String> =
            control_names::KNOWN.iter().map(|&n| (joaat(n), n.to_owned())).collect();
        let path = out_dir().join("control_names.txt");
        if let Ok(text) = std::fs::read_to_string(&path) {
            let before = map.len();
            parse_names(&text, &mut map);
            tracing::info!(file = %path.display(), added = map.len().saturating_sub(before), "native actions: extra control names loaded");
        }
        map
    })
}

fn class_name(vt_rva: u64) -> String {
    match vt_rva {
        CLASS_PLAIN => "plain".to_owned(),
        CLASS_STEPS => "steps".to_owned(),
        CLASS_THRESHOLD => "thresh".to_owned(),
        other => format!("vt{other:#x}"),
    }
}

fn src_name(src: u32) -> String {
    match src {
        LEFT_X => "LS_X".to_owned(),
        LEFT_Y => "LS_Y".to_owned(),
        RIGHT_X => "RS_X".to_owned(),
        RIGHT_Y => "RS_Y".to_owned(),
        NO_SOURCE => "none".to_owned(),
        s if (BUTTON_SRC_BASE..BUTTON_SRC_BASE + SLOT_COUNT as u32).contains(&s) => {
            format!("kbm_btn{}", s - BUTTON_SRC_BASE)
        }
        s if (COMBO_SRC_BASE..COMBO_SRC_BASE + SLOT_COUNT as u32).contains(&s) => {
            format!("kbm_combo{}", s - COMBO_SRC_BASE)
        }
        s => format!("{s:#06x}"),
    }
}

fn sources_text(entries: &[(u32, u32, u32)]) -> String {
    if entries.is_empty() {
        return "-".to_owned();
    }
    let parts: Vec<String> = entries
        .iter()
        .map(|&(a, b, mode)| {
            let mut s = src_name(a);
            if b != NO_SOURCE {
                s.push('&');
                s.push_str(&src_name(b));
            }
            if mode != 0 {
                let _ = write!(s, "/m{mode}");
            }
            s
        })
        .collect();
    parts.join("+")
}

pub(super) struct Header<'a> {
    pub build: &'a str,
    pub seq: u32,
    pub reason: &'a str,
    pub frame: u64,
    pub kbm_subscribed: bool,
}

/// Renders the snapshot. `ctx_ids` maps mapping owners (contexts) to stable
/// `C<n>` ids across the dumps of one run.
fn format(snap: &Snapshot, hdr: &Header<'_>, names: &HashMap<u32, String>, ctx_ids: &mut HashMap<u64, u32>) -> (String, usize) {
    // Stable context ids: new owners numbered in ascending pointer order.
    let mut owners: Vec<u64> = snap.mappings.values().map(|m| m.owner).collect();
    owners.sort_unstable();
    owners.dedup();
    for o in &owners {
        let next = ctx_ids.len() as u32;
        ctx_ids.entry(*o).or_insert(next);
    }
    let ctx = |o: u64| ctx_ids.get(&o).copied().unwrap_or(u32::MAX);

    let count = snap.controls.len();
    let label = |hash: u32| names.get(&hash).cloned().unwrap_or_else(|| "?".to_owned());
    let named = snap.controls.iter().filter(|c| names.contains_key(&c.hash)).count();

    let mut by_ctl: BTreeMap<u16, Vec<u64>> = BTreeMap::new();
    let mut orphans = 0usize;
    for (&addr, m) in &snap.mappings {
        if usize::from(m.ctl) < count {
            by_ctl.entry(m.ctl).or_default().push(addr);
        } else {
            orphans += 1;
        }
    }

    let mut out = String::with_capacity(64 * 1024);
    let _ = writeln!(out, "# VODKA control-table dump (read-only)");
    let _ = writeln!(out, "# build={} dump={:02} reason={} frame={} kbm_subscribed={}", hdr.build, hdr.seq, hdr.reason, hdr.frame, hdr.kbm_subscribed);
    let _ = writeln!(
        out,
        "# controls={count} named={named} unnamed={} mappings={} contexts={} orphan_mappings={orphans}",
        count - named,
        snap.mappings.len(),
        owners.len()
    );
    let _ = writeln!(out, "# mapping = C<context>[*=active][~=only listed under a source, not in the control's own list]:<class>:<sources>");
    let _ = writeln!(out, "# sources = a[&b][/m<mode>] joined by '+'; 0x30xx = pad (LS_/RS_ = sticks), kbm_* = VODKA native-action sources");
    out.push('\n');

    let _ = writeln!(out, "[contexts]");
    let _ = writeln!(out, "ctx\towner\tmappings\tactive");
    let mut ctx_rows: Vec<(u32, u64, usize, usize)> = owners
        .iter()
        .map(|&o| {
            let (n, a) = snap
                .mappings
                .values()
                .filter(|m| m.owner == o)
                .fold((0, 0), |(n, a), m| (n + 1, a + usize::from(m.active)));
            (ctx(o), o, n, a)
        })
        .collect();
    ctx_rows.sort_unstable();
    for (id, o, n, a) in ctx_rows {
        let _ = writeln!(out, "C{id}\t{o:#x}\t{n}\t{a}");
    }
    out.push('\n');

    let _ = writeln!(out, "[controls]");
    let _ = writeln!(out, "idx\thash\tname\tenabled\tactive\tmappings");
    for (i, c) in snap.controls.iter().enumerate() {
        let mut addrs: Vec<u64> = c.own.clone();
        if let Some(extra) = u16::try_from(i).ok().and_then(|i| by_ctl.get(&i)) {
            for a in extra {
                if !addrs.contains(a) {
                    addrs.push(*a);
                }
            }
        }
        let any_active = addrs.iter().any(|a| snap.mappings.get(a).is_some_and(|m| m.active));
        let maps: Vec<String> = addrs
            .iter()
            .filter_map(|a| snap.mappings.get(a).map(|m| (a, m)))
            .map(|(a, m)| {
                format!(
                    "C{}{}{}:{}:{}",
                    ctx(m.owner),
                    if m.active { "*" } else { "" },
                    if c.own.contains(a) { "" } else { "~" },
                    class_name(m.vt_rva),
                    sources_text(&m.entries)
                )
            })
            .collect();
        let _ = writeln!(
            out,
            "{i:#06x}\t{:#010x}\t{}\t{}\t{}\t{}",
            c.hash,
            label(c.hash),
            u8::from(c.flags & CONTROL_ENABLED_BIT != 0),
            u8::from(any_active),
            if maps.is_empty() { "-".to_owned() } else { maps.join(" | ") }
        );
    }
    out.push('\n');

    // Which controls each input source drives (from the mappings' own source sets).
    let _ = writeln!(out, "[by_source]");
    let _ = writeln!(out, "source\tcontrols (*=active mapping)");
    let mut by_src: BTreeMap<u32, Vec<String>> = BTreeMap::new();
    for m in snap.mappings.values() {
        let Some(c) = snap.controls.get(usize::from(m.ctl)) else {
            continue;
        };
        let name = names.get(&c.hash).cloned().unwrap_or_else(|| format!("{:#010x}", c.hash));
        let tag = format!("{name}{}", if m.active { "*" } else { "" });
        for &(a, b, _) in &m.entries {
            for s in [a, b] {
                if s == NO_SOURCE {
                    continue;
                }
                let list = by_src.entry(s).or_default();
                if !list.contains(&tag) {
                    list.push(tag.clone());
                }
            }
        }
    }
    for (s, mut list) in by_src {
        list.sort();
        let _ = writeln!(out, "{}\t{}", src_name(s), list.join(", "));
    }
    (out, named)
}

/// Formats and writes one dump. Call after releasing `SYSTEM_LOCK`.
pub(super) fn write(snap: &Snapshot, reason: &str, frame: u64, kbm_subscribed: bool) {
    static SEQ: AtomicU32 = AtomicU32::new(0);
    static RUN: OnceLock<u64> = OnceLock::new();
    static CTX: OnceLock<Mutex<HashMap<u64, u32>>> = OnceLock::new();

    let seq = SEQ.fetch_add(1, Ordering::Relaxed) + 1;
    let run = *RUN.get_or_init(|| {
        std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .map_or(0, |d| d.as_secs())
    });
    let mut ctx = CTX
        .get_or_init(Default::default)
        .lock()
        .unwrap_or_else(|e| e.into_inner());
    let hdr = Header { build: BUILD, seq, reason, frame, kbm_subscribed };
    let (text, named) = format(snap, &hdr, names(), &mut ctx);
    drop(ctx);

    let path = out_dir().join(format!("controls_dump_{run}_{seq:02}_{reason}.txt"));
    match std::fs::write(&path, text) {
        Ok(()) => tracing::info!(
            file = %path.display(),
            controls = snap.controls.len(),
            named,
            mappings = snap.mappings.len(),
            "native actions: control table dumped"
        ),
        Err(e) => tracing::warn!(file = %path.display(), error = %e, "native actions: control table dump failed"),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[repr(C, align(8))]
    struct Buf<const N: usize>([u8; N]);

    fn put32<const N: usize>(b: &mut Buf<N>, off: usize, v: u32) {
        b.0[off..off + 4].copy_from_slice(&v.to_le_bytes());
    }
    fn put64<const N: usize>(b: &mut Buf<N>, off: usize, v: u64) {
        b.0[off..off + 8].copy_from_slice(&v.to_le_bytes());
    }

    #[test]
    fn dump_reads_controls_contexts_and_source_listed_mappings() {
        const IMAGE: u64 = 0x1_4000_0000;
        const OWNER: u64 = 0x7700_0000;

        // Source sets: one entry each.
        let mut set0 = Box::new(Buf::<0x20>([0; 0x20]));
        let mut set1 = Box::new(Buf::<0x20>([0; 0x20]));
        for (set, src) in [(&mut set0, 0x3004u32), (&mut set1, 0x3005u32)] {
            let at = std::ptr::addr_of!(**set) as u64;
            put32(set, 0, 1);
            put32(set, 4, 1);
            put64(set, 8, at + 0x10);
            put32(set, 0x10, src);
            put32(set, 0x14, NO_SOURCE);
            put32(set, 0x18, 0);
        }

        // Mapping 0: INPUT_JUMP, active, in the control's own list.
        let mut m0 = Box::new(Buf::<0x60>([0; 0x60]));
        put64(&mut m0, 0, IMAGE + CLASS_PLAIN);
        put64(&mut m0, 8, OWNER);
        put64(&mut m0, 0x10, std::ptr::addr_of!(*set0) as u64);
        m0.0[0x18..0x1a].copy_from_slice(&0u16.to_le_bytes());
        m0.0[0x41] = 1;
        // Mapping 1: INPUT_SPRINT, inactive, only listed under source 0x3005.
        let mut m1 = Box::new(Buf::<0x60>([0; 0x60]));
        put64(&mut m1, 0, IMAGE + CLASS_THRESHOLD);
        put64(&mut m1, 8, OWNER);
        put64(&mut m1, 0x10, std::ptr::addr_of!(*set1) as u64);
        m1.0[0x18..0x1a].copy_from_slice(&1u16.to_le_bytes());

        let own0: Box<[u64; 1]> = Box::new([std::ptr::addr_of!(*m0) as u64]);
        let listed: Box<[u64; 1]> = Box::new([std::ptr::addr_of!(*m1) as u64]);

        // Controls: 0 = INPUT_JUMP (enabled), 1 = INPUT_SPRINT, 2 = unnamed hash.
        let mut controls: Vec<Buf<CONTROL_SIZE>> = Vec::new();
        for _ in 0..3 {
            controls.push(Buf([0; CONTROL_SIZE]));
        }
        put32(&mut controls[0], 0x128, joaat("INPUT_JUMP"));
        controls[0].0[CONTROL_FLAGS_OFFSET as usize] = CONTROL_ENABLED_BIT;
        put32(&mut controls[0], 4, 1);
        put64(&mut controls[0], 8, own0.as_ptr() as u64);
        put32(&mut controls[1], 0x128, joaat("INPUT_SPRINT"));
        put32(&mut controls[2], 0x128, 0xdead_beef);

        // One source-map group with one record keyed 0x3005 listing mapping 1.
        let mut group = Box::new(Buf::<0x790>([0xff; 0x790]));
        group.0[0] = 0x01;
        put32(&mut group, 0x10, 0x3005);
        put32(&mut group, 0x10 + 0x0c, 1);
        put64(&mut group, 0x10 + 0x10, listed.as_ptr() as u64);
        put32(&mut group, 0x10 + 0x1c, 0);

        let snap = unsafe {
            take_from(IMAGE, controls.len(), controls.as_ptr() as u64, 1, std::ptr::addr_of!(*group) as u64)
        };
        assert_eq!(snap.controls.len(), 3);
        assert_eq!(snap.mappings.len(), 2);

        let names: HashMap<u32, String> =
            control_names::KNOWN.iter().map(|&n| (joaat(n), n.to_owned())).collect();
        let hdr = Header { build: "test", seq: 1, reason: "auto", frame: 0, kbm_subscribed: false };
        let mut ctx = HashMap::new();
        let (text, named) = format(&snap, &hdr, &names, &mut ctx);
        assert_eq!(named, 2);
        assert!(text.contains("controls=3 named=2 unnamed=1 mappings=2 contexts=1"), "{text}");
        assert!(text.contains("\tINPUT_JUMP\t1\t1\tC0*:plain:0x3004\n"), "{text}");
        assert!(text.contains("\tINPUT_SPRINT\t0\t0\tC0~:thresh:0x3005\n"), "{text}");
        assert!(text.contains("0xdeadbeef\t?\t0\t0\t-\n"), "{text}");
        assert!(text.contains("0x3004\tINPUT_JUMP*\n"), "{text}");
        assert!(text.contains("0x3005\tINPUT_SPRINT\n"), "{text}");
    }

    #[test]
    fn extra_names_file_accepts_names_and_hash_labels() {
        let mut map = HashMap::new();
        parse_names("# comment\nINPUT_FOO\n0xDEADBEEF guessed jump\n\n  input_bar  # trailing\n", &mut map);
        assert_eq!(map.get(&joaat("INPUT_FOO")).map(String::as_str), Some("INPUT_FOO"));
        assert_eq!(map.get(&0xdead_beef).map(String::as_str), Some("guessed jump"));
        assert_eq!(map.get(&joaat("INPUT_BAR")).map(String::as_str), Some("INPUT_BAR"));
    }
}
