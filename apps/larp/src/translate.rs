//! The offline batch: every shader found goes through the translator, and
//! what it cannot handle yet is tallied (decision 0003).

use std::collections::{BTreeMap, HashSet};
use std::path::{Path, PathBuf};
use std::sync::Mutex;
use std::sync::atomic::{AtomicUsize, Ordering};

use anyhow::{Context, Result};
use larp_shader::emit::host::{self, Host};
use larp_shader::emit::{self, validator::Validator};
use larp_shader::structure::{self, Atom, LaneExit};
use larp_shader::{
    Container, FourCC, HwStage, NativeProgram, RootType, ShaderError, ir, native_programs,
};
use larp_shader::{io, resource};

use crate::shader::{MAX_FILE, Source, sources};
use larp_hle::modules::d3d12x::shader_replace;

#[derive(Default)]
struct Tally {
    containers: usize,
    duplicates: usize,
    programs: usize,
    translated: usize,
    instructions: usize,
    structured: usize,
    vector: usize,
    guarded: usize,
    /// Guards that read a mask the pass cannot see into.
    opaque: usize,
    lane_branches: usize,
    uniform_branches: usize,
    tracked: usize,
    loaded: usize,
    built: usize,
    constant: usize,
    /// Descriptors and scalar accesses with a computed address term.
    dynamic: usize,
    scalar: usize,
    used: usize,
    /// Used-resource entries whose root parameter no descriptor traces
    /// to, by resource and root type.
    untraced_used: BTreeMap<String, usize>,
    /// Root parameters descriptors trace to that no used entry names.
    unlisted: usize,
    /// Vertex and pixel programs, and those whose I/O was raised.
    io_programs: usize,
    io_raised: usize,
    interpolated: usize,
    vertex_values: usize,
    /// Exports by target kind.
    exports: BTreeMap<&'static str, usize>,
    /// Exports still packed as f16 pairs after the export patch.
    compressed: usize,
    /// Vertex and pixel programs every earlier stage handled, and how far
    /// emission got with them.
    emit_programs: usize,
    emitted: usize,
    validated: usize,
    pipelines: usize,
    /// The same for compute programs.
    cs_programs: usize,
    cs_emitted: usize,
    cs_validated: usize,
    cs_pipelines: usize,
    /// The same for mesh programs.
    ms_programs: usize,
    ms_emitted: usize,
    ms_validated: usize,
    ms_pipelines: usize,
    /// Programs whose code was replaced by our own (`shader_replace`).
    replaced: usize,
    /// Pixel programs emitted whose killed lanes go on with their quad, their kills (a quad
    /// without a live lane leaves there; every lane goes on), and those translated with
    /// killed lanes leaving at the kill, as before (`structure::without_live_quads`).
    live_quads: usize,
    live_quad_kills: [usize; 2],
    live_quads_before: usize,
    /// Compute programs emitted as console waves in two host waves that meet around their LDS
    /// accesses (`emit::HostShader::lds_meetings`), and their meetings made and left out.
    lds_split: usize,
    lds_meetings: [usize; 2],
    /// Reason → programs stopped by it, and the first one.
    failed: BTreeMap<String, (usize, String)>,
    /// With `--list`: one line per program and outcome.
    list: bool,
    lines: Vec<String>,
}

impl Tally {
    fn fail(&mut self, reason: String, example: impl FnOnce() -> String) {
        if self.list {
            let e = example();
            self.lines.push(format!("{e}  {reason}"));
            self.failed.entry(reason).or_insert((0, e)).0 += 1;
            return;
        }
        self.failed
            .entry(reason)
            .or_insert_with(|| (0, example()))
            .0 += 1;
    }

    fn merge(&mut self, other: Tally) {
        self.containers += other.containers;
        self.duplicates += other.duplicates;
        self.programs += other.programs;
        self.translated += other.translated;
        self.instructions += other.instructions;
        self.structured += other.structured;
        self.vector += other.vector;
        self.guarded += other.guarded;
        self.opaque += other.opaque;
        self.lane_branches += other.lane_branches;
        self.uniform_branches += other.uniform_branches;
        self.tracked += other.tracked;
        self.loaded += other.loaded;
        self.built += other.built;
        self.constant += other.constant;
        self.dynamic += other.dynamic;
        self.scalar += other.scalar;
        self.used += other.used;
        for (k, n) in other.untraced_used {
            *self.untraced_used.entry(k).or_default() += n;
        }
        self.unlisted += other.unlisted;
        self.io_programs += other.io_programs;
        self.io_raised += other.io_raised;
        self.interpolated += other.interpolated;
        self.vertex_values += other.vertex_values;
        self.compressed += other.compressed;
        self.emit_programs += other.emit_programs;
        self.emitted += other.emitted;
        self.validated += other.validated;
        self.pipelines += other.pipelines;
        self.cs_programs += other.cs_programs;
        self.cs_emitted += other.cs_emitted;
        self.cs_validated += other.cs_validated;
        self.cs_pipelines += other.cs_pipelines;
        self.ms_programs += other.ms_programs;
        self.ms_emitted += other.ms_emitted;
        self.ms_validated += other.ms_validated;
        self.ms_pipelines += other.ms_pipelines;
        self.replaced += other.replaced;
        self.live_quads += other.live_quads;
        self.live_quad_kills[0] += other.live_quad_kills[0];
        self.live_quad_kills[1] += other.live_quad_kills[1];
        self.live_quads_before += other.live_quads_before;
        self.lds_split += other.lds_split;
        self.lds_meetings[0] += other.lds_meetings[0];
        self.lds_meetings[1] += other.lds_meetings[1];
        for (k, n) in other.exports {
            *self.exports.entry(k).or_default() += n;
        }
        self.lines.extend(other.lines);
        for (reason, (n, example)) in other.failed {
            self.failed.entry(reason).or_insert((0, example)).0 += n;
        }
    }
}

/// The optional checks after emission, one set per thread: a validator of
/// its own, and the one host device the threads share ([`open_host`]).
struct Checks<'a> {
    validator: Option<Validator>,
    host: Option<&'a (Host, emit::HostShader)>,
}

