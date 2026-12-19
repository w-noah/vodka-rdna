//! Every pipeline the title creates, kept on disk as the title described
//! it with the containers of its shaders, so that the next start can make
//! the host pipeline of each before the title creates it (`make::listed`).
//!
//! The title creates its whole set while it loads, the same in every run:
//! some 60,000 in its first seconds, before its menu (54,474 vertex and
//! pixel pipelines, its 2,682 compute, 2,829 with a mesh stage), and some
//! 23,500 after the start is pressed, about 23 s before its world's first
//! frame (21,984 of them with a mesh stage: the world's materials); tens
//! more in minutes of play. It never says which of
//! them a place in the world draws with: its own are precompiled, so it
//! creates every permutation and binds what it needs. Compiled anew the
//! second batch takes minutes (3.5 of them on 32 threads) and
//! the title gives it 23 seconds; with this list they are compiled while
//! the menu shows.
//!
//! A record is one creation: its shaders by stage and container hash, then
//! the subobjects of its stream that the graphics state reads
//! (`GraphicsState::read`), as the title passed them, with an input
//! layout's elements and names written out in place of its pointers. A
//! record replayed goes through the same reading as the title's call, so
//! the list outlives a change to how those subobjects are read, and a
//! change to the translator. A subobject type the reading newly takes is
//! not in the records written before: the runs after such a change list
//! those creations again, and the files are then to be deleted for a run
//! to write anew.
//!
//! Three files beside the pipelines' blobs. [`FILE`]: [`TAG`], then each record
//! behind its length. [`SHADERS_FILE`]: the containers the records name.
//! [`QUADS_FILE`]: the keys of the pipelines a draw asked a quad mask
//! variant of, which the title says only at the draw ([`note_quad`]). A
//! run appends what the files lack; creations are told apart by the key a
//! title pipeline has across runs (`make::key_of`: the title's bytes can
//! differ in their padding). The creating thread only puts its record
//! aside ([`note`]); the files are read and written by whoever saves
//! ([`save`]: the blobs' writer, and the end). A run's first save reads the files whole
//! and works out every record's key, on the saving thread. A file's
//! reading ends at the first record that does not read (one a kill cut
//! short), and the next append writes over it.

use std::collections::{HashMap, HashSet};
use std::ffi::{CStr, CString};
use std::io::{Seek, SeekFrom, Write};
use std::path::Path;
use std::sync::{Arc, Mutex};

use windows::Win32::Graphics::Direct3D12::*;
use windows::Win32::Graphics::Dxgi::Common::DXGI_FORMAT;
use windows::core::PCSTR;

use super::Shader;
use super::host::GraphicsState;

const FILE: &str = "created-pipelines.bin";
const TAG: &[u8; 8] = b"VICPSOS1";
/// The containers of the listed creations' shaders, each behind its length.
const SHADERS_FILE: &str = "created-shaders.bin";
const SHADERS_TAG: &[u8; 8] = b"VICPSHD1";
/// The keys of the pipelines a draw asked a quad mask variant of, a line each.
const QUADS_FILE: &str = "quad-pipelines.txt";
/// The keys of the pipelines actually drawn in earlier runs, a line each, so
/// the next launch preloads them into RAM during startup (`make::listed`).
const DRAWN_FILE: &str = "drawn-pipelines.txt";

/// The stages a record names, by their number in it.
const STAGES: [&str; 8] = ["vertex", "pixel", "domain", "hull", "geometry", "compute", "amplification", "mesh"];

/// The input layout's subobject type: the one whose data is pointers.
const INPUT_LAYOUT: u32 = 12;

/// One creation, taken down while the title's description is read.
pub(crate) struct Record {
    /// Per shader: its stage's number, then its container hash.
    shaders: Vec<u8>,
    count: u8,
    /// The subobjects of a stream, each as its type, its length and its
    /// data; `None` for a description that is no stream.
    state: Option<Vec<u8>>,
}

impl Record {
    pub(crate) fn new(stream: bool) -> Record {
        Record { shaders: Vec::new(), count: 0, state: stream.then(Vec::new) }
    }

    pub(crate) fn shader(&mut self, s: &Shader) {
        let (Some(stage), Ok(hash)) = (STAGES.iter().position(|&n| n == s.stage), u64::from_str_radix(&s.hash, 16))
        else {
            return;
        };
        self.shaders.push(stage as u8);
        self.shaders.extend_from_slice(&hash.to_le_bytes());
        self.count += 1;
    }

    /// Takes down a subobject the graphics state read.
    ///
    /// # Safety
    /// `at` points at a whole subobject of type `kind`, `size` bytes long.
    pub(crate) unsafe fn subobject(&mut self, kind: u32, at: *const u8, size: usize) {
        let Some(state) = &mut self.state else { return };
        let mut data = Vec::new();
        if kind == INPUT_LAYOUT {
            // SAFETY: an input layout's description lies at +8; its
            // elements and their names are the title's, alive for the call.
            unsafe {
                let layout = at.add(8).cast::<D3D12_INPUT_LAYOUT_DESC>().read_unaligned();
                if layout.pInputElementDescs.is_null() {
                    return;
                }
                let elements = std::slice::from_raw_parts(layout.pInputElementDescs, layout.NumElements as usize);
                data.extend_from_slice(&layout.NumElements.to_le_bytes());
                for e in elements {
                    let name = CStr::from_ptr(e.SemanticName.0.cast()).to_bytes();
                    data.extend_from_slice(&(name.len() as u32).to_le_bytes());
                    data.extend_from_slice(name);
                    for field in [
                        e.SemanticIndex,
                        e.Format.0 as u32,
                        e.InputSlot,
                        e.AlignedByteOffset,
                        e.InputSlotClass.0 as u32,
                        e.InstanceDataStepRate,
                    ] {
                        data.extend_from_slice(&field.to_le_bytes());
                    }
                }
            }
        } else {
            // SAFETY: the caller's subobject; its data begins at +4.
            data.extend_from_slice(unsafe { std::slice::from_raw_parts(at.add(4), size.saturating_sub(4)) });
        }
        state.extend_from_slice(&kind.to_le_bytes());
        state.extend_from_slice(&(data.len() as u32).to_le_bytes());
        state.extend_from_slice(&data);
    }

