//! cache-v06: a store of many small entries in two files, `<name>.data`
//! and `<name>.index`, in place of a file per entry.
//!
//! A cache of a file per entry was ~100,000 files (translated shaders and
//! pipeline blobs): every start opened or listed them one by one, NTFS kept
//! each in a record of its own and an antivirus looked at each. Here a start
//! reads one index file.
//!
//! - `<name>.data` is only appended to: each record is a header (a tag, the
//!   key, the length and the first 16 bytes of the payload's blake3) and the
//!   payload. A record read back is checked against its header; one that
//!   does not match is taken as absent.
//! - `<name>.index` is a short header, then fixed records (key, the data
//!   record's offset, the payload's length, flags, and a check of the
//!   record). It is read whole at open; at the first record whose check
//!   fails (a write cut short) the rest is left out.
//! - The data written is made durable before the index records that name
//!   it are appended ([`Pack::flush`]): the index never names bytes a crash
//!   could lose. Data past the last indexed record is cut off at the next
//!   open by the process that writes.
//! - One process writes: it holds `<name>.lock` (an exclusive lock). A
//!   second one (the launcher's preparation while the game runs, a second
//!   game) opens the pack read-only: it reads what was indexed when it
//!   opened, and keeps nothing it makes.
//! - A key written again replaces the earlier record (the later index
//!   record wins); [`Pack::remove`] appends a record that takes a key out.
//!   The bytes of replaced records stay in the data file.

use std::collections::HashMap;
use std::fs::{File, OpenOptions};
use std::io::{self, Seek, SeekFrom, Write};
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicBool, AtomicU64, Ordering::Relaxed};
use std::sync::{Mutex, RwLock};
use std::time::{Duration, Instant};

/// An entry's key: a content hash (32 bytes, or 16 followed by zeros).
pub type Key = [u8; 32];

const DATA_TAG: [u8; 4] = *b"VPK6";
/// Tag, key, payload length (u32), the first 16 bytes of its blake3.
const DATA_HEADER: usize = 4 + 32 + 4 + 16;
const INDEX_MAGIC: [u8; 16] = *b"larp cache-v06\0\x01";
/// Key, data record offset (u64), payload length (u32), flags (u32), and
/// the first 8 bytes of the blake3 of those 48.
const INDEX_RECORD: usize = 32 + 8 + 4 + 4 + 8;
const REMOVED: u32 = 1;

/// When a flush is due ([`Pack::flush_due`]): records waiting, and the longest
/// one waits. A flush is two writes to the disk itself (0.2 s on one SSD),
/// so it is a background thread's, never a put's. A process killed loses
/// at most these, made again by the next run.
const FLUSH_RECORDS: usize = 1024;
const FLUSH_AFTER: Duration = Duration::from_secs(2);
/// An import's: a flush per 64 of 75,919 small blobs took 240 s.
const IMPORT_FLUSH_RECORDS: usize = 4096;

/// A payload this long or longer is refused (its length is a u32).
const MOST: usize = u32::MAX as usize;

/// What a put takes: held for the append alone, never over a disk sync.
struct Writer {
    data: File,
    /// Where the next data record goes.
    end: u64,
    /// Index records whose data is written but not yet durable.
    pending: Vec<[u8; INDEX_RECORD]>,
    last_flush: Instant,
}

/// What a flush takes: held over the syncs, which no put waits for.
struct Flusher {
    /// The data file again (a second handle), to make it durable.
    data: File,
    index: File,
    /// The index's length after the last whole flush: an append cut short
    /// is cut back to it.
    index_len: u64,
}

/// A pack of entries (see the module).
pub struct Pack {
    dir: PathBuf,
    name: String,
    /// The data file opened for reading, if it exists.
    reader: Option<File>,
    /// Key to (data record offset, payload length).
    entries: RwLock<HashMap<Key, (u64, u32)>>,
    /// `None`: opened read-only (another process holds the lock).
    writer: Option<Mutex<Writer>>,
    flusher: Option<Mutex<Flusher>>,
    /// Bytes of the data file no live entry holds (replaced, removed), as
    /// of the open.
    dead_at_open: u64,
    /// Held for the pack's life: the exclusive lock.
    _lock: Option<File>,
    damaged: AtomicU64,
    imported: AtomicBool,
}