pub fn run(
    paths: Vec<PathBuf>,
    validate: bool,
    pipelines: bool,
    list: bool,
    jobs: Option<usize>,
) -> Result<()> {
    let paths = crate::default_paths(paths)?;
    // As the layer does, with our replacements (`shader_replace`).
    crate::guarded::open()?;
    // `LARP_HOST_MAX_WAVE=32`: translate as for a host whose waves have
    // at most 32 lanes (as the runtime does on such a card).
    if let Some(n) = std::env::var("LARP_HOST_MAX_WAVE").ok().and_then(|v| v.parse().ok()) {
        larp_shader::emit::set_host_max_wave(n);
    }
    // `LARP_HOST_NVIDIA=1` / `LARP_HOST_AMD=1`: as for a card of that vendor, which this command
    // does not ask the device for.
    let vendor = |name: &str| {
        std::env::var(name).ok().is_some_and(|v| {
            let s = v.trim();
            s == "1" || s.eq_ignore_ascii_case("on") || s.eq_ignore_ascii_case("true")
        })
    };
    larp_shader::emit::set_host_nvidia(vendor("LARP_HOST_NVIDIA"));
    larp_shader::emit::set_host_amd(vendor("LARP_HOST_AMD"));
    let dll = validate.then(Validator::default_path).flatten();
    if validate {
        Validator::load(dll.as_deref()).map_err(anyhow::Error::msg)?;
        println!(
            "validator    {}",
            dll.as_ref()
                .map_or("dxil.dll".into(), |p| p.display().to_string())
        );
    }
    let device = open_host(pipelines, Host::new)?.map(|h| (h, host::stub_ps()));
    let logical = std::thread::available_parallelism().map_or(4, |n| n.get());
    let threads = worker_threads(
        jobs,
        logical,
        Some(larp_core::cpu::tuning().offline),
        pipelines,
        larp_shader::emit::host_is_amd(),
        larp_gpu::pipeline::compile_slots,
    );
    let seen = Mutex::new(HashSet::new());
    let total = Mutex::new(Tally::default());
    for root in &paths {
        for entry in walkdir::WalkDir::new(root)
            .into_iter()
            .filter_map(Result::ok)
        {
            if !entry.file_type().is_file() || entry.metadata().map_or(0, |m| m.len()) > MAX_FILE {
                continue;
            }
            let Ok(data) = std::fs::read(entry.path()) else {
                continue;
            };
            let jobs = sources(&data);
            let next = AtomicUsize::new(0);
            let named = AtomicUsize::new(0);
            pool(threads.min(jobs.len()), device.as_ref(), |device| {
                if larp_tracy::ON {
                    let n = named.fetch_add(1, Ordering::Relaxed);
                    larp_tracy::thread_name(&format!("larp-translate-{n}"));
                }
                let mut t = Tally {
                    list,
                    ..Tally::default()
                };
                let mut checks = Checks {
                    validator: validate
                        .then(|| Validator::load(dll.as_deref()).ok())
                        .flatten(),
                    host: device,
                };
                while let Some(job) = jobs.get(next.fetch_add(1, Ordering::Relaxed)) {
                    translate(job, entry.path(), &seen, &mut t, &mut checks);
                }
                lock(&total).merge(t);
            });
        }
    }
    let t = total.into_inner().unwrap_or_else(|e| e.into_inner());
    println!(
        "containers   {} ({} duplicates skipped)",
        t.containers, t.duplicates
    );
    println!(
        "programs     {} translated of {} ({} IR instructions)",
        t.translated, t.programs, t.instructions
    );
    println!(
        "structured   {} of {} ({} vector instructions, {} guarded, {} on opaque masks; \
         branches {} per lane, {} uniform)",
        t.structured,
        t.translated,
        t.vector,
        t.guarded,
        t.opaque,
        t.lane_branches,
        t.uniform_branches
    );
    println!(
        "resources    {} of {} tracked (descriptors {} loaded, {} built, {} constant; \
         {} scalar accesses; {} with a computed term)",
        t.tracked, t.translated, t.loaded, t.built, t.constant, t.scalar, t.dynamic
    );
    println!(
        "  used-resource entries {}: {} not traced {:?}; {} traced parameters not listed",
        t.used,
        t.untraced_used.values().sum::<usize>(),
        t.untraced_used,
        t.unlisted
    );
    println!(
        "I/O          {} of {} vertex and pixel programs raised ({} interpolations, \
         {} vertex values; exports {:?}, {} still f16 pairs)",
        t.io_raised, t.io_programs, t.interpolated, t.vertex_values, t.exports, t.compressed
    );
    println!(
        "DXIL         {} emitted of {} vertex and pixel programs; {} validated, {} pipelines",
        t.emitted, t.emit_programs, t.validated, t.pipelines
    );
    println!(
        "             {} emitted of {} compute programs; {} validated, {} pipelines",
        t.cs_emitted, t.cs_programs, t.cs_validated, t.cs_pipelines
    );
    println!(
        "             {} emitted of {} mesh programs; {} validated, {} pipelines",
        t.ms_emitted, t.ms_programs, t.ms_validated, t.ms_pipelines
    );
    println!(
        "live quads   {} pixel programs whose killed lanes go on with their quad ({} kills a quad \
         without a live lane leaves at, {} every lane goes on past; listed with --list); {} \
         translated with them leaving at the kill, as before",
        t.live_quads, t.live_quad_kills[0], t.live_quad_kills[1], t.live_quads_before
    );
    println!(
        "LDS meetings {} compute programs whose console waves are two host waves meeting around their \
         LDS accesses: {} meetings made, {} left out where no LDS write lies since they met (listed with --list)",
        t.lds_split, t.lds_meetings[0], t.lds_meetings[1]
    );
    let [_, refused, untranslated] = shader_replace::counts();
    println!(
        "replaced     {} programs by our own code; {refused} replacements refused, {untranslated} for programs that do not translate",
        t.replaced
    );
    let mut lines = t.lines;
    lines.sort();
    for l in lines {
        println!("{l}");
    }
    let mut failed: Vec<_> = t.failed.into_iter().collect();
    failed.sort_by_key(|(_, (n, _))| std::cmp::Reverse(*n));
    for (reason, (n, example)) in failed {
        println!("  {n:>7}  {reason}  (e.g. {example})");
    }
    Ok(())
}

fn translate(
    source: &Source,
    path: &Path,
    seen: &Mutex<HashSet<blake3::Hash>>,
    t: &mut Tally,
    checks: &mut Checks,
) {
    let example = || format!("{}{}", path.display(), source.label());
    let Some(bytes) = source.bytes() else {
        return t.fail("corrupt record".into(), example);
    };
    // The hash a run's log names the shader by (`hash=` in "first bind",
    // "shader does not translate", "host pipeline refused").
    let hash = blake3::hash(&bytes).to_hex()[..16].to_owned();
    let _zone = larp_tracy::zone!("translate (offline)", "{hash}");
    let example = || format!("{}{} #{hash}", path.display(), source.label());
    t.containers += 1;
    let Ok(container) = Container::parse(&bytes) else {
        return t.fail("no DXIL part (SM5 or older)".into(), example);
    };
    let Some(dxil) = container.part(FourCC::DXIL).map(|p| p.data) else {
        return t.fail("no DXIL part (SM5 or older)".into(), example);
    };
    // `~`: the hash of the code alone; containers that differ only around
    // it are translated once, the others listed as duplicates of it.
    let code = blake3::hash(dxil);
    let code8 = code.to_hex()[..8].to_owned();
    let example = || format!("{} ~{code8}", example());
    if !lock(seen).insert(code) {
        t.duplicates += 1;
        if t.list {
            t.lines.push(format!("{}  duplicate", example()));
        }
        return;
    }
    let programs = match native_programs(dxil) {
        Ok(p) => p,
        Err(e) => return t.fail(e.to_string(), example),
    };
    translate_programs(&container, &hash, programs, &example, t, checks);
}