    fn body(&self) -> Vec<u8> {
        let mut body = vec![self.count];
        body.extend_from_slice(&self.shaders);
        body.push(u8::from(self.state.is_some()));
        body.extend_from_slice(self.state.as_deref().unwrap_or_default());
        body
    }
}

/// This run's creations: their keys and their shaders' hashes, and what
/// of them is not looked up in the files yet (records by key, containers
/// by hash); and the pipelines a draw asked a quad mask variant of.
#[derive(Default)]
struct Noted {
    keys: HashSet<String>,
    fresh: Vec<(String, Vec<u8>)>,
    shaders: HashSet<String>,
    fresh_shaders: Vec<(String, Vec<u8>)>,
    quads: HashSet<String>,
    fresh_quads: Vec<String>,
    drawn: HashSet<String>,
    fresh_drawn: Vec<String>,
}

static NOTED: Mutex<Option<Noted>> = Mutex::new(None);

/// The title created the pipeline with `key`, described by `record`, of
/// `shaders`: put aside for the next save, with the containers of its
/// shaders, if this run has not seen the key. Nothing is kept without a
/// cache folder.
pub(crate) fn note(key: &str, record: &Record, shaders: &[Arc<Shader>]) {
    if super::blobs::dir().is_none() {
        return;
    }
    let mut noted = NOTED.lock().unwrap_or_else(|e| e.into_inner());
    let noted = noted.get_or_insert_with(Noted::default);
    if noted.keys.insert(key.to_owned()) {
        noted.fresh.push((key.to_owned(), record.body()));
        for s in shaders {
            if noted.shaders.insert(s.hash.clone()) {
                noted.fresh_shaders.push((s.hash.clone(), s.container.clone()));
            }
        }
    }
}

/// A draw asked for the quad mask variant of the pipeline with `key`.
pub(crate) fn note_quad(key: &str) {
    if super::blobs::dir().is_none() {
        return;
    }
    let mut noted = NOTED.lock().unwrap_or_else(|e| e.into_inner());
    let noted = noted.get_or_insert_with(Noted::default);
    if noted.quads.insert(key.to_owned()) {
        noted.fresh_quads.push(key.to_owned());
    }
}

/// A draw actually bound the graphics pipeline with `key`, so future runs
/// preload its host PSO into RAM during startup.
pub(crate) fn note_drawn(key: &str) {
    if super::blobs::dir().is_none() {
        return;
    }
    let mut noted = NOTED.lock().unwrap_or_else(|e| e.into_inner());
    let noted = noted.get_or_insert_with(Noted::default);
    if noted.drawn.insert(key.to_owned()) {
        noted.fresh_drawn.push(key.to_owned());
    }
}

/// Whether anything waits for a save.
pub(crate) fn waiting() -> bool {
    NOTED
        .lock()
        .unwrap_or_else(|e| e.into_inner())
        .as_ref()
        .is_some_and(|n| {
            !n.fresh.is_empty()
                || !n.fresh_shaders.is_empty()
                || !n.fresh_quads.is_empty()
                || !n.fresh_drawn.is_empty()
        })
}

/// The files as the saves of this run know them: the keys of the list's
/// records, the hashes of the stored containers, each file's length up to
/// its last whole record, and the pipelines with a quad mask variant.
struct Disk {
    keys: HashSet<String>,
    whole: u64,
    shaders: HashSet<String>,
    shaders_whole: u64,
    quads: HashSet<String>,
    drawn: HashSet<String>,
}

static DISK: Mutex<Option<Disk>> = Mutex::new(None);

/// Protect the append-only records from another process's offline preparation.
pub(super) fn lock_creations(dir: &Path) -> std::io::Result<std::fs::File> {
    use std::os::windows::fs::OpenOptionsExt;
    std::fs::OpenOptions::new().create(true).truncate(false).write(true).share_mode(0)
        .open(dir.join("created.lock"))
}

/// Writes `bodies`, each behind its length, at `whole` of the file at
/// `path` (behind `tag` in a new file); the file's length then.
fn append(path: &Path, whole: u64, tag: &[u8; 8], bodies: &[(String, Vec<u8>)]) -> std::io::Result<u64> {
    let mut out = Vec::new();
    if whole == 0 {
        out.extend_from_slice(tag);
    }
    for (_, body) in bodies {
        out.extend_from_slice(&(body.len() as u32).to_le_bytes());
        out.extend_from_slice(body);
    }
    let mut file = std::fs::OpenOptions::new().create(true).truncate(false).write(true).open(path)?;
    file.set_len(whole)?;
    file.seek(SeekFrom::End(0))?;
    file.write_all(&out)?;
    file.sync_data()?;
    Ok(whole + out.len() as u64)
}

