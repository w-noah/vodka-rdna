//! The host CPU: what it is (vendor, family, model, core microarchitecture),
//! how its cores are laid out (performance and efficiency cores, SMT), and
//! from that its compute: a figure in "Zen 3 core equivalents" and the worker
//! counts that compile pipelines and translate shaders on it.
//!
//! Everything that sizes CPU-bound work asks [`profile`] (once per process)
//! and reads [`CpuProfile::compute`] / [`tuning`] rather than counting
//! logical processors itself: a 6-core Zen 4 and a 4P+8E Alder Lake both
//! report 12 logical processors and compile at very different rates.
//!
//! The per-core factors ([`Microarch::ipc`], [`Microarch::e_core_ipc`]) are
//! rough single-thread compile throughput estimates (DXC and the driver
//! compilers are branchy integer code), relative to a Zen 3 core at 1.0.
//! They only rank CPUs into worker counts; nothing depends on them being
//! exact.
//!
//! `LARP_CPU_PROFILE=off` turns the per-CPU tuning off: every count is then
//! the one made from the logical processor count alone, as before.

use std::sync::OnceLock;

/// The CPU's maker, from CPUID leaf 0.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Vendor {
    Amd,
    Intel,
    Other,
}

/// The core design, as far as compile throughput goes.
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord)]
pub enum Microarch {
    /// Not recognised (another vendor, a CPU older or newer than this
    /// table, or not x86-64): sized by the logical processor count alone.
    Unknown,
    /// AMD Zen and Zen+ (family 17h, Ryzen 1000/2000).
    Zen1,
    /// AMD Zen 2 (Ryzen 3000, Zen 2 APUs).
    Zen2,
    /// AMD Zen 3 and Zen 3+ (Ryzen 5000/6000).
    Zen3,
    /// AMD Zen 4 (Ryzen 7000/8000).
    Zen4,
    /// AMD Zen 5 and later (family 1Ah, Ryzen 9000).
    Zen5,
    /// Intel Skylake to Comet Lake (6th to 10th generation client cores).
    Skylake,
    /// Intel Ice Lake, Tiger Lake, Rocket Lake (Sunny/Willow/Cypress Cove).
    SunnyCove,
    /// Intel Alder Lake and Raptor Lake (Golden/Raptor Cove + Gracemont).
    AlderLake,
    /// Intel Meteor Lake (Redwood Cove + Crestmont).
    MeteorLake,
    /// Intel Arrow Lake, Lunar Lake and later (Lion Cove + Skymont).
    ArrowLake,
}

impl Microarch {
    /// From CPUID's vendor, family (base plus extended) and model (with the
    /// extended model).
    pub fn classify(vendor: Vendor, family: u32, model: u32) -> Microarch {
        match vendor {
            Vendor::Amd => match family {
                // (below 30h: Zen and Zen+, Picasso's 18h among them)
                0x17 if model < 0x30 => Microarch::Zen1,
                0x17 => Microarch::Zen2,
                0x19 => match model {
                    0x10..=0x1F | 0x60..=0x7F | 0xA0..=0xAF => Microarch::Zen4,
                    _ => Microarch::Zen3,
                },
                f if f >= 0x1A => Microarch::Zen5,
                _ => Microarch::Unknown,
            },
            Vendor::Intel => match family {
                6 => match model {
                    0x4E | 0x5E | 0x55 | 0x8E | 0x9E | 0xA5 | 0xA6 => Microarch::Skylake,
                    0x6A | 0x6C | 0x7D | 0x7E | 0x8C | 0x8D | 0xA7 => Microarch::SunnyCove,
                    // (8Fh Sapphire Rapids: Golden Cove cores. BEh Alder Lake-N, all
                    // efficiency cores, is left unknown: no performance core to size by.)
                    0x8F | 0x97 | 0x9A | 0xB7 | 0xBA | 0xBF => Microarch::AlderLake,
                    0xAA | 0xAC => Microarch::MeteorLake,
                    0xBD | 0xC5 | 0xC6 | 0xCC => Microarch::ArrowLake,
                    _ => Microarch::Unknown,
                },
                // Family 12h and on (Nova Lake): at least Arrow Lake's cores.
                f if f >= 0x12 => Microarch::ArrowLake,
                _ => Microarch::Unknown,
            },
            Vendor::Other => Microarch::Unknown,
        }
    }