fn translate_programs(
    container: &Container,
    hash: &str,
    programs: Vec<NativeProgram>,
    example: &dyn Fn() -> String,
    t: &mut Tally,
    checks: &mut Checks,
) {
    for p in programs {
        // A pixel program whose killed lanes go on with their quad and does not translate so:
        // once more with them leaving at the kill, as `emit::translate` does
        // (`structure::without_live_quads`).
        let mut first = Tally { list: t.list, ..Tally::default() };
        let emitted = translate_program(container, hash, &p, example, &mut first, checks);
        let quads = || {
            larp_shader::spill::build(&p).is_ok_and(|q| !structure::live_quad_sources(&q).is_empty())
        };
        if emitted || !quads() {
            t.merge(first);
            continue;
        }
        let mut again = Tally { list: t.list, ..Tally::default() };
        if structure::without_live_quads(|| translate_program(container, hash, &p, example, &mut again, checks)) {
            again.live_quads_before += 1;
            if again.list {
                // (the reason, and where: the example's offset)
                let why = first.failed.iter().next().map_or(String::new(), |(why, (_, e))| {
                    format!("{why}{}", e.rfind(" at 0x").map_or("", |at| &e[at..]))
                });
                again.lines.push(format!(
                    "{} {:?}  killed lanes leave at the kill, as before (going on with their quad: {why})",
                    example(),
                    p.stage
                ));
            }
        }
        t.merge(again);
    }
}

/// [`translate_programs`] of one program: whether it was emitted.
fn translate_program(
    container: &Container,
    hash: &str,
    p: &NativeProgram,
    example: &dyn Fn() -> String,
    t: &mut Tally,
    checks: &mut Checks,
) -> bool {
    let _zone = larp_tracy::zone!("translate program", "{:?}", p.stage);
    t.programs += 1;
    let mut emitted = false;
    match larp_shader::spill::build(p) {
        Ok(program) => {
            // Listed structure walks as host ray queries, as the layer translates them.
            let program = emit::sites::substituted(container, p, &program).unwrap_or(program);
            t.translated += 1;
            t.instructions += program.blocks.iter().map(|b| b.insts.len()).sum::<usize>();
            // Per-lane descriptors are traced on the per-lane form; its
            // failure is listed after the resources' and I/O's.
            let structured = structure::structure(&program);
            let lanes = structured.as_ref().ok();
            let res = match resource::track(&program, &p.layout, p.stage, lanes) {
                Ok(r) => {
                    tally_resources(p, &r, t);
                    Some(r)
                }
                Err(ShaderError::Unsupported { offset, what }) => {
                    t.fail(format!("resources: {what}"), || {
                        format!("{} {:?} at {offset:#x}", example(), p.stage)
                    });
                    None
                }
                Err(e) => {
                    t.fail(e.to_string(), || format!("{} {:?}", example(), p.stage));
                    None
                }
            };
            let graphics = matches!(p.stage, HwStage::Vs | HwStage::Ps);
            let compute = p.stage == HwStage::Cs;
            let mut raised = None;
            if graphics || compute || p.stage == HwStage::Ms {
                t.io_programs += usize::from(graphics);
                match io::raise(&program, p) {
                    Ok(r) => {
                        if graphics {
                            tally_io(&r, t);
                        }
                        raised = Some(r);
                    }
                    Err(ShaderError::Unsupported { offset, what }) => t
                        .fail(format!("I/O: {what}"), || {
                            format!("{} {:?} at {offset:#x}", example(), p.stage)
                        }),
                    Err(e) => t.fail(e.to_string(), || format!("{} {:?}", example(), p.stage)),
                }
            }
            let structured = match structured {
                Ok(s) => {
                    tally_structured(&program, &s, t);
                    Some(s)
                }
                Err(e) => {
                    let reason = match e {
                        ShaderError::Unsupported { what, .. } => format!("structure: {what}"),
                        ShaderError::Isa { reason, .. } => format!("structure: {reason}"),
                        e => e.to_string(),
                    };
                    t.fail(reason, || format!("{} {:?}", example(), p.stage));
                    None
                }
            };
            if let (Some(r), Some(i), Some(s)) = (res, raised, structured) {
                let label = || format!("{} {:?}", example(), p.stage);
                *counter(t, p.stage, 0) += 1;
                match emit::emit(container, p, &program, &s, &i, &r) {
                    Ok(mut shader) => {
                        *counter(t, p.stage, 1) += 1;
                        emitted = true;
                        // Kills whose killed lanes go on with their quad.
                        let [by_quad, on] = emit::live_quads_lowered();
                        if by_quad + on > 0 {
                            t.live_quads += 1;
                            t.live_quad_kills[0] += by_quad as usize;
                            t.live_quad_kills[1] += on as usize;
                            if t.list {
                                t.lines.push(format!(
                                    "{}  killed lanes go on with their quad: {by_quad} kills a quad without a live lane leaves at, {on} every lane goes on past",
                                    label()
                                ));
                            }
                        }
                        let [made, left] = shader.lds_meetings;
                        if made + left > 0 {
                            t.lds_split += 1;
                            t.lds_meetings[0] += made as usize;
                            t.lds_meetings[1] += left as usize;
                            if t.list {
                                t.lines.push(format!("{}  LDS meetings: {made} made, {left} left out", label()));
                            }
                        }
                        // As the layer does, our own code in place of
                        // the translation's; the checks below are then of it.
                        let replaced = shader_replace::stage_name(shader.stage)
                            .and_then(|stage| shader_replace::apply(hash, stage, &mut shader));
                        if let Some(file) = replaced {
                            t.replaced += 1;
                            if t.list {
                                t.lines.push(format!("{}  replaced by {}", label(), file.display()));
                            }
                        }
                        check(shader, t, checks, label);
                    }
                    Err(ShaderError::Unsupported { offset, what }) => t
                        .fail(format!("emit: {what}"), || {
                            format!("{} at {offset:#x}", label())
                        }),
                    Err(e) => t.fail(format!("emit: {e}"), label),
                }
            }
        }
        Err(e) => {
            let reason = match e {
                ShaderError::Unsupported { what, .. } => format!("unsupported: {what}"),
                e => e.to_string(),
            };
            t.fail(reason, || format!("{} {:?}", example(), p.stage));
        }
    }
    if !emitted && let Some(stage) = shader_replace::stage_name(p.stage) {
        // As the layer does: a replacement with an interface of its own made from the layout.
        let replaced = shader_replace::without_translation(hash, stage, p).and_then(|mut shader| {
            shader_replace::apply(hash, stage, &mut shader).map(|file| (shader, file))
        });
        match replaced {
            Some((shader, file)) => {
                t.replaced += 1;
                let label = || format!("{} {:?}", example(), p.stage);
                if t.list {
                    t.lines.push(format!("{}  replaced without a translation by {}", label(), file.display()));
                }
                check(shader, t, checks, label);
            }
            None => shader_replace::untranslated(hash, stage),
        }
    }
    emitted
}