/// Appends what was put aside and the files lack: the containers first,
/// so that the list names no shader the store has not. How many creations
/// it wrote and how many the list holds then; `None` with no cache folder
/// or nothing put aside. What a failed write leaves unwritten is put aside
/// again.
pub(crate) fn save() -> Option<std::io::Result<(usize, usize)>> {
    let dir = super::blobs::dir()?;
    if !waiting() {
        return None;
    }
    let _lease = match lock_creations(dir) {
        Ok(lease) => lease,
        Err(e) => return Some(Err(e)),
    };
    // Held over the writes: one save at a time.
    let mut disk = DISK.lock().unwrap_or_else(|e| e.into_inner());
    let (fresh, fresh_shaders, fresh_quads, fresh_drawn) = {
        let mut noted = NOTED.lock().unwrap_or_else(|e| e.into_inner());
        let noted = noted.as_mut()?;
        (
            std::mem::take(&mut noted.fresh),
            std::mem::take(&mut noted.fresh_shaders),
            std::mem::take(&mut noted.fresh_quads),
            std::mem::take(&mut noted.fresh_drawn),
        )
    };
    if fresh.is_empty() && fresh_shaders.is_empty() && fresh_quads.is_empty() && fresh_drawn.is_empty() {
        return None;
    }
    let disk = disk.get_or_insert_with(|| {
        let (records, whole) = parse(&std::fs::read(dir.join(FILE)).unwrap_or_default());
        let (stored, shaders_whole) = parse_index(&std::fs::read(dir.join(SHADERS_FILE)).unwrap_or_default(), |_, _| ());
        Disk {
            keys: records.iter().map(Listed::key).collect(),
            whole,
            shaders: stored.into_keys().collect(),
            shaders_whole,
            quads: quads(),
            drawn: drawn(),
        }
    });
    let new_shaders: Vec<_> = fresh_shaders.into_iter().filter(|(hash, _)| !disk.shaders.contains(hash)).collect();
    let new: Vec<_> = fresh.into_iter().filter(|(key, _)| !disk.keys.contains(key)).collect();
    let new_quads: Vec<_> = fresh_quads.into_iter().filter(|key| !disk.quads.contains(key)).collect();
    let new_drawn: Vec<_> = fresh_drawn.into_iter().filter(|key| !disk.drawn.contains(key)).collect();
    let put_back = |new_shaders, new, new_quads: Vec<String>, new_drawn: Vec<String>| {
        if let Some(noted) = NOTED.lock().unwrap_or_else(|e| e.into_inner()).as_mut() {
            noted.fresh_shaders.extend::<Vec<_>>(new_shaders);
            noted.fresh.extend::<Vec<_>>(new);
            noted.fresh_quads.extend(new_quads);
            noted.fresh_drawn.extend(new_drawn);
        }
    };
    if !new_shaders.is_empty() {
        match append(&dir.join(SHADERS_FILE), disk.shaders_whole, SHADERS_TAG, &new_shaders) {
            Ok(whole) => {
                disk.shaders_whole = whole;
                disk.shaders.extend(new_shaders.into_iter().map(|(hash, _)| hash));
            }
            Err(e) => {
                put_back(new_shaders, new, new_quads, new_drawn);
                return Some(Err(e));
            }
        }
    }
    if !new.is_empty() {
        match append(&dir.join(FILE), disk.whole, TAG, &new) {
            Ok(whole) => disk.whole = whole,
            Err(e) => {
                put_back(Vec::new(), new, new_quads, new_drawn);
                return Some(Err(e));
            }
        }
    }
    let count = new.len();
    disk.keys.extend(new.into_iter().map(|(key, _)| key));
    if !new_quads.is_empty() {
        let written = std::fs::OpenOptions::new().create(true).append(true).open(dir.join(QUADS_FILE)).and_then(|mut file| {
            file.write_all(new_quads.iter().map(|key| format!("{key}\n")).collect::<String>().as_bytes())
        });
        match written {
            Ok(()) => disk.quads.extend(new_quads),
            Err(e) => {
                put_back(Vec::new(), Vec::new(), new_quads, new_drawn);
                return Some(Err(e));
            }
        }
    }
    if !new_drawn.is_empty() {
        let written = std::fs::OpenOptions::new().create(true).append(true).open(dir.join(DRAWN_FILE)).and_then(|mut file| {
            file.write_all(new_drawn.iter().map(|key| format!("{key}\n")).collect::<String>().as_bytes())
        });
        match written {
            Ok(()) => disk.drawn.extend(new_drawn),
            Err(e) => {
                put_back(Vec::new(), Vec::new(), Vec::new(), new_drawn);
                return Some(Err(e));
            }
        }
    }
    Some(Ok((count, disk.keys.len())))
}

// Keep the full digest for the shared registry. The on-disk list uses
// only its first 16 hex digits. Resolve each container on first use.
pub(super) enum StoredShader {
    Bytes(blake3::Hash, Vec<u8>),
    Shared(Arc<Shader>),
}

impl StoredShader {
    pub(super) fn resolve(&mut self, stage: &'static str) -> Arc<Shader> {
        match self {
            Self::Shared(shader) => Arc::clone(shader),
            Self::Bytes(hash, bytes) => {
                let shader = super::shared_shader(stage, *hash, std::borrow::Cow::Owned(std::mem::take(bytes)));
                *self = Self::Shared(Arc::clone(&shader));
                shader
            }
        }
    }
}

fn parse_shaders(bytes: &[u8]) -> (HashMap<String, StoredShader>, u64) {
    parse_index(bytes, |hash, data| StoredShader::Bytes(hash, data.to_vec()))
}