/// What [`Pack::get`] found.
#[derive(Debug, PartialEq, Eq)]
pub enum Found {
    Entry(Vec<u8>),
    Absent,
    /// An indexed record that does not read back as written.
    Damaged,
}

impl Pack {
    /// Opens (creating) the pack `name` in `dir`: read-write if this process
    /// takes its lock, read-only if another one holds it.
    pub fn open(dir: &Path, name: &str) -> io::Result<Pack> {
        std::fs::create_dir_all(dir)?;
        let path = |ext: &str| dir.join(format!("{name}.{ext}"));
        let lock = take_lock(&path("lock"))?;
        let writable = lock.is_some();
        let index_bytes = match std::fs::read(path("index")) {
            Ok(bytes) => bytes,
            Err(e) if e.kind() == io::ErrorKind::NotFound => Vec::new(),
            Err(e) => return Err(e),
        };
        let (records, valid_len) = parse_index(&index_bytes);
        let mut entries = HashMap::new();
        let mut data_end = 0u64;
        for r in &records {
            if r.flags & REMOVED != 0 {
                entries.remove(&r.key);
            } else {
                entries.insert(r.key, (r.offset, r.len));
                data_end = data_end.max(r.offset + DATA_HEADER as u64 + u64::from(r.len));
            }
        }
        let live: u64 = entries.values().map(|&(_, len)| DATA_HEADER as u64 + u64::from(len)).sum();
        let (writer, flusher) = if writable {
            let mut index = OpenOptions::new().create(true).truncate(false).read(true).write(true).open(path("index"))?;
            if valid_len < INDEX_MAGIC.len() {
                index.set_len(0)?;
                index.write_all(&INDEX_MAGIC)?;
            } else {
                index.set_len(valid_len as u64)?;
            }
            let index_len = index.seek(SeekFrom::End(0))?;
            let mut data = OpenOptions::new().create(true).truncate(false).read(true).write(true).open(path("data"))?;
            // Bytes past the last indexed record were never made durable
            // with an index record naming them: cut them off.
            if data.metadata()?.len() > data_end {
                data.set_len(data_end)?;
            }
            data.seek(SeekFrom::Start(data_end))?;
            let data_sync = data.try_clone()?;
            (
                Some(Mutex::new(Writer { data, end: data_end, pending: Vec::new(), last_flush: Instant::now() })),
                Some(Mutex::new(Flusher { data: data_sync, index, index_len })),
            )
        } else {
            (None, None)
        };
        let reader = match File::open(path("data")) {
            Ok(f) => Some(f),
            Err(e) if e.kind() == io::ErrorKind::NotFound => None,
            Err(e) => return Err(e),
        };
        let imported = path("imported").is_file();
        Ok(Pack {
            dir: dir.to_path_buf(),
            name: name.to_owned(),
            reader,
            entries: RwLock::new(entries),
            writer,
            flusher,
            dead_at_open: data_end.saturating_sub(live),
            _lock: lock,
            damaged: AtomicU64::new(0),
            imported: AtomicBool::new(imported),
        })
    }

    /// Whether this process writes the pack.
    pub fn writable(&self) -> bool {
        self.writer.is_some()
    }

    /// Entries indexed.
    pub fn len(&self) -> usize {
        self.entries.read().unwrap_or_else(|e| e.into_inner()).len()
    }

    pub fn is_empty(&self) -> bool {
        self.len() == 0
    }

    /// Records found damaged by [`get`](Self::get).
    pub fn damaged(&self) -> u64 {
        self.damaged.load(Relaxed)
    }

    pub fn contains(&self, key: &Key) -> bool {
        self.entries.read().unwrap_or_else(|e| e.into_inner()).contains_key(key)
    }