/// Validates an emitted shader if asked to.
fn check(
    mut shader: emit::HostShader,
    t: &mut Tally,
    checks: &mut Checks,
    label: impl Fn() -> String,
) {
    if t.list && !shader.half_views.is_empty() {
        t.lines.push(format!(
            "{}  moves halves as unsigned integers through table places {:?} ({} accesses)",
            label(),
            shader.half_views,
            shader.half_accesses
        ));
    }
    if t.list && !shader.slot_views.is_empty() {
        t.lines.push(format!(
            "{}  takes as a view's slot alone the table entries (table, entry) {:?}",
            label(),
            shader.slot_views
        ));
    }
    if t.list && shader.root_srvs.contains(&emit::SLOT_SHIFTS) {
        t.lines.push(format!("{}  adds raw view shifts (t253)", label()));
    }
    // `LARP_EMIT_DUMP` with `--list`: every emitted shader as a file.
    if t.list
        && let Ok(dir) = std::env::var("LARP_EMIT_DUMP")
    {
        let name: String = label()
            .chars()
            .map(|c| if c.is_ascii_alphanumeric() { c } else { '_' })
            .collect();
        let _ = std::fs::write(
            format!("{dir}/{}.dxil", &name[name.len().saturating_sub(100)..]),
            &shader.dxil,
        );
    }
    if let Some((h, stub_ps)) = checks.host {
        let made = match shader.stage {
            HwStage::Vs => h.pipeline(&shader, stub_ps).map(drop),
            HwStage::Cs => h.compute_pipeline(&shader).map(drop),
            HwStage::Ms => h.mesh_pipeline(&shader, stub_ps).map(drop),
            _ => host::stub_vs(&shader).and_then(|vs| h.pipeline(&vs, &shader).map(drop)),
        };
        match made {
            Ok(()) => {
                *counter(t, shader.stage, 3) += 1;
                if t.list {
                    t.lines.push(format!("{}  pipeline created", label()));
                }
            }
            Err(e) => t.fail(format!("pipeline: {e}"), &label),
        }
    }
    let Some(v) = checks.validator.as_mut() else {
        return;
    };
    match v.validate(&mut shader.dxil) {
        Ok(()) => {
            *counter(t, shader.stage, 2) += 1;
            if t.list {
                t.lines.push(format!("{}  validated", label()));
            }
        }
        Err(text) => {
            let first = text
                .lines()
                .find(|l| l.contains("error"))
                .unwrap_or(text.lines().next().unwrap_or(""))
                .to_owned();
            if let Ok(dir) = std::env::var("LARP_EMIT_DUMP") {
                let n = t
                    .failed
                    .get(&format!("validator: {first}"))
                    .map_or(0, |f| f.0);
                if n < 3 {
                    let name = format!(
                        "{dir}/{}_{n}",
                        first
                            .chars()
                            .filter(char::is_ascii_alphanumeric)
                            .take(40)
                            .collect::<String>()
                    );
                    let _ = std::fs::write(format!("{name}.dxil"), &shader.dxil);
                    let _ = std::fs::write(format!("{name}.txt"), format!("{}\n{text}", label()));
                }
            }
            t.fail(format!("validator: {first}"), label);
        }
    }
}

/// Emission counts of `stage`'s kind: 0 programs, 1 emitted, 2 validated,
/// 3 pipelines.
fn counter(t: &mut Tally, stage: HwStage, k: usize) -> &mut usize {
    let [a, b, c, d] = match stage {
        HwStage::Cs => [
            &mut t.cs_programs,
            &mut t.cs_emitted,
            &mut t.cs_validated,
            &mut t.cs_pipelines,
        ],
        HwStage::Ms => [
            &mut t.ms_programs,
            &mut t.ms_emitted,
            &mut t.ms_validated,
            &mut t.ms_pipelines,
        ],
        _ => [
            &mut t.emit_programs,
            &mut t.emitted,
            &mut t.validated,
            &mut t.pipelines,
        ],
    };
    [a, b, c, d].into_iter().nth(k).expect("0 to 3")
}

fn tally_io(r: &io::Io, t: &mut Tally) {
    t.io_raised += 1;
    for (_, i) in &r.interps {
        match i {
            io::Interp::Interpolated { .. } => t.interpolated += 1,
            io::Interp::Vertex { .. } => t.vertex_values += 1,
            io::Interp::Weighted { .. } => t.interpolated += 1,
        }
    }
    for e in &r.exports {
        let kind = match e.target {
            io::Target::Color(_) => "color",
            io::Target::Depth => "depth",
            io::Target::Null => "null",
            io::Target::Position(_) => "position",
            io::Target::Param { .. } => "param",
            io::Target::Unread => "unread param",
            io::Target::Primitive => "primitive",
            io::Target::PrimitiveParam { .. } => "primitive param",
        };
        *t.exports.entry(kind).or_default() += 1;
        t.compressed += usize::from(e.compressed);
    }
}