/// The stored containers of a file's bytes by their hash as logged, and
/// the length up to the last whole one. Parallelizes blake3 hashing across
/// up to 8 threads for large shader stores (`larpcity/larp#4038`).
/// Index-only callers can discard the payload without copying it.
fn parse_index<T>(bytes: &[u8], keep: impl Fn(blake3::Hash, &[u8]) -> T) -> (HashMap<String, T>, u64) {
    if !bytes.starts_with(SHADERS_TAG) {
        return (HashMap::new(), 0);
    }
    let mut at = Reader(&bytes[SHADERS_TAG.len()..]);
    let mut whole = SHADERS_TAG.len();
    let mut slices: Vec<&[u8]> = Vec::new();
    while let Some(container) = at.u32().and_then(|len| at.bytes(len as usize)) {
        whole += 4 + container.len();
        slices.push(container);
    }
    if slices.is_empty() {
        return (HashMap::new(), whole as u64);
    }
    let max_threads = std::thread::available_parallelism().map_or(1, |n| n.get()).min(8);
    let threads = max_threads.min(slices.len() / 64).max(1);
    let mut stored = HashMap::with_capacity(slices.len());
    if threads <= 1 || bytes.len() < 256 * 1024 {
        for container in slices {
            let hash = blake3::hash(container);
            stored.insert(hash.to_hex()[..16].to_owned(), keep(hash, container));
        }
        return (stored, whole as u64);
    }
    let chunk_size = (slices.len() / (threads * 4)).clamp(16, 256);
    let chunks: Vec<&[&[u8]]> = slices.chunks(chunk_size).collect();
    let next_chunk = std::sync::atomic::AtomicUsize::new(0);
    let results: Vec<Mutex<Option<Vec<blake3::Hash>>>> = (0..chunks.len()).map(|_| Mutex::new(None)).collect();
    std::thread::scope(|s| {
        for _ in 0..threads {
            s.spawn(|| loop {
                let idx = next_chunk.fetch_add(1, std::sync::atomic::Ordering::Relaxed);
                let Some(&chunk) = chunks.get(idx) else { break };
                let mut hashes = Vec::with_capacity(chunk.len());
                for &container in chunk {
                    hashes.push(blake3::hash(container));
                }
                *results[idx].lock().unwrap_or_else(|e| e.into_inner()) = Some(hashes);
            });
        }
    });
    for (chunk, slot) in chunks.into_iter().zip(results) {
        let hashes = slot.into_inner().unwrap_or_else(|e| e.into_inner()).expect("all chunks hashed");
        for (&container, hash) in chunk.iter().zip(hashes) {
            stored.insert(hash.to_hex()[..16].to_owned(), keep(hash, container));
        }
    }
    (stored, whole as u64)
}

/// The container of every shader a listed creation names, by its hash as
/// logged; empty with no cache folder or no file.
pub(super) fn containers() -> HashMap<String, StoredShader> {
    let Some(dir) = super::blobs::dir() else { return HashMap::new() };
    parse_shaders(&std::fs::read(dir.join(SHADERS_FILE)).unwrap_or_default()).0
}

/// The keys of the pipelines a draw of some run asked a quad mask variant
/// of.
pub(crate) fn quads() -> HashSet<String> {
    let Some(dir) = super::blobs::dir() else { return HashSet::new() };
    let listed = std::fs::read_to_string(dir.join(QUADS_FILE)).unwrap_or_default();
    listed.lines().filter(|l| !l.is_empty()).map(str::to_owned).collect()
}

/// The keys of the graphics pipelines actually drawn in earlier runs.
pub(crate) fn drawn() -> HashSet<String> {
    let Some(dir) = super::blobs::dir() else { return HashSet::new() };
    let listed = std::fs::read_to_string(dir.join(DRAWN_FILE)).unwrap_or_default();
    listed.lines().filter(|l| !l.is_empty()).map(str::to_owned).collect()
}

/// One creation read back from the file.
pub(crate) struct Listed {
    /// Stage and container hash, as `Shader` has them.
    pub(crate) shaders: Vec<(&'static str, String)>,
    /// A stream's subobjects, type and data; `None` if it was no stream.
    state: Option<Vec<(u32, Vec<u8>)>>,
}

impl Listed {
    /// The graphics state the title's call made of these subobjects.
    pub(crate) fn graphics(&self) -> Option<Box<GraphicsState>> {
        let mut graphics = Box::new(GraphicsState::default());
        for (kind, data) in self.state.as_ref()? {
            if *kind == INPUT_LAYOUT {
                let Some((names, elements)) = input_layout(data) else { continue };
                let layout =
                    D3D12_INPUT_LAYOUT_DESC { pInputElementDescs: elements.as_ptr(), NumElements: elements.len() as u32 };
                let mut subobject = [0u64; 3];
                subobject[0] = u64::from(*kind);
                // SAFETY: the layout fits at +8 of the 24 bytes; the state
                // copies the elements and their names (`names` and
                // `elements` live until after the call).
                unsafe {
                    subobject.as_mut_ptr().cast::<u8>().add(8).cast::<D3D12_INPUT_LAYOUT_DESC>().write_unaligned(layout);
                    graphics.read(*kind, subobject.as_ptr().cast());
                }
                drop(names);
            } else {
                // The type, then the data as the title had it at +4; the
                // room of the largest subobject, so a short record reads
                // zeros.
                let mut subobject = [0u8; 4 + 336];
                subobject[..4].copy_from_slice(&kind.to_le_bytes());
                let len = data.len().min(336);
                subobject[4..4 + len].copy_from_slice(&data[..len]);
                // SAFETY: a whole subobject of any type the state reads.
                unsafe { graphics.read(*kind, subobject.as_ptr()) };
            }
        }
        Some(graphics)
    }

    /// The key the title pipeline has across runs (`make::key_of`).
    pub(crate) fn key(&self) -> String {
        super::make::key_of(self.shaders.iter().map(|(stage, hash)| (*stage, hash.as_str())), self.graphics().as_deref())
    }
}

/// An input layout's names and elements from a record's data.
fn input_layout(data: &[u8]) -> Option<(Vec<CString>, Vec<D3D12_INPUT_ELEMENT_DESC>)> {
    let mut at = Reader(data);
    let count = at.u32()?;
    let mut names = Vec::new();
    let mut fields = Vec::new();
    for _ in 0..count {
        let len = at.u32()? as usize;
        names.push(CString::new(at.bytes(len)?).ok()?);
        fields.push([at.u32()?, at.u32()?, at.u32()?, at.u32()?, at.u32()?, at.u32()?]);
    }
    let elements = names
        .iter()
        .zip(fields)
        .map(|(name, f)| D3D12_INPUT_ELEMENT_DESC {
            SemanticName: PCSTR(name.as_ptr().cast()),
            SemanticIndex: f[0],
            Format: DXGI_FORMAT(f[1] as i32),
            InputSlot: f[2],
            AlignedByteOffset: f[3],
            InputSlotClass: D3D12_INPUT_CLASSIFICATION(f[4] as i32),
            InstanceDataStepRate: f[5],
        })
        .collect();
    Some((names, elements))
}

struct Reader<'a>(&'a [u8]);