    /// The entry under `key`, read and checked.
    pub fn get(&self, key: &Key) -> Found {
        let Some(&(offset, len)) = self.entries.read().unwrap_or_else(|e| e.into_inner()).get(key) else {
            return Found::Absent;
        };
        let Some(reader) = &self.reader else { return Found::Absent };
        let mut record = vec![0u8; DATA_HEADER + len as usize];
        if read_at(reader, &mut record, offset).is_err() || !record_matches(&record, key) {
            self.damaged.fetch_add(1, Relaxed);
            return Found::Damaged;
        }
        record.drain(..DATA_HEADER);
        Found::Entry(record)
    }

    /// Keeps `value` under `key` (replacing an earlier entry): appended to
    /// the data file, readable at once, indexed on disk at the next
    /// [`flush`](Self::flush). Never waits for a disk sync, so a title
    /// thread may call it; a thread of the caller's own flushes
    /// ([`flush_due`](Self::flush_due)). `Ok(false)` when the pack is
    /// read-only or the value too long: nothing is kept.
    pub fn put(&self, key: &Key, value: &[u8]) -> io::Result<bool> {
        let Some(writer) = &self.writer else { return Ok(false) };
        if value.len() >= MOST {
            return Ok(false);
        }
        let len = value.len() as u32;
        let mut record = Vec::with_capacity(DATA_HEADER + value.len());
        record.extend_from_slice(&DATA_TAG);
        record.extend_from_slice(key);
        record.extend_from_slice(&len.to_le_bytes());
        record.extend_from_slice(&blake3::hash(value).as_bytes()[..16]);
        record.extend_from_slice(value);
        let mut w = writer.lock().unwrap_or_else(|e| e.into_inner());
        let offset = w.end;
        if let Err(e) = w.data.write_all(&record) {
            // Whatever part was written is cut off at the next open; the
            // next record goes where this one began.
            let _ = w.data.seek(SeekFrom::Start(offset));
            return Err(e);
        }
        w.end += record.len() as u64;
        w.pending.push(index_record(key, offset, len, 0));
        self.entries.write().unwrap_or_else(|e| e.into_inner()).insert(*key, (offset, len));
        Ok(true)
    }

    /// Whether a [`flush`](Self::flush) is due: [`FLUSH_RECORDS`] put since
    /// the last, or any put [`FLUSH_AFTER`] ago.
    pub fn flush_due(&self) -> bool {
        self.writer.as_ref().is_some_and(|writer| {
            let w = writer.lock().unwrap_or_else(|e| e.into_inner());
            w.pending.len() >= FLUSH_RECORDS || (!w.pending.is_empty() && w.last_flush.elapsed() >= FLUSH_AFTER)
        })
    }

    /// Index records waiting for the next flush.
    fn pending(&self) -> usize {
        self.writer.as_ref().map_or(0, |w| w.lock().unwrap_or_else(|e| e.into_inner()).pending.len())
    }

    /// Bytes of the data file no live entry held at the open (replaced or
    /// removed entries: the pack does not shrink).
    pub fn dead_bytes(&self) -> u64 {
        self.dead_at_open
    }

    /// Takes `key` out (a damaged entry, one the host refused).
    pub fn remove(&self, key: &Key) -> io::Result<()> {
        let Some(writer) = &self.writer else { return Ok(()) };
        let mut w = writer.lock().unwrap_or_else(|e| e.into_inner());
        if self.entries.write().unwrap_or_else(|e| e.into_inner()).remove(key).is_some() {
            w.pending.push(index_record(key, 0, 0, REMOVED));
        }
        Ok(())
    }