fn tally_resources(p: &NativeProgram, r: &resource::Resources, t: &mut Tally) {
    t.tracked += 1;
    t.scalar += r.scalar.len();
    t.dynamic += r.scalar.iter().filter(|s| s.1.dynamic.is_some()).count();
    let address = |load| r.scalar.iter().find(|s| s.0 == load).map(|s| s.1);
    let mut traced = HashSet::new();
    for leaf in r.descriptors.iter().flat_map(|d| d.source.leaves()) {
        let a = match *leaf {
            resource::Source::Loaded { load, .. } | resource::Source::Fetched { load, .. } => {
                t.loaded += 1;
                address(load)
            }
            resource::Source::Built { address, .. } => {
                t.built += 1;
                t.dynamic += usize::from(address.dynamic.is_some());
                Some(address)
            }
            resource::Source::Constant(_) => {
                t.constant += 1;
                None
            }
            resource::Source::Phi { .. }
            | resource::Source::Select { .. }
            | resource::Source::Lanes { .. }
            | resource::Source::LanePhi { .. } => {
                unreachable!("leaves are no phis, selects or per-lane choices")
            }
        };
        // Heaps hold dynamic resources, which no used entry lists; code
        // tables are no root parameter.
        if let Some(a) = a
            && a.param != resource::CODE
            && !matches!(
                p.layout[a.param].root,
                RootType::ResourceHeap | RootType::SamplerHeap
            )
        {
            traced.insert(p.layout[a.param].user_data);
        }
    }
    // Root constants are listed as a CBV, read straight from the SGPRs.
    traced.extend(
        r.params
            .iter()
            .map(|&(_, param, _)| &p.layout[param])
            .filter(|l| l.root == RootType::Constants)
            .map(|l| l.user_data),
    );
    let listed: HashSet<u8> = p.used.iter().map(|u| u.user_data).collect();
    t.used += p.used.len();
    // Immediate samplers are literals in the code: the distinct sampler
    // values (decoded) are matched against the listed entries, which do not
    // say which value is whose.
    let mut values: Vec<emit::StaticSampler> = Vec::new();
    for d in r
        .descriptors
        .iter()
        .filter(|d| d.role == resource::Role::Sampler)
    {
        for leaf in d.source.leaves() {
            if let resource::Source::Constant(words) = leaf
                && let Ok(w) = <[u32; 4]>::try_from(&words[..words.len().min(4)])
            {
                let s = emit::StaticSampler::from_words(w);
                if !values.contains(&s) {
                    values.push(s);
                }
            }
        }
    }
    // Engines often declare equal samplers at several registers, so equal
    // values may stand for several entries, but never more values than
    // entries.
    let immediate = p
        .used
        .iter()
        .filter(|u| u.root == RootType::ImmediateSampler)
        .count();
    let samplers_match = !values.is_empty() && values.len() <= immediate;
    let matched = |u: &&larp_shader::UsedResource| {
        if u.root == RootType::ImmediateSampler {
            samplers_match
        } else {
            traced.contains(&u.user_data)
        }
    };
    for u in p.used.iter().filter(|u| !matched(u)) {
        *t.untraced_used
            .entry(format!("{:?} via {:?}", u.kind, u.root))
            .or_default() += 1;
    }
    t.unlisted += traced.difference(&listed).count();
}

fn tally_structured(program: &ir::Program, s: &structure::Structured, t: &mut Tally) {
    t.structured += 1;
    for (block, guards) in program.blocks.iter().zip(&s.guards) {
        t.vector += block
            .insts
            .iter()
            .filter(|i| i.read(ir::Reg::S(ir::EXEC)).is_some())
            .count();
        for &g in guards.iter().flatten() {
            t.guarded += 1;
            let support = s.bools.support(g);
            t.opaque += usize::from(support.iter().any(|a| matches!(a, Atom::Opaque(..))));
        }
    }
    for exit in &s.exits {
        if let LaneExit::Branch { when, .. } = *exit {
            if s.bools
                .support(when)
                .iter()
                .all(|a| matches!(a, Atom::Uniform(_)))
            {
                t.uniform_branches += 1;
            } else {
                t.lane_branches += 1;
            }
        }
    }
}

fn lock<T>(m: &Mutex<T>) -> std::sync::MutexGuard<'_, T> {
    m.lock().unwrap_or_else(|e| e.into_inner())
}

/// The host device pipelines are made on, with `--pipelines`: one for the
/// whole batch, made by `make` (`Host::new`), whose error ends the batch.
///
/// Each worker made a device of its own before, up to one per logical
/// processor at once (issue #129). One is enough: `Host` holds only an
/// `ID3D12Device`, which the `windows` crate declares `Send` and `Sync`,
/// and D3D12 devices are free-threaded, pipeline creation included.
fn open_host<H>(pipelines: bool, make: impl FnOnce() -> Result<H, String>) -> Result<Option<H>> {
    pipelines.then(make).transpose().map_err(anyhow::Error::msg)
}

/// Runs `work` on `threads` threads at once, each given the one `host`.
fn pool<H: Sync>(threads: usize, host: Option<&H>, work: impl Fn(Option<&H>) + Sync) {
    std::thread::scope(|s| {
        for _ in 0..threads {
            s.spawn(|| work(host));
        }
    });
}

/// How many threads translate (`jobs`, else every one of `logical`
/// processors). With `pipelines` each also has the host driver compile,
/// which commits memory of its own: at most as many as a run's workers
/// (the CPU's offline count `cpu_offline`, `larp_core::cpu::Tuning::offline`,
/// else three quarters of the processors, 2 to 24; at most 8 on an AMD card
/// (`amd`), `larp_gpu::pipeline`; an explicit `jobs` 1 to 24, as
/// `LARP_PIPELINE_WORKERS` is), and of those what the commit headroom
/// allows (`slots`, `larp_gpu::pipeline::compile_slots`). At least one.
fn worker_threads(
    jobs: Option<usize>,
    logical: usize,
    cpu_offline: Option<usize>,
    pipelines: bool,
    amd: bool,
    slots: impl Fn(usize) -> usize,
) -> usize {
    if !pipelines {
        return jobs.unwrap_or(logical).max(1);
    }
    let wanted = jobs.map_or_else(
        || {
            // The CPU's offline count (`larp_core::cpu::Tuning::offline`):
            // every thread on a fast core design, three quarters otherwise.
            let n = cpu_offline.unwrap_or((logical * 3 / 4).clamp(2, 24)).clamp(1, 32);
            // AMD's compiler (`amdxc64`) crashed with more at once (larp #208).
            if amd { n.min(8) } else { n }
        },
        |j| j.clamp(1, 24),
    );
    slots(wanted).clamp(1, wanted)
}

/// The containers [`prepare_shaders`] has workers take, held a batch at a
/// time: one is handed on once it holds `max_bytes` or more. All of them
/// were held at once before, read before the first was translated.
struct Batcher {
    max_bytes: usize,
    bytes: usize,
    items: Vec<Vec<u8>>,
}

impl Batcher {
    fn new(max_bytes: usize) -> Batcher {
        Batcher { max_bytes, bytes: 0, items: Vec::new() }
    }