impl<'a> Reader<'a> {
    fn bytes(&mut self, len: usize) -> Option<&'a [u8]> {
        let (taken, rest) = self.0.split_at_checked(len)?;
        self.0 = rest;
        Some(taken)
    }

    fn u8(&mut self) -> Option<u8> {
        self.bytes(1).map(|b| b[0])
    }

    fn u32(&mut self) -> Option<u32> {
        self.bytes(4).and_then(|b| b.try_into().ok()).map(u32::from_le_bytes)
    }

    fn u64(&mut self) -> Option<u64> {
        self.bytes(8).and_then(|b| b.try_into().ok()).map(u64::from_le_bytes)
    }
}

/// One record's body.
fn listed(body: &[u8]) -> Option<Listed> {
    let mut at = Reader(body);
    let mut shaders = Vec::new();
    for _ in 0..at.u8()? {
        let stage = *STAGES.get(usize::from(at.u8()?))?;
        shaders.push((stage, format!("{:016x}", at.u64()?)));
    }
    let state = match at.u8()? {
        0 => None,
        _ => {
            let mut state = Vec::new();
            while !at.0.is_empty() {
                let kind = at.u32()?;
                let len = at.u32()? as usize;
                state.push((kind, at.bytes(len)?.to_vec()));
            }
            Some(state)
        }
    };
    Some(Listed { shaders, state })
}

/// The records of a file's bytes, and the length up to the last whole one
/// (0 for a file of another tag, or none).
fn parse_records<'a>(bytes: &'a [u8]) -> (Vec<(Listed, &'a [u8])>, u64) {
    let mut records = Vec::new();
    if !bytes.starts_with(TAG) {
        return (records, 0);
    }
    let mut at = Reader(&bytes[TAG.len()..]);
    let mut whole = TAG.len();
    while let Some(len) = at.u32() {
        let Some(body) = at.bytes(len as usize) else { break };
        let Some(record) = listed(body) else { break };
        whole += 4 + len as usize;
        records.push((record, body));
    }
    (records, whole as u64)
}

fn parse(bytes: &[u8]) -> (Vec<Listed>, u64) {
    let (records, whole) = parse_records(bytes);
    (records.into_iter().map(|(record, _)| record).collect(), whole)
}

/// Every creation the file holds; empty with no cache
/// folder or no file.
pub(crate) fn list() -> Vec<Listed> {
    let Some(dir) = super::blobs::dir() else { return Vec::new() };
    parse(&std::fs::read(dir.join(FILE)).unwrap_or_default()).0
}

/// Offline preparation must not mistake an unreadable or damaged list for a
/// successful empty replay. Gameplay still accepts a prefix after a killed save.
pub(super) fn offline_list(dir: &Path) -> anyhow::Result<Vec<Listed>> {
    offline_list_if_present(dir)?.ok_or_else(|| anyhow::anyhow!(
        "no recorded pipeline list at {}", dir.join(FILE).display()
    ))
}

pub(super) fn offline_list_if_present(dir: &Path) -> anyhow::Result<Option<Vec<Listed>>> {
    let path = dir.join(FILE);
    let bytes = match std::fs::read(&path) {
        Ok(bytes) => bytes,
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => return Ok(None),
        Err(e) => return Err(e.into()),
    };
    let (list, whole) = parse(&bytes);
    anyhow::ensure!(!list.is_empty() && whole == bytes.len() as u64,
        "recorded pipeline list at {} is empty, invalid or truncated", path.display());
    Ok(Some(list))
}

/// Read-only preflight; actual adoption happens under the preparation lease.
pub(super) fn offline_list_available(dir: &Path) -> anyhow::Result<bool> {
    if offline_list_if_present(dir)?.is_some() {
        offline_containers(dir)?;
        return Ok(true);
    }
    let exe = std::env::current_exe()?;
    let from = exe.parent().ok_or_else(|| anyhow::anyhow!("executable has no parent"))?.join(SHIPPED);
    Ok(offline_list_if_present(&from)?.is_some())
}

pub(super) fn offline_containers(dir: &Path) -> anyhow::Result<HashMap<String, StoredShader>> {
    let path = dir.join(SHADERS_FILE);
    let bytes = match std::fs::read(&path) {
        Ok(bytes) => bytes,
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => return Ok(HashMap::new()),
        Err(e) => return Err(e.into()),
    };
    let (containers, whole) = parse_shaders(&bytes);
    anyhow::ensure!(whole > 0 && whole == bytes.len() as u64,
        "recorded shader store at {} is invalid or truncated", path.display());
    Ok(containers)
}

pub(super) fn offline_keys(dir: &Path, quad: bool) -> anyhow::Result<HashSet<String>> {
    let path = dir.join(if quad { QUADS_FILE } else { DRAWN_FILE });
    let text = match std::fs::read_to_string(&path) {
        Ok(text) => text,
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => return Ok(HashSet::new()),
        Err(e) => return Err(e.into()),
    };
    let mut keys = HashSet::new();
    for key in text.lines().filter(|key| !key.is_empty()) {
        anyhow::ensure!(key.len() == 32 && key.bytes().all(|b| b.is_ascii_hexdigit()),
            "recorded pipeline key at {} is malformed", path.display());
        keys.insert(key.to_owned());
    }
    Ok(keys)
}

#[cfg(test)]
mod offline_tests {
    use super::*;

    #[test]
    fn offline_list_requires_a_complete_actual_record_and_preserves_compute_stage() {
        let dir = std::path::PathBuf::from("target").join(format!("offline-list-test-{}", std::process::id()));
        std::fs::create_dir_all(&dir).unwrap();
        let path = dir.join(FILE);
        {
            let _lease = lock_creations(&dir).unwrap();
            assert!(lock_creations(&dir).is_err(), "preparation must exclude another record writer");
        }
        drop(lock_creations(&dir).unwrap());
        assert!(offline_list_if_present(&dir).unwrap().is_none(), "absence permits shader-only fallback");
        assert!(offline_list(&dir).is_err());
        std::fs::create_dir(&path).unwrap();
        assert!(offline_list_if_present(&dir).is_err(), "unreadable/non-file lists are fatal, not missing");
        std::fs::remove_dir(&path).unwrap();
        std::fs::write(&path, TAG).unwrap();
        assert!(offline_list_if_present(&dir).is_err(), "a corrupt list must not become fallback");
        assert!(offline_list(&dir).is_err());
        let mut body = vec![1, 5]; // One compute stage.
        body.extend_from_slice(&0x0123456789abcdefu64.to_le_bytes());
        body.push(0); // Plain compute description has no graphics state.
        let mut bytes = TAG.to_vec();
        bytes.extend_from_slice(&(body.len() as u32).to_le_bytes());
        bytes.extend_from_slice(&body);
        std::fs::write(&path, &bytes).unwrap();
        let list = offline_list(&dir).unwrap();
        assert_eq!(list[0].shaders, vec![("compute", "0123456789abcdef".to_owned())]);
        assert!(list[0].graphics().is_none());
        bytes.push(1);
        std::fs::write(&path, bytes).unwrap();
        assert!(offline_list(&dir).is_err(), "a truncated suffix must not report a complete replay");
        assert!(offline_containers(&dir).unwrap().is_empty());
        std::fs::write(dir.join(SHADERS_FILE), b"corrupted store").unwrap();
        assert!(offline_containers(&dir).is_err());
        assert!(offline_keys(&dir, true).unwrap().is_empty());
        std::fs::write(dir.join(QUADS_FILE), b"truncated-key").unwrap();
        assert!(offline_keys(&dir, true).is_err());
        std::fs::remove_dir_all(dir).unwrap();
    }
}

/// The folder beside the program a release ships a list of the title's
/// creations in: [`FILE`] and [`QUADS_FILE`] only, hashes and render state,
/// never [`SHADERS_FILE`] (the title's own shaders).
const SHIPPED: &str = "pipelines-list";
/// Byte-for-byte snapshots of the last shipped files the runtime attempted.
const ATTEMPTED_SHIPPED_FILE: &str = "attempted-created-pipelines.bin";
const ATTEMPTED_SHIPPED_QUADS_FILE: &str = "attempted-quad-pipelines.txt";

/// Merge newly shipped pipeline records and quad keys into the cache, keeping
/// learned entries. Record attempted inputs so a failed merge is not prepared
/// before Play on every subsequent launch.
pub(crate) fn adopt_shipped(dir: &Path) -> Vec<&'static str> {
    let Some(from) = std::env::current_exe().ok().and_then(|exe| Some(exe.parent()?.join(SHIPPED))) else {
        return Vec::new();
    };
    adopt_from(dir, &from)
}