    /// A performance core's compile throughput, a Zen 3 core being 1.0.
    pub fn ipc(self) -> f32 {
        match self {
            Microarch::Unknown => 0.8,
            Microarch::Zen1 => 0.72,
            Microarch::Zen2 => 0.85,
            Microarch::Zen3 => 1.0,
            Microarch::Zen4 => 1.12,
            Microarch::Zen5 => 1.25,
            Microarch::Skylake => 0.78,
            Microarch::SunnyCove => 0.9,
            Microarch::AlderLake => 1.1,
            Microarch::MeteorLake => 1.05,
            Microarch::ArrowLake => 1.18,
        }
    }

    /// An efficiency core's compile throughput (Gracemont, Crestmont,
    /// Skymont), on the same scale; for a design without them, a guess.
    pub fn e_core_ipc(self) -> f32 {
        match self {
            Microarch::MeteorLake => 0.6,
            Microarch::ArrowLake => 0.75,
            _ => 0.55,
        }
    }

    /// What a core's second SMT thread adds to it for compile work.
    pub fn smt_gain(self) -> f32 {
        match self {
            Microarch::Zen1 | Microarch::Zen2 => 0.3,
            Microarch::Zen3 | Microarch::Zen4 | Microarch::Zen5 => 0.25,
            _ => 0.2,
        }
    }
}

/// The widest vector extension the OS has enabled for this process.
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord)]
pub enum SimdTier {
    /// Below `x86-64-v3` (or not x86-64).
    Baseline,
    /// AVX2, FMA, BMI2: `x86-64-v3`, what the general build targets.
    Avx2,
    /// AVX-512 F/BW/CD/DQ/VL: `x86-64-v4`.
    Avx512,
}

/// How the logical processors sit on cores.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Topology {
    /// Logical processors this process may run on.
    pub logical: usize,
    /// Performance cores (every core, on a CPU of one kind).
    pub p_cores: usize,
    /// Efficiency cores (0 on a CPU of one kind).
    pub e_cores: usize,
    /// Performance cores running two threads.
    pub smt_cores: usize,
    /// Whether the layout was read from the OS rather than guessed.
    pub known: bool,
}

impl Topology {
    /// Every core.
    pub fn cores(&self) -> usize {
        self.p_cores + self.e_cores
    }

    /// Whether it has cores of two kinds.
    pub fn hybrid(&self) -> bool {
        self.e_cores > 0 && self.p_cores > 0
    }

    /// The logical processors on performance cores.
    pub fn p_threads(&self) -> usize {
        self.p_cores + self.smt_cores
    }

    /// A layout guessed from `logical` processors and `threads_per_core`.
    pub fn guessed(logical: usize, threads_per_core: usize) -> Topology {
        let logical = logical.max(1);
        let per = threads_per_core.clamp(1, 2);
        let cores = logical.div_ceil(per);
        Topology {
            logical,
            p_cores: cores,
            e_cores: 0,
            smt_cores: logical - cores,
            known: false,
        }
    }
}

/// The CPU, read once.
#[derive(Clone, Debug, PartialEq)]
pub struct CpuProfile {
    pub vendor: Vendor,
    /// The marketing name (`AMD Ryzen 7 7800X3D 8-Core Processor`).
    pub brand: String,
    pub family: u32,
    pub model: u32,
    pub arch: Microarch,
    pub topology: Topology,
    pub simd: SimdTier,
}

/// The CPU's compute, in Zen 3 core equivalents.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Compute {
    /// One performance core's single-thread throughput.
    pub per_core: f32,
    /// All performance cores with their SMT threads.
    pub p_lanes: f32,
    /// All efficiency cores.
    pub e_lanes: f32,
}

impl Compute {
    /// The whole CPU's throughput, every core and thread busy.
    pub fn total(&self) -> f32 {
        self.p_lanes + self.e_lanes
    }

    /// A rough class of the whole CPU, for logs and sizing.
    pub fn tier(&self) -> Tier {
        match self.total() {
            t if t < 6.0 => Tier::Low,
            t if t < 12.0 => Tier::Mid,
            t if t < 20.0 => Tier::High,
            _ => Tier::Enthusiast,
        }
    }
}

/// A class of CPU by total compute.
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord)]
pub enum Tier {
    /// Under 6 Zen 3 cores' worth (4-core and older 6-core parts).
    Low,
    /// 6 to 12 (6- and 8-core current parts).
    Mid,
    /// 12 to 20 (12-core, 8P+8E hybrids).
    High,
    /// 20 and over (16-core, 8P+16E hybrids, workstation parts).
    Enthusiast,
}