    /// Makes what was put durable, then indexes it. Puts go on meanwhile:
    /// the syncs hold the flush's lock, not the puts'. On a failure the
    /// records wait for the next flush, and an index append cut short is cut
    /// back.
    pub fn flush(&self) -> io::Result<()> {
        let (Some(writer), Some(flusher)) = (&self.writer, &self.flusher) else { return Ok(()) };
        let mut f = flusher.lock().unwrap_or_else(|e| e.into_inner());
        // The records taken here name data appended before they were: the
        // sync below covers it.
        let pending = {
            let mut w = writer.lock().unwrap_or_else(|e| e.into_inner());
            w.last_flush = Instant::now();
            std::mem::take(&mut w.pending)
        };
        if pending.is_empty() {
            return Ok(());
        }
        let records = pending.concat();
        let done = (|| {
            // The data first: an index record must never name bytes not on disk.
            f.data.sync_data()?;
            f.index.write_all(&records)?;
            f.index.sync_data()
        })();
        match done {
            Ok(()) => {
                f.index_len += records.len() as u64;
                Ok(())
            }
            Err(e) => {
                let back = f.index_len;
                let _ = f.index.set_len(back).and_then(|()| f.index.seek(SeekFrom::Start(back)).map(drop));
                let mut w = writer.lock().unwrap_or_else(|e| e.into_inner());
                w.pending.splice(0..0, pending);
                Err(e)
            }
        }
    }

    /// Whether the loose entries of the store this pack replaced were taken
    /// in ([`import_loose`](Self::import_loose)), in this run or an earlier one.
    pub fn imported(&self) -> bool {
        self.imported.load(Relaxed)
    }

    /// Takes in the loose entries `dir/<2 hex digits>/<the rest>` of the store
    /// this pack replaces, once (a marker file says it was done): `key_of`
    /// names an entry's key from its folder and file name, `payload` turns
    /// its file's bytes into what the pack keeps (`None`: left out). Keys
    /// already in the pack are left as they are. Links and junctions met
    /// below `dir` are not followed. The loose files stay; nothing is
    /// removed.
    pub fn import_loose(
        &self,
        dir: &Path,
        key_of: impl Fn(&str, &str) -> Option<Key>,
        payload: impl Fn(Vec<u8>) -> Option<Vec<u8>>,
    ) -> io::Result<Imported> {
        let mut report = Imported::default();
        if !self.writable() || self.imported() {
            return Ok(report);
        }
        let folders = match std::fs::read_dir(dir) {
            Ok(folders) => folders,
            Err(e) if e.kind() == io::ErrorKind::NotFound => {
                self.mark_imported()?;
                return Ok(report);
            }
            Err(e) => return Err(e),
        };
        for folder in folders.flatten() {
            let Ok(kind) = folder.file_type() else { continue };
            if !kind.is_dir() || kind.is_symlink() {
                continue;
            }
            let Some(prefix) = folder.file_name().to_str().map(str::to_owned) else { continue };
            if prefix.len() != 2 {
                continue;
            }
            let Ok(files) = std::fs::read_dir(folder.path()) else {
                // Not marked done: the next run looks again.
                report.folders_unread += 1;
                continue;
            };
            for file in files.flatten() {
                let Ok(kind) = file.file_type() else { continue };
                if !kind.is_file() || kind.is_symlink() {
                    continue;
                }
                let Some(key) = file.file_name().to_str().and_then(|rest| key_of(&prefix, rest)) else { continue };
                if self.contains(&key) {
                    report.present += 1;
                    continue;
                }
                match std::fs::read(file.path()).ok().and_then(&payload) {
                    Some(value) if self.put(&key, &value)? => {
                        report.taken += 1;
                        report.bytes += value.len() as u64;
                        if self.pending() >= IMPORT_FLUSH_RECORDS {
                            self.flush()?;
                        }
                    }
                    _ => report.left_out += 1,
                }
            }
        }
        self.flush()?;
        if report.folders_unread == 0 {
            self.mark_imported()?;
        }
        Ok(report)
    }

    fn mark_imported(&self) -> io::Result<()> {
        std::fs::write(self.dir.join(format!("{}.imported", self.name)), b"")?;
        self.imported.store(true, Relaxed);
        Ok(())
    }
}