fn adopt_from(dir: &Path, from: &Path) -> Vec<&'static str> {
    let shipped_path = from.join(FILE);
    let shipped_bytes = match std::fs::read(&shipped_path) {
        Ok(bytes) => bytes,
        Err(error) if error.kind() == std::io::ErrorKind::NotFound => return Vec::new(),
        Err(error) => {
            tracing::warn!(error = %error, path = %shipped_path.display(), "pipelines: cannot read shipped creations");
            return Vec::new();
        }
    };
    let shipped_quads_path = from.join(QUADS_FILE);
    let shipped_quads = match std::fs::read_to_string(&shipped_quads_path) {
        Ok(quads) => quads,
        Err(error) if error.kind() == std::io::ErrorKind::NotFound => String::new(),
        Err(error) => {
            tracing::warn!(error = %error, path = %shipped_quads_path.display(), "pipelines: cannot read shipped quad keys");
            return Vec::new();
        }
    };
    if let Err(error) = std::fs::create_dir_all(dir) {
        tracing::warn!(error = %error, dir = %dir.display(), "pipelines: cannot create cache for shipped list");
        return Vec::new();
    }

    let mut copied = Vec::new();
    let cached_path = dir.join(FILE);
    let attempted = [
        (ATTEMPTED_SHIPPED_FILE, shipped_bytes.as_slice()),
        (ATTEMPTED_SHIPPED_QUADS_FILE, shipped_quads.as_bytes()),
    ];
    let mut unchanged = true;
    for (name, bytes) in attempted {
        let snapshot_path = dir.join(name);
        match snapshot_matches(&snapshot_path, bytes) {
            Ok(true) => {}
            Ok(false) => unchanged = false,
            Err(error) => {
                tracing::warn!(error = %error, path = %snapshot_path.display(), "pipelines: cannot check attempted shipped file");
                return copied;
            }
        }
    }
    if unchanged {
        return copied;
    }
    for (name, bytes) in attempted {
        let snapshot_path = dir.join(name);
        match snapshot_matches(&snapshot_path, bytes) {
            Ok(true) => {}
            Ok(false) => {
                if let Err(error) = std::fs::write(&snapshot_path, bytes) {
                    tracing::warn!(error = %error, path = %snapshot_path.display(), "pipelines: cannot record attempted shipped file");
                    return copied;
                }
            }
            Err(error) => {
                tracing::warn!(error = %error, path = %snapshot_path.display(), "pipelines: cannot check attempted shipped file");
                return copied;
            }
        }
    }

    let (shipped, shipped_whole) = parse_records(&shipped_bytes);
    if shipped_whole == 0 {
        return copied;
    }
    let cached_bytes = match std::fs::read(&cached_path) {
        Ok(bytes) => bytes,
        Err(error) if error.kind() == std::io::ErrorKind::NotFound => Vec::new(),
        Err(error) => {
            tracing::warn!(error = %error, path = %cached_path.display(), "pipelines: cannot read cached creations");
            return copied;
        }
    };
    if !cached_bytes.is_empty() && !cached_bytes.starts_with(TAG) {
        tracing::warn!(path = %cached_path.display(), "pipelines: cached creations have an unknown format");
        return copied;
    }
    let (cached, whole) = parse_records(&cached_bytes);
    let mut keys: HashSet<String> = cached.iter().map(|(record, _)| record.key()).collect();
    let additions: Vec<(String, Vec<u8>)> = shipped
        .into_iter()
        .filter_map(|(record, body)| {
            let key = record.key();
            keys.insert(key.clone()).then(|| (key, body.to_vec()))
        })
        .collect();
    if !additions.is_empty() {
        if let Err(error) = append(&cached_path, whole, TAG, &additions) {
            tracing::warn!(error = %error, path = %cached_path.display(), "pipelines: cannot merge shipped creations into cache");
            return copied;
        }
        copied.push(FILE);
    }

    let quads_path = dir.join(QUADS_FILE);
    let cached_quads = match std::fs::read_to_string(&quads_path) {
        Ok(quads) => quads,
        Err(error) if error.kind() == std::io::ErrorKind::NotFound => String::new(),
        Err(error) => {
            tracing::warn!(error = %error, path = %quads_path.display(), "pipelines: cannot read cached quad keys");
            return copied;
        }
    };
    let mut quads: HashSet<String> = cached_quads
        .lines()
        .filter(|key| !key.is_empty())
        .map(str::to_owned)
        .collect();
    let new_quads: Vec<String> = shipped_quads
        .lines()
        .filter(|key| !key.is_empty())
        .filter_map(|key| quads.insert(key.to_owned()).then(|| key.to_owned()))
        .collect();
    if !new_quads.is_empty() {
        let separator = if !cached_quads.is_empty() && !cached_quads.ends_with('\n') { "\n" } else { "" };
        let additions = format!("{separator}{}", new_quads.iter().map(|key| format!("{key}\n")).collect::<String>());
        let result = std::fs::OpenOptions::new().create(true).append(true).open(&quads_path).and_then(|mut file| {
            file.write_all(additions.as_bytes())
        });
        if let Err(error) = result {
            tracing::warn!(error = %error, path = %quads_path.display(), "pipelines: cannot merge shipped quad keys into cache");
            return copied;
        }
        copied.push(QUADS_FILE);
    }

    copied
}