/// Worker counts for CPU-bound compile work on this CPU.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Tuning {
    /// Pipeline workers while the title runs and the bulk set is compiled.
    pub compile_steady: usize,
    /// Pipeline workers while the title waits at its start menu.
    pub compile_burst: usize,
    /// Pipeline workers taking background work in play.
    pub in_world: usize,
    /// Pipeline workers taking pipelines a draw waits for in play.
    pub in_world_requested: usize,
    /// Threads of an offline shader translation / pipeline preparation
    /// (nothing else runs then).
    pub offline: usize,
}

impl Tuning {
    /// The counts made from `logical` processors alone (the rules before
    /// per-CPU tuning, kept for an unknown CPU and `LARP_CPU_PROFILE=off`).
    pub fn generic(logical: usize) -> Tuning {
        let logical = logical.max(1);
        let in_world = (logical / 6).clamp(1, 3);
        let compile_steady = (logical * 3 / 4).clamp(2, 24);
        Tuning {
            compile_steady,
            compile_burst: logical.clamp(2, 24),
            in_world,
            in_world_requested: (logical / 3).clamp(2, 3).max(in_world),
            offline: compile_steady,
        }
    }
}

impl CpuProfile {
    /// The compute of these cores.
    pub fn compute(&self) -> Compute {
        let t = &self.topology;
        let per_core = self.arch.ipc();
        let p_lanes = per_core * (t.p_cores as f32 + t.smt_cores as f32 * self.arch.smt_gain());
        let e_lanes = self.arch.e_core_ipc() * t.e_cores as f32;
        Compute {
            per_core,
            p_lanes,
            e_lanes,
        }
    }

    /// Worker counts for this CPU. An unknown core design keeps
    /// [`Tuning::generic`].
    pub fn tuning(&self) -> Tuning {
        let t = &self.topology;
        let logical = t.logical.max(1);
        if self.arch == Microarch::Unknown {
            return Tuning::generic(logical);
        }
        let compute = self.compute();
        let total = compute.total();

        // While the title runs: leave it room on the fast cores. A hybrid
        // leaves 4 performance threads (the title's render and main threads
        // want them; the efficiency cores compile well enough); one kind of
        // core keeps the old quarter, half on a low-end part where the title
        // needs most of the CPU.
        let compile_steady = if t.hybrid() {
            logical.saturating_sub(t.p_threads().min(4))
        } else if compute.tier() == Tier::Low {
            logical / 2
        } else {
            logical * 3 / 4
        }
        .clamp(2, 24);

        // At the start menu every thread compiles, 24 at most: each driver
        // compile holds 400-600 MB (the runtime's RAM cap stops at 24 too).
        let compile_burst = logical.clamp(2, 24).max(compile_steady);

        // In play: by compute, not by threads (MiniXS #501 tuned 2 for a
        // 6-core Zen 3). A hybrid with efficiency cores to spare takes one more.
        let mut in_world = match total {
            x if x < 7.0 => 1,
            x if x < 12.0 => 2,
            x if x < 20.0 => 3,
            _ => 4,
        };
        if t.e_cores >= 4 {
            in_world += 1;
        }
        let in_world = in_world.min(4);
        let in_world_requested = (in_world + 1).clamp(2, 4);

        // Offline nothing else runs: every thread on a CPU fast enough per
        // core, three quarters on a slow one (it still has a desktop); 24 at
        // most, as at the start menu.
        let offline = if compute.per_core >= 1.0 {
            logical
        } else {
            logical * 3 / 4
        }
        .clamp(2, 24);

        Tuning {
            compile_steady,
            compile_burst,
            in_world,
            in_world_requested,
            offline,
        }
    }

    /// One line for logs.
    pub fn summary(&self) -> String {
        let c = self.compute();
        let t = &self.topology;
        format!(
            "{} | {:?} (family {:#x} model {:#x}) | {}P+{}E cores, {} threads{} | {:?} | compute {:.1} ({:?})",
            if self.brand.is_empty() {
                "unknown CPU"
            } else {
                &self.brand
            },
            self.arch,
            self.family,
            self.model,
            t.p_cores,
            t.e_cores,
            t.logical,
            if t.known { "" } else { " (guessed)" },
            self.simd,
            c.total(),
            c.tier(),
        )
    }
}