    /// Adds `item`: the batch, if it is full now.
    fn push(&mut self, item: Vec<u8>) -> Option<Vec<Vec<u8>>> {
        self.bytes += item.len();
        self.items.push(item);
        (self.bytes >= self.max_bytes).then(|| self.rest())
    }

    /// What is held, however much.
    fn rest(&mut self) -> Vec<Vec<u8>> {
        self.bytes = 0;
        std::mem::take(&mut self.items)
    }
}

/// The bytes of shader containers [`prepare_shaders`] holds at once, about.
const PREPARE_BATCH: usize = 256 << 20;

fn replay_progress(done: usize, total: usize) {
    use std::io::Write;
    println!("PIPELINE_PROGRESS {done}/{total}");
    let _ = std::io::stdout().flush();
}

/// Load the shader-affecting settings read-only, before any translation.
/// An unidentified/fresh title still gets gameplay's defaults and env overrides.
fn prepare_settings(cfg: &larp_core::Config, paths: &[PathBuf]) -> Result<bool> {
    let mut roots = HashSet::new();
    for path in cfg.game_dir.iter().chain(paths.iter()) {
        let root = if path.is_file() { path.parent().unwrap_or(path) } else { path.as_path() };
        let manifest = root.join("MicrosoftGame.config");
        match std::fs::metadata(&manifest) {
            Ok(_) => { roots.insert(std::fs::canonicalize(root)?); }
            Err(e) if e.kind() == std::io::ErrorKind::NotFound => {}
            Err(e) => return Err(e).with_context(|| format!("reading {}", manifest.display())),
        }
    }
    if roots.len() > 1 {
        eprintln!("more than one game root contains MicrosoftGame.config (set LARP_GAME_DIR); using default shader settings");
        return larp_hle::settings::prepare_shaders(None).map(|_| false).map_err(Into::into);
    }
    let Some(root) = roots.into_iter().next() else {
        return larp_hle::settings::prepare_shaders(None).map_err(Into::into);
    };
    let manifest = std::fs::read_to_string(root.join("MicrosoftGame.config"))?;
    let mut title = larp_hle::runtime::Title::from_manifest(&manifest);
    anyhow::ensure!(title.id != 0, "MicrosoftGame.config has no valid TitleId");
    title.storage = cfg.data_dir.join(format!("{:08X}", title.id)).join("storage");
    let settings = title.settings_file();
    larp_hle::runtime::set_title(title);
    // Gameplay warns about and ignores a damaged settings file; so does preparation.
    match larp_hle::settings::prepare_shaders(Some(&settings)) {
        Ok(found) => Ok(found),
        Err(e) => {
            eprintln!("ignoring unreadable shader settings at {}: {e}", settings.display());
            larp_hle::settings::prepare_shaders(None).map(|_| false).map_err(Into::into)
        }
    }
}