fn snapshot_matches(path: &Path, bytes: &[u8]) -> std::io::Result<bool> {
    match std::fs::read(path) {
        Ok(snapshot) => Ok(snapshot == bytes),
        Err(error) if error.kind() == std::io::ErrorKind::NotFound => Ok(false),
        Err(error) => Err(error),
    }
}

/// The container hashes (as logged) the list in `dir` names that its
/// store lacks: those `prepare-shaders` is to find in the game's files.
/// The list beside the program is adopted first ([`adopt_shipped`]).
pub(crate) fn wanted_containers(dir: &Path) -> HashSet<String> {
    adopt_shipped(dir);
    let (records, _) = parse(&std::fs::read(dir.join(FILE)).unwrap_or_default());
    let (stored, _) = parse_index(&std::fs::read(dir.join(SHADERS_FILE)).unwrap_or_default(), |_, _| ());
    records.into_iter().flat_map(|l| l.shaders.into_iter().map(|(_, hash)| hash)).filter(|h| !stored.contains_key(h)).collect()
}

/// Appends `containers` (read from the user's game files) to the store in
/// `dir`, after its last whole one.
pub(crate) fn store_containers(dir: &Path, containers: &[(String, Vec<u8>)]) -> std::io::Result<()> {
    if containers.is_empty() {
        return Ok(());
    }
    let (_, whole) = parse_index(&std::fs::read(dir.join(SHADERS_FILE)).unwrap_or_default(), |_, _| ());
    append(&dir.join(SHADERS_FILE), whole, SHADERS_TAG, containers).map(drop)
}

#[cfg(test)]
mod shipped_tests {
    use super::*;

    #[test]
    fn replay_reuses_the_stored_container_allocation() {
        let data = b"unique replay allocation test";
        let mut file = SHADERS_TAG.to_vec();
        file.extend_from_slice(&(data.len() as u32).to_le_bytes());
        file.extend_from_slice(data);
        let (mut stored, _) = parse_shaders(&file);
        let entry = stored.get_mut(&hash_of(data)).unwrap();
        let StoredShader::Bytes(_, bytes) = entry else { panic!("resolved before use") };
        let original = bytes.as_ptr();
        let first = entry.resolve("pixel");
        assert_eq!(first.container.as_ptr(), original);
        assert_eq!(first.container.as_slice(), data);
        assert!(Arc::ptr_eq(&first, &entry.resolve("pixel")));
        assert!(Arc::ptr_eq(&first, &super::super::shader("pixel", data)));
    }

    #[test]
    fn replay_and_index_agree_on_large_store_with_partial_tail() {
        let mut file = SHADERS_TAG.to_vec();
        for i in 0..256u16 {
            let mut data = vec![0; 2048];
            data[..2].copy_from_slice(&i.to_le_bytes());
            file.extend_from_slice(&(data.len() as u32).to_le_bytes());
            file.extend_from_slice(&data);
        }
        let whole = file.len() as u64;
        file.extend_from_slice(&128u32.to_le_bytes());
        let (stored, offset) = parse_shaders(&file);
        let (index, end) = parse_index(&file, |_, _| ());
        assert_eq!((offset, end), (whole, whole));
        assert_eq!((index.len(), stored.len()), (256, 256));
        for (key, value) in stored {
            let StoredShader::Bytes(hash, data) = value else { panic!("resolved before use") };
            assert_eq!(hash, blake3::hash(&data));
            assert_eq!(key, hash_of(&data));
            assert!(index.contains_key(&key));
        }
    }

    fn hash_of(bytes: &[u8]) -> String {
        blake3::hash(bytes).to_hex()[..16].to_owned()
    }