/// This CPU, read on the first call. Logged once.
pub fn profile() -> &'static CpuProfile {
    static PROFILE: OnceLock<CpuProfile> = OnceLock::new();
    PROFILE.get_or_init(|| {
        let p = detect();
        tracing::info!(cpu = %p.summary(), tuning = ?p.tuning(), "cpu profile");
        p
    })
}

/// The worker counts for this CPU, or [`Tuning::generic`] with
/// `LARP_CPU_PROFILE=off` (or `0`, `generic`).
pub fn tuning() -> Tuning {
    static TUNING: OnceLock<Tuning> = OnceLock::new();
    *TUNING.get_or_init(|| {
        let off = std::env::var("LARP_CPU_PROFILE")
            .is_ok_and(|v| matches!(v.trim().to_ascii_lowercase().as_str(), "off" | "0" | "generic"));
        let p = profile();
        if off {
            let t = Tuning::generic(p.topology.logical);
            tracing::info!(tuning = ?t, "cpu profile: off (LARP_CPU_PROFILE), generic worker counts");
            t
        } else {
            p.tuning()
        }
    })
}

fn logical_processors() -> usize {
    std::thread::available_parallelism().map_or(4, |n| n.get())
}

/// Reads the CPU now (not remembered: [`profile`] is).
pub fn detect() -> CpuProfile {
    let logical = logical_processors();
    let mut p = identify(logical);
    if let Some(mut t) = os_topology() {
        // The OS counts every processor; this process may have fewer.
        if t.logical > logical {
            t = scale_topology(t, logical);
        }
        // Counts are sized by what this process may run on, exactly.
        t.logical = logical;
        p.topology = t;
    }
    p
}

/// `t` cut down to `logical` processors (an affinity mask or a job object),
/// keeping its proportions.
fn scale_topology(t: Topology, logical: usize) -> Topology {
    let logical = logical.max(1);
    let ratio = logical as f32 / t.logical.max(1) as f32;
    let scale = |n: usize| ((n as f32 * ratio).round() as usize).min(logical);
    let p_cores = scale(t.p_cores).max(1);
    let e_cores = scale(t.e_cores).min(logical - p_cores);
    let smt_cores = logical.saturating_sub(p_cores + e_cores).min(p_cores);
    Topology {
        logical: p_cores + e_cores + smt_cores,
        p_cores,
        e_cores,
        smt_cores,
        known: t.known,
    }
}

#[cfg(target_arch = "x86_64")]
fn identify(logical: usize) -> CpuProfile {
    use std::arch::x86_64::{__cpuid, __cpuid_count};
    // (CPUID leaves 0, 1 and 8000_0000h exist on every x86-64 processor)
    let leaf0 = __cpuid(0);
    let mut name = Vec::with_capacity(12);
    for r in [leaf0.ebx, leaf0.edx, leaf0.ecx] {
        name.extend_from_slice(&r.to_le_bytes());
    }
    let vendor = match name.as_slice() {
        b"AuthenticAMD" => Vendor::Amd,
        b"GenuineIntel" => Vendor::Intel,
        _ => Vendor::Other,
    };
    let eax = __cpuid(1).eax;
    let base_family = (eax >> 8) & 0xF;
    let family = if base_family == 0xF {
        base_family + ((eax >> 20) & 0xFF)
    } else {
        base_family
    };
    let base_model = (eax >> 4) & 0xF;
    let model = if base_family == 0x6 || base_family == 0xF {
        base_model | ((eax >> 12) & 0xF0)
    } else {
        base_model
    };

    let max_ext = __cpuid(0x8000_0000).eax;
    let brand = if max_ext >= 0x8000_0004 {
        let mut bytes = Vec::with_capacity(48);
        for leaf in 0x8000_0002..=0x8000_0004u32 {
            let r = __cpuid(leaf);
            for v in [r.eax, r.ebx, r.ecx, r.edx] {
                bytes.extend_from_slice(&v.to_le_bytes());
            }
        }
        String::from_utf8_lossy(&bytes)
            .trim_matches(|c: char| c == '\0' || c.is_whitespace())
            .to_owned()
    } else {
        String::new()
    };

    // Threads per core: AMD's leaf 8000_001Eh (Zen on), Intel's leaf 0Bh SMT level.
    let threads_per_core = match vendor {
        Vendor::Amd if max_ext >= 0x8000_001E => {
            ((__cpuid(0x8000_001E).ebx >> 8) & 0xFF) as usize + 1
        }
        Vendor::Intel if leaf0.eax >= 0xB => {
            let r = __cpuid_count(0xB, 0);
            if (r.ecx >> 8) & 0xFF == 1 {
                (r.ebx & 0xFFFF) as usize
            } else {
                1
            }
        }
        _ => 1,
    };

    CpuProfile {
        vendor,
        brand,
        family,
        model,
        arch: Microarch::classify(vendor, family, model),
        topology: Topology::guessed(logical, threads_per_core),
        simd: simd_tier(),
    }
}