/// Every shader container in the files under `paths`, by its bytes.
fn each_container(paths: &[PathBuf], mut f: impl FnMut(std::borrow::Cow<'_, [u8]>)) {
    for root in paths {
        for entry in walkdir::WalkDir::new(root)
            .into_iter()
            .filter_map(Result::ok)
        {
            if !entry.file_type().is_file()
                || entry.metadata().map_or(0, |m| m.len()) > MAX_FILE
            {
                continue;
            }
            let Ok(data) = std::fs::read(entry.path()) else {
                continue;
            };
            for src in sources(&data) {
                if let Some(bytes) = src.bytes() {
                    f(bytes);
                }
            }
        }
    }
}

/// Prepares translations and, with `pipelines`, replays recorded game states
/// through gameplay's host. `PROGRESS` counts shader containers;
/// `PIPELINE_PROGRESS` counts completed replay attempts (including failures).
/// Only `PIPELINE_COMPLETE` follows successful blob flush and read-back.
pub fn prepare_shaders(
    paths: Vec<PathBuf>,
    pipelines: bool,
    jobs: Option<usize>,
) -> Result<()> {
    use std::io::Write as _;

    // `LARP_PREPARE_PIPELINES=0` keeps shader translation but skips replay.
    let pipelines = pipelines
        && !matches!(std::env::var("LARP_PREPARE_PIPELINES").as_deref().map(str::trim), Ok("0" | "off" | "false"));
    let paths = crate::default_paths(paths)?;
    let cfg = larp_core::Config::load()?;
    larp_gpu::pipeline::check_shader_cache_available(&cfg.cache_dir)?;
    let settings_found = prepare_settings(&cfg, &paths)?;
    let replay_enabled = if pipelines {
        let list_found = match larp_gpu::pipeline::check_recorded_list(&cfg.cache_dir.join("pipelines")) {
            Ok(found) => {
                if !found { println!("PIPELINE_UNAVAILABLE missing-list"); }
                found
            }
            Err(e) => {
                eprintln!("recorded pipeline list is unusable: {e:#}");
                println!("PIPELINE_UNAVAILABLE invalid-list");
                false
            }
        };
        if !settings_found { println!("PIPELINE_UNAVAILABLE missing-settings"); }
        list_found && settings_found
    } else { false };
    let _cache_lease = replay_enabled
        .then(|| larp_gpu::pipeline::offline_cache_lease(&cfg.cache_dir)).transpose()?;
    if replay_enabled {
        anyhow::ensure!(std::env::var("LARP_PREPARE_ONLY").unwrap_or_default().trim().is_empty(),
            "LARP_PREPARE_ONLY cannot be combined with actual recorded pipeline replay");
    }
    let cache_dir = cfg.cache_subdir("shaders")?;
    larp_hle::modules::d3d12x::use_shader_cache(cache_dir.clone());
    crate::guarded::open()?;
    larp_hle::modules::d3d12x::prepare_host_for_cache();
    if replay_enabled { larp_gpu::pipeline::ensure_offline()?; }

    println!("cache_dir    {}", cache_dir.display());
    println!(
        "host         wave32={} view_heap_limit={} view_title_limit={}",
        larp_shader::emit::host_uses_wave32(),
        larp_shader::emit::view_heap_limit(),
        larp_shader::emit::view_title_limit()
    );
    let _ = std::io::stdout().flush();

    // First pass: count the unique shader containers across all input paths
    // so we report accurate PROGRESS done/total counts, keeping only their
    // hashes.
    // The same pass stores, beside the list of the title's creations (its
    // own, or the one a release ships: hashes and render state only), the
    // containers it names from these files, so the next start makes those
    // pipelines before the title asks (`larp_gpu::pipeline::created`).
    let pipelines_dir = cache_dir.with_file_name("pipelines");
    // Independent of replay: missing settings (a fresh install) only turn the
    // replay off, never the adoption of the shipped list and its containers.
    let mut wanted = larp_gpu::pipeline::listed_containers_wanted(&pipelines_dir);
    let wanted_total = wanted.len();
    let mut found: Vec<(String, Vec<u8>)> = Vec::new();
    let mut found_bytes = 0usize;
    let mut stored = 0usize;
    let mut store_failed = None;
    let mut store = |found: &mut Vec<(String, Vec<u8>)>| {
        if store_failed.is_some() {
            found.clear();
            return;
        }
        if found.is_empty() {
            return;
        }
        if let Err(e) = larp_gpu::pipeline::ensure_offline() {
            store_failed = Some(std::io::Error::other(e.to_string()));
            found.clear();
            return;
        }
        match larp_gpu::pipeline::store_listed_containers(&pipelines_dir, found) {
            Ok(()) => stored += found.len(),
            Err(e) => store_failed = Some(e),
        }
        found.clear();
    };
    let mut seen: HashSet<blake3::Hash> = HashSet::new();
    each_container(&paths, |bytes| {
        let h = blake3::hash(&bytes);
        if seen.insert(h) && !wanted.is_empty() {
            let hash = h.to_hex()[..16].to_owned();
            if wanted.remove(&hash) {
                found_bytes += bytes.len();
                found.push((hash, bytes.into_owned()));
                if found_bytes >= 64 << 20 {
                    store(&mut found);
                    found_bytes = 0;
                }
            }
        }
    });
    store(&mut found);
    if wanted_total > 0 {
        println!(
            "listed       {stored}/{wanted_total} containers of the listed pipelines stored from the game files ({})",
            pipelines_dir.display()
        );
    }
    if let Some(e) = store_failed {
        // The next start simply makes those pipelines itself.
        eprintln!("storing recorded pipeline shader containers failed: {e}");
    }
    let replay = if replay_enabled {
        match larp_gpu::pipeline::OfflineReplay::open(replay_progress) {
            Ok(replay) => Some(replay),
            Err(e) => {
                eprintln!("recorded pipeline replay is unusable: {e:#}");
                println!("PIPELINE_UNAVAILABLE invalid-recorded-files");
                None
            }
        }
    } else { None };

    let total = seen.len();
    println!("PROGRESS 0/{total}");
    let _ = std::io::stdout().flush();
    if total == 0 && replay.is_none() {
        println!("prepared     0/0 shaders (no shader containers found)");
        return Ok(());
    }

    let logical = std::thread::available_parallelism().map_or(4, |n| n.get());
    let threads = worker_threads(
        jobs,
        logical,
        Some(larp_core::cpu::tuning().offline),
        replay_enabled,
        larp_shader::emit::host_is_amd(),
        larp_gpu::pipeline::compile_slots,
    );
    let done = AtomicUsize::new(0);
    let ok_count = AtomicUsize::new(0);
    let skip_count = AtomicUsize::new(0);
    let progress_lock = Mutex::new(());

    // Shader-only diagnostics may restrict translation to selected containers.
    let only: Vec<String> = std::env::var("LARP_PREPARE_ONLY")
        .map(|v| v.split(',').map(|h| h.trim().to_ascii_lowercase()).filter(|h| !h.is_empty()).collect())
        .unwrap_or_default();
    let name = |bytes: &[u8]| {
        let h = blake3::hash(bytes);
        format!("{:016x}", u64::from_be_bytes(h.as_bytes()[..8].try_into().expect("8 bytes")))
    };
    let prepare = |batch: &[Vec<u8>]| {
        let next = AtomicUsize::new(0);
        pool(threads.min(batch.len()), replay.as_ref(), |replay| {
            while let Some(bytes) = batch.get(next.fetch_add(1, Ordering::Relaxed)) {
                if let Some(replay) = replay {
                    replay.run_one();
                }
                let hash = name(bytes);
                if !only.is_empty() && !only.contains(&hash) {
                    done.fetch_add(1, Ordering::Relaxed);
                    continue;
                }
                // `LARP_PREPARE_SAVE=<folder>`: the containers taken, as files, to prepare again alone.
                if let Some(dir) = std::env::var_os("LARP_PREPARE_SAVE") {
                    let _ = std::fs::write(std::path::Path::new(&dir).join(format!("{hash}.bin")), bytes);
                }
                let warmed = match replay.and_then(|r| r.warm_container(bytes)) {
                    Some(true) => Ok(None),
                    Some(false) => Err("recorded shader translation failed".to_owned()),
                    None => larp_hle::modules::d3d12x::warm_container(bytes).map(Some),
                };
                match warmed {
                    Ok(shader) => {
                        ok_count.fetch_add(1, Ordering::Relaxed);
                        if let Some(shader) = shader
                            && let Some(dir) = std::env::var_os("LARP_PREPARE_SAVE") {
                            let _ = std::fs::write(std::path::Path::new(&dir).join(format!("{hash}.dxil")), &shader.dxil);
                        }
                    }
                    Err(_) => {
                        skip_count.fetch_add(1, Ordering::Relaxed);
                    }
                }
                let d = done.fetch_add(1, Ordering::Relaxed) + 1;
                if d.is_multiple_of(64) || d == total {
                    let _g = lock(&progress_lock);
                    println!("PROGRESS {d}/{total}");
                    let _ = std::io::stdout().flush();
                }
            }
        });
    };

    // Second pass: the containers counted, each once, a batch at a time.
    let mut batcher = Batcher::new(PREPARE_BATCH);
    let mut offline_error = None;
    each_container(&paths, |bytes| {
        if offline_error.is_some() {
            return;
        }
        if seen.remove(&blake3::hash(&bytes))
            && let Some(batch) = batcher.push(bytes.into_owned())
        {
            if replay_enabled && let Err(e) = larp_gpu::pipeline::ensure_offline() {
                offline_error = Some(e);
                return;
            }
            prepare(&batch);
        }
    });
    if let Some(e) = offline_error {
        return Err(e);
    }
    if replay_enabled { larp_gpu::pipeline::ensure_offline()?; }
    prepare(&batcher.rest());
    if let Some(replay) = &replay {
        pool(threads, Some(replay), |replay| {
            while replay.expect("replay queue").run_one() {}
        });
    }
    // A file that changed or went between the passes leaves fewer done.
    let d = done.load(Ordering::Relaxed);
    if d != total && !d.is_multiple_of(64) {
        println!("PROGRESS {d}/{total}");
        let _ = std::io::stdout().flush();
    }

    larp_hle::modules::d3d12x::flush_shader_cache();
    if replay_enabled { larp_gpu::pipeline::ensure_offline()?; }
    if let Some(replay) = &replay {
        let report = replay.finish()?;
        if report.amd_skipped > 0 {
            println!("PIPELINE_SKIPPED amd-excluded {}", report.amd_skipped);
        }
        if let Some(reason) = report.unavailable() {
            println!("PIPELINE_UNAVAILABLE {reason}");
        } else {
            println!("PIPELINE_COMPLETE {0}/{0}", report.attempted);
        }
        println!("replayed     {} reusable pipeline results, {} AMD exclusions, {} process-specific sampler skips, {} missing containers ({} attempts)",
            report.reusable, report.amd_skipped, report.sampler_skipped, report.missing_containers, report.attempted);
    }
    let (hits, misses) = larp_hle::modules::d3d12x::shader_cache_stats();
    println!(
        "prepared     {}/{total} shaders ({hits} cached, {misses} newly translated, {} skipped)",
        ok_count.load(Ordering::Relaxed),
        skip_count.load(Ordering::Relaxed),
    );
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn fresh_shader_preparation_initializes_settings_without_creating_user_files() {
        let root = PathBuf::from("target").join(format!("prepare-settings-{}", std::process::id()));
        std::fs::create_dir_all(&root).unwrap();
        let cfg = larp_core::Config {
            game_dir: Some(root.clone()), data_dir: root.join("data"), cache_dir: root.join("cache"),
        };
        assert!(!prepare_settings(&cfg, &[]).unwrap(), "standalone shader inputs need no title");
        std::fs::write(root.join("MicrosoftGame.config"), "<Game><TitleId>1234ABCD</TitleId></Game>").unwrap();
        assert!(!prepare_settings(&cfg, &[]).unwrap(), "fresh settings permit default/env shader warming");
        assert!(!cfg.data_dir.exists(), "offline initialization must not create default settings");
        let settings = cfg.data_dir.join("1234ABCD").join("settings.ini");
        std::fs::create_dir_all(settings.parent().unwrap()).unwrap();
        std::fs::write(&settings, "vignette = corrupted").unwrap();
        assert!(!prepare_settings(&cfg, &[]).unwrap(), "corruption falls back to defaults and disables replay");
        std::fs::write(&settings, "vignette = off").unwrap();
        assert!(prepare_settings(&cfg, &[]).unwrap());
        std::fs::remove_dir_all(root).unwrap();
    }

    /// Stands in for the host device: counts how many are made.
    struct Device(u32);

    #[test]
    fn one_host_is_made_and_every_worker_shares_it() {
        let made = AtomicUsize::new(0);
        let host = open_host(true, || {
            made.fetch_add(1, Ordering::Relaxed);
            Ok(Device(7))
        })
        .unwrap();
        let seen = Mutex::new(Vec::new());
        // Two batches of eight workers, as two files or batches are.
        for _ in 0..2 {
            pool(8, host.as_ref(), |h| {
                lock(&seen).push(h.map(|d| (std::ptr::from_ref(d) as usize, d.0)));
            });
        }
        assert_eq!(made.load(Ordering::Relaxed), 1, "one device for the whole run");
        let seen = seen.into_inner().unwrap();
        assert_eq!(seen.len(), 16);
        let first = seen[0].expect("workers are given the host");
        assert!(seen.iter().all(|s| *s == Some(first)), "every worker shares the one host");

        let none = open_host(false, || -> Result<Device, String> { panic!("no device without --pipelines") });
        assert!(none.unwrap().is_none());
        assert!(open_host(true, || -> Result<Device, String> { Err("no device".into()) }).is_err());
    }

    #[test]
    fn the_host_device_and_its_stub_are_shared_across_threads() {
        fn shared<T: Send + Sync>() {}
        shared::<Host>();
        shared::<emit::HostShader>();
    }

    #[test]
    fn workers_making_pipelines_are_bounded_by_commit_headroom() {
        // Translation alone: every logical processor, or as asked.
        assert_eq!(worker_threads(None, 32, None, false, false, |_| 1), 32);
        assert_eq!(worker_threads(Some(5), 32, None, false, false, |_| 1), 5);
        // With pipelines: the runtime's worker count at most, then the
        // commit headroom's slots.
        assert_eq!(worker_threads(None, 32, None, true, false, |n| n), 24);
        assert_eq!(worker_threads(None, 8, None, true, false, |n| n), 6);
        assert_eq!(worker_threads(None, 32, None, true, false, |n| n.min(3)), 3);
        assert_eq!(worker_threads(Some(64), 32, None, true, false, |n| n.min(4)), 4);
        // An explicit --jobs is held to the runtime's 24 workers at most too.
        assert_eq!(worker_threads(Some(64), 32, None, true, false, |n| n), 24);
        assert_eq!(worker_threads(Some(3), 32, None, true, false, |n| n), 3);
        assert_eq!(worker_threads(Some(0), 32, None, true, false, |_| 0), 1);
        assert_eq!(worker_threads(None, 1, None, false, false, |n| n), 1);
        // On an AMD card, 8 at most unless --jobs asks, as a run's workers.
        assert_eq!(worker_threads(None, 16, None, true, true, |n| n), 8);
        assert_eq!(worker_threads(None, 32, None, true, true, |n| n), 8);
        assert_eq!(worker_threads(None, 8, None, true, true, |n| n), 6);
        assert_eq!(worker_threads(Some(12), 32, None, true, true, |n| n), 12);
        assert_eq!(worker_threads(None, 32, None, false, true, |n| n), 32);
        // The CPU's offline count, when known: past 24 on a fast 32-thread
        // part, still 8 on an AMD card, still under the headroom's slots.
        assert_eq!(worker_threads(None, 32, Some(32), true, false, |n| n), 32);
        assert_eq!(worker_threads(None, 8, Some(3), true, false, |n| n), 3);
        assert_eq!(worker_threads(None, 32, Some(32), true, true, |n| n), 8);
        assert_eq!(worker_threads(None, 32, Some(32), true, false, |n| n.min(2)), 2);
        assert_eq!(worker_threads(Some(5), 32, Some(32), true, false, |n| n), 5);
    }

    #[test]
    fn containers_are_handed_on_in_batches_of_bounded_bytes() {
        let mut batcher = Batcher::new(100);
        let mut batches = Vec::new();
        for len in [40, 40, 40, 10, 200, 5] {
            if let Some(batch) = batcher.push(vec![0u8; len]) {
                batches.push(batch.iter().map(Vec::len).collect::<Vec<_>>());
            }
        }
        batches.push(batcher.rest().iter().map(Vec::len).collect());
        // Handed on once it holds 100 bytes or more; the rest at the end.
        assert_eq!(batches, [vec![40, 40, 40], vec![10, 200], vec![5]]);
        assert!(batcher.rest().is_empty());
    }
}