    #[test]
    fn a_shipped_list_is_adopted_and_its_containers_stored() {
        let root = std::env::temp_dir().join(format!("larp-created-shipped-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&root);
        let (from, dir) = (root.join("ship"), root.join("cache"));
        std::fs::create_dir_all(&from).unwrap();
        let (a, b) = (b"container a".to_vec(), b"container b".to_vec());
        let mut body = vec![2u8];
        for (stage, c) in [(0u8, &a), (1u8, &b)] {
            body.push(stage);
            body.extend_from_slice(&u64::from_str_radix(&hash_of(c), 16).unwrap().to_le_bytes());
        }
        body.push(0);
        let mut file = TAG.to_vec();
        file.extend_from_slice(&(body.len() as u32).to_le_bytes());
        file.extend_from_slice(&body);
        std::fs::write(from.join(FILE), &file).unwrap();
        std::fs::write(from.join(QUADS_FILE), "k\n").unwrap();
        std::fs::write(from.join(SHADERS_FILE), b"never").unwrap();

        assert_eq!(adopt_from(&dir, &from), [FILE, QUADS_FILE]);
        assert!(!dir.join(SHADERS_FILE).exists(), "the title's shaders are never copied");
        assert!(adopt_from(&dir, &from).is_empty(), "a cache with a list keeps its own");

        let (records, _) = parse(&std::fs::read(dir.join(FILE)).unwrap());
        let wanted: HashSet<String> = records.iter().flat_map(|l| l.shaders.iter().map(|(_, h)| h.clone())).collect();
        assert_eq!(wanted, HashSet::from([hash_of(&a), hash_of(&b)]));
        store_containers(&dir, &[(hash_of(&a), a.clone())]).unwrap();
        store_containers(&dir, &[(hash_of(&b), b.clone())]).unwrap();
        let (stored, _) = parse_shaders(&std::fs::read(dir.join(SHADERS_FILE)).unwrap());
        for bytes in [&a, &b] {
            let Some(StoredShader::Bytes(hash, data)) = stored.get(&hash_of(bytes)) else { panic!("missing shader") };
            assert_eq!(data, bytes);
            assert_eq!(*hash, blake3::hash(bytes));
        }
        let _ = std::fs::remove_dir_all(&root);
    }

    #[test]
    fn a_changed_shipped_list_merges_missing_records_and_quad_keys() {
        let root = std::env::temp_dir().join(format!("larp-created-shipped-update-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&root);
        let (from, dir) = (root.join("ship"), root.join("cache"));
        std::fs::create_dir_all(&from).unwrap();
        std::fs::create_dir_all(&dir).unwrap();

        let record = |hash: u64| {
            let mut body = vec![1, 0];
            body.extend_from_slice(&hash.to_le_bytes());
            body.push(0);
            body
        };
        let file = |records: &[Vec<u8>]| {
            let mut bytes = TAG.to_vec();
            for body in records {
                bytes.extend_from_slice(&(body.len() as u32).to_le_bytes());
                bytes.extend_from_slice(body);
            }
            bytes
        };
        let old_shipped = file(&[record(1)]);
        let learned = record(2);
        std::fs::write(from.join(FILE), &old_shipped).unwrap();
        std::fs::write(from.join(QUADS_FILE), "old-quad\n").unwrap();
        std::fs::write(dir.join(FILE), file(&[record(1), learned.clone()])).unwrap();
        std::fs::write(dir.join(QUADS_FILE), "learned-quad\n").unwrap();
        std::fs::write(dir.join(ATTEMPTED_SHIPPED_FILE), &old_shipped).unwrap();
        std::fs::write(dir.join(ATTEMPTED_SHIPPED_QUADS_FILE), b"old-quad\n").unwrap();

        let new_shipped = file(&[record(1), record(3)]);
        std::fs::write(from.join(FILE), &new_shipped).unwrap();
        std::fs::write(from.join(QUADS_FILE), "old-quad\nnew-quad\n").unwrap();
        assert_eq!(adopt_from(&dir, &from), [FILE, QUADS_FILE]);

        let (records, _) = parse(&std::fs::read(dir.join(FILE)).unwrap());
        let hashes: HashSet<String> = records.iter().flat_map(|record| record.shaders.iter().map(|(_, hash)| hash.clone())).collect();
        assert_eq!(hashes, HashSet::from(["0000000000000001".to_owned(), "0000000000000002".to_owned(), "0000000000000003".to_owned()]));
        assert_eq!(std::fs::read_to_string(dir.join(QUADS_FILE)).unwrap(), "learned-quad\nold-quad\nnew-quad\n");
        assert_eq!(std::fs::read(dir.join(ATTEMPTED_SHIPPED_FILE)).unwrap(), new_shipped);
        let _ = std::fs::remove_dir_all(&root);
    }

    #[test]
    fn unknown_cache_format_is_preserved_and_shipped_attempt_is_recorded_once() {
        let root = std::env::temp_dir().join(format!("larp-created-shipped-unknown-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&root);
        let (from, dir) = (root.join("ship"), root.join("cache"));
        std::fs::create_dir_all(&from).unwrap();
        std::fs::create_dir_all(&dir).unwrap();
        let mut shipped = TAG.to_vec();
        shipped.extend_from_slice(&2u32.to_le_bytes());
        shipped.extend_from_slice(&[0, 0]);
        std::fs::write(from.join(FILE), &shipped).unwrap();
        std::fs::write(dir.join(FILE), b"FOREIGN-CACHE").unwrap();

        assert!(adopt_from(&dir, &from).is_empty());
        assert_eq!(std::fs::read(dir.join(FILE)).unwrap(), b"FOREIGN-CACHE");
        assert_eq!(std::fs::read(dir.join(ATTEMPTED_SHIPPED_FILE)).unwrap(), shipped);
        assert!(adopt_from(&dir, &from).is_empty());
        assert_eq!(std::fs::read(dir.join(FILE)).unwrap(), b"FOREIGN-CACHE");
        let _ = std::fs::remove_dir_all(&root);
    }
}