#[cfg(not(target_arch = "x86_64"))]
fn identify(logical: usize) -> CpuProfile {
    CpuProfile {
        vendor: Vendor::Other,
        brand: String::new(),
        family: 0,
        model: 0,
        arch: Microarch::Unknown,
        topology: Topology::guessed(logical, 1),
        simd: SimdTier::Baseline,
    }
}

#[cfg(target_arch = "x86_64")]
fn simd_tier() -> SimdTier {
    use std::arch::is_x86_feature_detected as has;
    if has!("avx512f")
        && has!("avx512bw")
        && has!("avx512cd")
        && has!("avx512dq")
        && has!("avx512vl")
    {
        SimdTier::Avx512
    } else if has!("avx2") && has!("fma") && has!("bmi2") {
        SimdTier::Avx2
    } else {
        SimdTier::Baseline
    }
}

/// The cores as Windows lists them (`GetLogicalProcessorInformationEx`,
/// `RelationProcessorCore`): efficiency class and threads per core.
#[cfg(windows)]
fn os_topology() -> Option<Topology> {
    unsafe extern "system" {
        fn GetLogicalProcessorInformationEx(
            relationship: i32,
            buffer: *mut u8,
            length: *mut u32,
        ) -> i32;
    }
    const RELATION_PROCESSOR_CORE: i32 = 0;
    let mut len = 0u32;
    // SAFETY: a null buffer with length 0 asks for the size needed.
    unsafe {
        GetLogicalProcessorInformationEx(RELATION_PROCESSOR_CORE, std::ptr::null_mut(), &mut len)
    };
    if len == 0 {
        return None;
    }
    let mut buf = vec![0u8; len as usize];
    // SAFETY: `buf` holds `len` writable bytes.
    let ok = unsafe {
        GetLogicalProcessorInformationEx(RELATION_PROCESSOR_CORE, buf.as_mut_ptr(), &mut len)
    };
    if ok == 0 {
        return None;
    }
    buf.truncate(len as usize);
    parse_core_records(&buf)
}

#[cfg(not(windows))]
fn os_topology() -> Option<Topology> {
    None
}