/// What [`Pack::import_loose`] did.
#[derive(Debug, Default, Clone, Copy, PartialEq, Eq)]
pub struct Imported {
    pub taken: u64,
    pub bytes: u64,
    /// Already in the pack.
    pub present: u64,
    /// Unreadable, or refused by `payload`.
    pub left_out: u64,
    /// Folders that could not be listed: the import is not marked done, and
    /// the loose files are still read as they are asked for.
    pub folders_unread: u64,
}

struct IndexRecord {
    key: Key,
    offset: u64,
    len: u32,
    flags: u32,
}

fn index_record(key: &Key, offset: u64, len: u32, flags: u32) -> [u8; INDEX_RECORD] {
    let mut r = [0u8; INDEX_RECORD];
    r[..32].copy_from_slice(key);
    r[32..40].copy_from_slice(&offset.to_le_bytes());
    r[40..44].copy_from_slice(&len.to_le_bytes());
    r[44..48].copy_from_slice(&flags.to_le_bytes());
    let check = blake3::hash(&r[..48]);
    r[48..].copy_from_slice(&check.as_bytes()[..8]);
    r
}

/// The index's records up to the first that does not check, and the length
/// of the file they fill (with its header): 0 without a valid header.
fn parse_index(bytes: &[u8]) -> (Vec<IndexRecord>, usize) {
    if bytes.len() < INDEX_MAGIC.len() || bytes[..INDEX_MAGIC.len()] != INDEX_MAGIC {
        return (Vec::new(), 0);
    }
    let mut records = Vec::new();
    let mut at = INDEX_MAGIC.len();
    while let Some(r) = bytes.get(at..at + INDEX_RECORD) {
        if blake3::hash(&r[..48]).as_bytes()[..8] != r[48..] {
            break;
        }
        records.push(IndexRecord {
            key: field(r, 0),
            offset: u64::from_le_bytes(field(r, 32)),
            len: u32::from_le_bytes(field(r, 40)),
            flags: u32::from_le_bytes(field(r, 44)),
        });
        at += INDEX_RECORD;
    }
    (records, at)
}

/// The `N` bytes of `r` at `at` (within a whole index record).
fn field<const N: usize>(r: &[u8], at: usize) -> [u8; N] {
    let mut out = [0u8; N];
    out.copy_from_slice(&r[at..at + N]);
    out
}

fn record_matches(record: &[u8], key: &Key) -> bool {
    let payload = &record[DATA_HEADER..];
    record[..4] == DATA_TAG
        && record[4..36] == key[..]
        && record[36..40] == (payload.len() as u32).to_le_bytes()
        && record[40..56] == blake3::hash(payload).as_bytes()[..16]
}

/// The pack's lock: its file opened with no sharing, held while the pack
/// is. `None` when another process (or pack) holds it; the system lets it
/// go with its holder, crashed or not.
#[cfg(windows)]
fn take_lock(path: &Path) -> io::Result<Option<File>> {
    use std::os::windows::fs::OpenOptionsExt;
    /// `ERROR_SHARING_VIOLATION`, `ERROR_LOCK_VIOLATION`.
    const HELD: [i32; 2] = [32, 33];
    match OpenOptions::new().create(true).truncate(false).write(true).share_mode(0).open(path) {
        Ok(file) => Ok(Some(file)),
        Err(e) if e.raw_os_error().is_some_and(|code| HELD.contains(&code)) => Ok(None),
        Err(e) => Err(e),
    }
}

/// Elsewhere (only tests and tools run there): no lock, one writer assumed.
#[cfg(not(windows))]
fn take_lock(path: &Path) -> io::Result<Option<File>> {
    OpenOptions::new().create(true).truncate(false).write(true).open(path).map(Some)
}

/// Reads `buf.len()` bytes at `offset` without moving a shared cursor.
fn read_at(file: &File, buf: &mut [u8], offset: u64) -> io::Result<()> {
    #[cfg(windows)]
    {
        use std::os::windows::fs::FileExt;
        let mut done = 0;
        while done < buf.len() {
            let n = file.seek_read(&mut buf[done..], offset + done as u64)?;
            if n == 0 {
                return Err(io::ErrorKind::UnexpectedEof.into());
            }
            done += n;
        }
        Ok(())
    }
    #[cfg(unix)]
    {
        use std::os::unix::fs::FileExt;
        file.read_exact_at(buf, offset)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    struct Dir(PathBuf);
    impl Dir {
        fn new(tag: &str) -> Dir {
            static N: AtomicU64 = AtomicU64::new(0);
            let n = N.fetch_add(1, Relaxed);
            let dir = std::env::temp_dir().join(format!("larp-pack-{tag}-{}-{n}", std::process::id()));
            let _ = std::fs::remove_dir_all(&dir);
            std::fs::create_dir_all(&dir).unwrap();
            Dir(dir)
        }
    }
    impl Drop for Dir {
        fn drop(&mut self) {
            let _ = std::fs::remove_dir_all(&self.0);
        }
    }

    fn key(n: u8) -> Key {
        let mut k = [0u8; 32];
        k[0] = n;
        k[31] = n.wrapping_mul(7);
        k
    }

    #[test]
    fn entries_put_are_read_back_and_kept_across_opens() {
        let d = Dir::new("roundtrip");
        {
            let p = Pack::open(&d.0, "t").unwrap();
            assert!(p.writable());
            assert!(p.put(&key(1), b"one").unwrap());
            assert!(p.put(&key(2), &vec![7u8; 100_000]).unwrap());
            assert_eq!(p.get(&key(1)), Found::Entry(b"one".to_vec()));
            assert_eq!(p.get(&key(3)), Found::Absent);
            p.flush().unwrap();
        }
        let p = Pack::open(&d.0, "t").unwrap();
        assert_eq!(p.len(), 2);
        assert_eq!(p.get(&key(2)), Found::Entry(vec![7u8; 100_000]));
    }

    #[test]
    fn a_key_written_again_or_removed_reads_as_the_last_said() {
        let d = Dir::new("replace");
        {
            let p = Pack::open(&d.0, "t").unwrap();
            p.put(&key(1), b"first").unwrap();
            p.put(&key(1), b"second").unwrap();
            p.put(&key(2), b"gone").unwrap();
            p.remove(&key(2)).unwrap();
            assert_eq!(p.get(&key(1)), Found::Entry(b"second".to_vec()));
            assert_eq!(p.get(&key(2)), Found::Absent);
            p.flush().unwrap();
        }
        let p = Pack::open(&d.0, "t").unwrap();
        assert_eq!(p.get(&key(1)), Found::Entry(b"second".to_vec()));
        assert!(!p.contains(&key(2)));
    }

    #[test]
    fn what_was_never_flushed_is_absent_and_cut_off_at_the_next_open() {
        let d = Dir::new("unflushed");
        {
            let p = Pack::open(&d.0, "t").unwrap();
            p.put(&key(1), b"kept").unwrap();
            p.flush().unwrap();
            p.put(&key(2), b"lost with the process").unwrap();
            // Dropped without a flush: as if the process were killed.
        }
        let data_before = std::fs::metadata(d.0.join("t.data")).unwrap().len();
        let p = Pack::open(&d.0, "t").unwrap();
        assert_eq!(p.get(&key(1)), Found::Entry(b"kept".to_vec()));
        assert_eq!(p.get(&key(2)), Found::Absent);
        let data_after = std::fs::metadata(d.0.join("t.data")).unwrap().len();
        assert!(data_after < data_before, "the unindexed tail is cut off");
        // And the next record goes where it was, readable after reopening.
        p.put(&key(3), b"after").unwrap();
        p.flush().unwrap();
        drop(p);
        let p = Pack::open(&d.0, "t").unwrap();
        assert_eq!(p.get(&key(3)), Found::Entry(b"after".to_vec()));
    }

    #[test]
    fn a_torn_index_record_and_all_after_it_are_left_out() {
        let d = Dir::new("torn");
        {
            let p = Pack::open(&d.0, "t").unwrap();
            p.put(&key(1), b"a").unwrap();
            p.put(&key(2), b"b").unwrap();
            p.flush().unwrap();
        }
        // Cut the last record short, as a crash mid-write would.
        let index = d.0.join("t.index");
        let len = std::fs::metadata(&index).unwrap().len();
        OpenOptions::new().write(true).open(&index).unwrap().set_len(len - 10).unwrap();
        let p = Pack::open(&d.0, "t").unwrap();
        assert_eq!(p.get(&key(1)), Found::Entry(b"a".to_vec()));
        assert_eq!(p.get(&key(2)), Found::Absent);
        assert_eq!(
            std::fs::metadata(&index).unwrap().len(),
            (INDEX_MAGIC.len() + INDEX_RECORD) as u64,
            "the torn record is cut off"
        );
    }

    #[test]
    fn a_damaged_record_reads_as_damaged() {
        let d = Dir::new("damaged");
        {
            let p = Pack::open(&d.0, "t").unwrap();
            p.put(&key(1), b"payload").unwrap();
            p.flush().unwrap();
        }
        let data = d.0.join("t.data");
        let mut bytes = std::fs::read(&data).unwrap();
        *bytes.last_mut().unwrap() ^= 1;
        std::fs::write(&data, bytes).unwrap();
        let p = Pack::open(&d.0, "t").unwrap();
        assert_eq!(p.get(&key(1)), Found::Damaged);
        assert_eq!(p.damaged(), 1);
    }

    #[cfg(windows)]
    #[test]
    fn a_second_open_while_the_first_holds_the_lock_is_read_only() {
        let d = Dir::new("lock");
        let first = Pack::open(&d.0, "t").unwrap();
        first.put(&key(1), b"by the first").unwrap();
        first.flush().unwrap();
        let second = Pack::open(&d.0, "t").unwrap();
        assert!(!second.writable());
        assert_eq!(second.get(&key(1)), Found::Entry(b"by the first".to_vec()));
        assert!(!second.put(&key(2), b"kept by nobody").unwrap());
        drop(first);
        drop(second);
        assert!(Pack::open(&d.0, "t").unwrap().writable(), "the lock goes with its holder");
    }

    /// A real store at full size: `LARP_PACK_REAL=<loose store>` (read only),
    /// taken into a pack in the temporary folder, opened again and read back.
    /// `cargo test -p larp-pipeline -- --ignored --nocapture real_store`.
    #[test]
    #[ignore]
    fn real_store_is_taken_in_opened_and_read_back() {
        let Some(loose) = std::env::var_os("LARP_PACK_REAL").map(PathBuf::from) else { return };
        let d = Dir::new("real");
        let key_of = |prefix: &str, rest: &str| {
            let hex = format!("{prefix}{rest}");
            let mut k = [0u8; 32];
            for (i, pair) in hex.as_bytes().chunks(2).enumerate() {
                *k.get_mut(i)? = u8::from_str_radix(std::str::from_utf8(pair).ok()?, 16).ok()?;
            }
            Some(k)
        };
        let began = Instant::now();
        let p = Pack::open(&d.0, "real").unwrap();
        let r = p.import_loose(&loose, key_of, Some).unwrap();
        let took = began.elapsed();
        println!("import: {} entries, {} MB in {:.1} s ({} left out)", r.taken, r.bytes >> 20, took.as_secs_f64(), r.left_out);
        let keys: Vec<Key> = p.entries.read().unwrap().keys().copied().collect();
        drop(p);
        let began = Instant::now();
        let p = Pack::open(&d.0, "real").unwrap();
        println!("open: {} entries indexed in {:.1} ms", p.len(), began.elapsed().as_secs_f64() * 1e3);
        let began = Instant::now();
        let mut bytes = 0u64;
        for k in &keys {
            match p.get(k) {
                Found::Entry(v) => bytes += v.len() as u64,
                other => panic!("{other:?}"),
            }
        }
        println!("read back: all {} in {:.1} s ({} MB)", keys.len(), began.elapsed().as_secs_f64(), bytes >> 20);
        assert_eq!(keys.len() as u64, r.taken);
    }

    #[test]
    fn a_flush_is_due_after_enough_puts_and_a_put_never_flushes() {
        let d = Dir::new("due");
        let p = Pack::open(&d.0, "t").unwrap();
        assert!(!p.flush_due(), "nothing put");
        let index = d.0.join("t.index");
        let empty = std::fs::metadata(&index).unwrap().len();
        for n in 0..FLUSH_RECORDS {
            let mut k = key(0);
            k[1..9].copy_from_slice(&(n as u64).to_le_bytes());
            p.put(&k, b"v").unwrap();
        }
        assert_eq!(std::fs::metadata(&index).unwrap().len(), empty, "puts index nothing on disk themselves");
        assert!(p.flush_due());
        p.flush().unwrap();
        assert!(!p.flush_due());
        assert_eq!(
            std::fs::metadata(&index).unwrap().len(),
            empty + (FLUSH_RECORDS * INDEX_RECORD) as u64
        );
    }

    #[cfg(windows)]
    #[test]
    fn a_reader_sees_what_was_indexed_at_its_open_while_the_writer_goes_on() {
        let d = Dir::new("reader");
        let writer = Pack::open(&d.0, "t").unwrap();
        writer.put(&key(1), b"before").unwrap();
        writer.flush().unwrap();
        let reader = Pack::open(&d.0, "t").unwrap();
        assert!(!reader.writable());
        writer.put(&key(2), b"after").unwrap();
        writer.flush().unwrap();
        assert_eq!(reader.get(&key(1)), Found::Entry(b"before".to_vec()));
        assert_eq!(reader.get(&key(2)), Found::Absent, "indexed after the reader opened");
        assert_eq!(writer.get(&key(2)), Found::Entry(b"after".to_vec()));
        drop(reader);
        let reader = Pack::open(&d.0, "t").unwrap();
        assert_eq!(reader.get(&key(2)), Found::Entry(b"after".to_vec()));
    }

    #[test]
    fn replaced_records_are_counted_as_dead_bytes() {
        let d = Dir::new("dead");
        {
            let p = Pack::open(&d.0, "t").unwrap();
            p.put(&key(1), &[0u8; 1000]).unwrap();
            p.put(&key(1), &[1u8; 10]).unwrap();
            p.flush().unwrap();
            assert_eq!(p.dead_bytes(), 0, "as of the open");
        }
        let p = Pack::open(&d.0, "t").unwrap();
        assert_eq!(p.dead_bytes(), (DATA_HEADER + 1000) as u64);
    }

    #[test]
    fn loose_entries_are_taken_in_once() {
        let d = Dir::new("import");
        let loose = d.0.join("loose");
        for (name, body) in [("01aa", b"x".as_slice()), ("01bb", b"bad".as_slice()), ("02cc", b"y".as_slice())] {
            let dir = loose.join(&name[..2]);
            std::fs::create_dir_all(&dir).unwrap();
            std::fs::write(dir.join(&name[2..]), body).unwrap();
        }
        let key_of = |prefix: &str, rest: &str| {
            let mut k = [0u8; 32];
            k[0] = u8::from_str_radix(prefix, 16).ok()?;
            k[1] = u8::from_str_radix(rest, 16).ok()?;
            Some(k)
        };
        let payload = |bytes: Vec<u8>| (bytes != b"bad").then(|| [b"v:".as_slice(), &bytes].concat());
        let p = Pack::open(&d.0.join("pack"), "t").unwrap();
        let report = p.import_loose(&loose, key_of, payload).unwrap();
        assert_eq!((report.taken, report.left_out), (2, 1));
        assert!(p.imported());
        assert_eq!(p.get(&key_of("01", "aa").unwrap()), Found::Entry(b"v:x".to_vec()));
        drop(p);
        // Once: the marker stays, the loose files too.
        let p = Pack::open(&d.0.join("pack"), "t").unwrap();
        assert!(p.imported());
        assert_eq!(p.import_loose(&loose, key_of, payload).unwrap(), Imported::default());
        assert!(loose.join("01").join("aa").is_file());
    }
}