/// Reads `SYSTEM_LOGICAL_PROCESSOR_INFORMATION_EX` records of
/// `RelationProcessorCore`: `Relationship` (u32), `Size` (u32), then
/// `PROCESSOR_RELATIONSHIP`: `Flags` (u8, `LTP_PC_SMT` = 1),
/// `EfficiencyClass` (u8, higher is faster), 20 reserved bytes,
/// `GroupCount` (u16), then `GroupCount` `GROUP_AFFINITY` of 16 bytes
/// (`Mask` u64, `Group` u16, 6 reserved). Cores of the highest efficiency
/// class are performance cores; a CPU of one kind has them all in class 0.
#[cfg_attr(not(windows), allow(dead_code))]
fn parse_core_records(buf: &[u8]) -> Option<Topology> {
    let mut cores: Vec<(u8, usize)> = Vec::new();
    let mut at = 0usize;
    while at + 8 <= buf.len() {
        let rel = u32::from_le_bytes(buf[at..at + 4].try_into().ok()?);
        let size = u32::from_le_bytes(buf[at + 4..at + 8].try_into().ok()?) as usize;
        if size < 8 || at + size > buf.len() {
            break;
        }
        let rec = &buf[at..at + size];
        if rel == 0 && rec.len() >= 32 {
            let class = rec[9];
            let groups = u16::from_le_bytes([rec[30], rec[31]]) as usize;
            let mut threads = 0;
            for g in 0..groups {
                let off = 32 + g * 16;
                let Some(mask) = rec.get(off..off + 8) else {
                    break;
                };
                threads += u64::from_le_bytes(mask.try_into().ok()?).count_ones() as usize;
            }
            if threads == 0 {
                // No mask read: the SMT flag says one or two.
                threads = if rec[8] & 1 != 0 { 2 } else { 1 };
            }
            cores.push((class, threads));
        }
        at += size;
    }
    let top = cores.iter().map(|&(class, _)| class).max()?;
    let mut t = Topology {
        known: true,
        ..Topology::default()
    };
    for &(class, threads) in &cores {
        t.logical += threads;
        if class == top {
            t.p_cores += 1;
            t.smt_cores += usize::from(threads > 1);
        } else {
            t.e_cores += 1;
        }
    }
    Some(t)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn cpu(arch: Microarch, p: usize, e: usize, smt: bool) -> CpuProfile {
        let smt_cores = if smt { p } else { 0 };
        CpuProfile {
            vendor: Vendor::Other,
            brand: String::new(),
            family: 0,
            model: 0,
            arch,
            topology: Topology {
                logical: p + smt_cores + e,
                p_cores: p,
                e_cores: e,
                smt_cores,
                known: true,
            },
            simd: SimdTier::Avx2,
        }
    }

    #[test]
    fn classifies_known_parts() {
        use Microarch::*;
        assert_eq!(Microarch::classify(Vendor::Amd, 0x17, 0x08), Zen1); // Ryzen 2000
        assert_eq!(Microarch::classify(Vendor::Amd, 0x17, 0x18), Zen1); // Picasso
        assert_eq!(Microarch::classify(Vendor::Amd, 0x17, 0x71), Zen2); // Matisse
        assert_eq!(Microarch::classify(Vendor::Amd, 0x19, 0x21), Zen3); // Vermeer
        assert_eq!(Microarch::classify(Vendor::Amd, 0x19, 0x44), Zen3); // Rembrandt
        assert_eq!(Microarch::classify(Vendor::Amd, 0x19, 0x61), Zen4); // Raphael
        assert_eq!(Microarch::classify(Vendor::Amd, 0x19, 0x75), Zen4); // Phoenix
        assert_eq!(Microarch::classify(Vendor::Amd, 0x1A, 0x44), Zen5); // Granite Ridge
        assert_eq!(Microarch::classify(Vendor::Intel, 6, 0x9E), Skylake); // Coffee Lake
        assert_eq!(Microarch::classify(Vendor::Intel, 6, 0xA7), SunnyCove); // Rocket Lake
        assert_eq!(Microarch::classify(Vendor::Intel, 6, 0x97), AlderLake);
        assert_eq!(Microarch::classify(Vendor::Intel, 6, 0xB7), AlderLake); // Raptor Lake
        assert_eq!(Microarch::classify(Vendor::Intel, 6, 0xAA), MeteorLake);
        assert_eq!(Microarch::classify(Vendor::Intel, 6, 0xC6), ArrowLake);
        assert_eq!(Microarch::classify(Vendor::Intel, 0x12, 0x01), ArrowLake);
        assert_eq!(Microarch::classify(Vendor::Intel, 6, 0x8F), AlderLake); // Sapphire Rapids
        assert_eq!(Microarch::classify(Vendor::Intel, 6, 0xBE), Unknown); // Alder Lake-N
        assert_eq!(Microarch::classify(Vendor::Intel, 6, 0x3C), Unknown); // Haswell
        assert_eq!(Microarch::classify(Vendor::Other, 6, 0x9E), Unknown);
    }

    #[test]
    fn unknown_cpus_keep_the_generic_counts() {
        assert_eq!(
            cpu(Microarch::Unknown, 8, 0, true).tuning(),
            Tuning::generic(16)
        );
        let g = Tuning::generic(16);
        assert_eq!(
            (
                g.compile_steady,
                g.compile_burst,
                g.in_world,
                g.in_world_requested,
                g.offline
            ),
            (12, 16, 2, 3, 12)
        );
    }

    #[test]
    fn sizes_by_compute_not_threads() {
        // Ryzen 5 5600X: 6C/12T Zen 3, MiniXS #501's 2 in play.
        let t = cpu(Microarch::Zen3, 6, 0, true).tuning();
        assert_eq!(
            (
                t.compile_steady,
                t.compile_burst,
                t.in_world,
                t.in_world_requested,
                t.offline
            ),
            (9, 12, 2, 3, 12)
        );
        // Ryzen 7 7800X3D: 8C/16T Zen 4.
        let t = cpu(Microarch::Zen4, 8, 0, true).tuning();
        assert_eq!((t.compile_steady, t.in_world, t.offline), (12, 2, 16));
        // Ryzen 9 9950X: 16C/32T Zen 5, 24 workers at most.
        let t = cpu(Microarch::Zen5, 16, 0, true).tuning();
        assert_eq!(
            (t.compile_steady, t.compile_burst, t.in_world, t.offline),
            (24, 24, 4, 24)
        );
        // Core i7-13700K: 8P+8E, 24 threads; leaves 4 P threads in play.
        let t = cpu(Microarch::AlderLake, 8, 8, true).tuning();
        assert_eq!(
            (
                t.compile_steady,
                t.compile_burst,
                t.in_world,
                t.in_world_requested
            ),
            (20, 24, 4, 4)
        );
        // Core i5-12400: 6P, no E cores.
        let t = cpu(Microarch::AlderLake, 6, 0, true).tuning();
        assert_eq!((t.compile_steady, t.in_world), (9, 2));
        // Core i5-7600K: 4C/4T Skylake, a low-end part keeps half.
        let t = cpu(Microarch::Skylake, 4, 0, false).tuning();
        assert_eq!(
            (
                t.compile_steady,
                t.compile_burst,
                t.in_world,
                t.in_world_requested,
                t.offline
            ),
            (2, 4, 1, 2, 3)
        );
    }

    #[test]
    fn compute_counts_smt_and_efficiency_cores() {
        let c = cpu(Microarch::Zen3, 6, 0, true).compute();
        assert!((c.total() - 7.5).abs() < 1e-4);
        assert_eq!(c.tier(), Tier::Mid);
        let c = cpu(Microarch::AlderLake, 8, 8, true).compute();
        assert!((c.p_lanes - 10.56).abs() < 1e-4 && (c.e_lanes - 4.4).abs() < 1e-4);
        assert_eq!(c.tier(), Tier::High);
    }

    fn record(class: u8, smt: bool, mask: u64) -> Vec<u8> {
        let mut r = vec![0u8; 48];
        r[4..8].copy_from_slice(&48u32.to_le_bytes());
        r[8] = u8::from(smt);
        r[9] = class;
        r[30..32].copy_from_slice(&1u16.to_le_bytes());
        r[32..40].copy_from_slice(&mask.to_le_bytes());
        r
    }

    #[test]
    fn reads_hybrid_cores_from_windows_records() {
        // Two P cores with SMT, three E cores.
        let mut buf = Vec::new();
        buf.extend(record(1, true, 0b11));
        buf.extend(record(1, true, 0b1100));
        for bit in 4..7 {
            buf.extend(record(0, false, 1 << bit));
        }
        let t = parse_core_records(&buf).unwrap();
        assert_eq!(
            t,
            Topology {
                logical: 7,
                p_cores: 2,
                e_cores: 3,
                smt_cores: 2,
                known: true
            }
        );
        // One kind of core: all in class 0.
        let buf: Vec<u8> = (0..4)
            .flat_map(|i| record(0, true, 0b11 << (2 * i)))
            .collect();
        let t = parse_core_records(&buf).unwrap();
        assert_eq!((t.p_cores, t.e_cores, t.smt_cores, t.logical), (4, 0, 4, 8));
        assert_eq!(parse_core_records(&[]), None);
    }

    #[test]
    fn guesses_and_scales_layouts() {
        assert_eq!(
            Topology::guessed(16, 2),
            Topology {
                logical: 16,
                p_cores: 8,
                e_cores: 0,
                smt_cores: 8,
                known: false
            }
        );
        assert_eq!(Topology::guessed(6, 1).p_cores, 6);
        let full = Topology {
            logical: 24,
            p_cores: 8,
            e_cores: 8,
            smt_cores: 8,
            known: true,
        };
        let half = scale_topology(full, 12);
        assert_eq!(half.logical, 12);
        assert_eq!(half.p_cores + half.e_cores + half.smt_cores, 12);
    }

    #[test]
    fn detects_this_machine() {
        let p = detect();
        assert!(p.topology.logical >= 1);
        let t = p.tuning();
        assert!(t.compile_steady >= 2 && t.compile_burst >= t.compile_steady && t.in_world >= 1);
        assert!(!p.summary().is_empty());
    }
}
