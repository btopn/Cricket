// Cricket: keep packed immutable quantized weights reclaimable by macOS.
// A private, unlinked file exists only while its mappings are live. Nothing
// from the microphone, context or transcript goes into this file.
use std::sync::atomic::{AtomicUsize, Ordering};
use std::{
    cell::RefCell,
    fs::File,
    io::{Seek, SeekFrom, Write},
    ops::Deref,
    os::{fd::AsRawFd, unix::fs::OpenOptionsExt},
    ptr::NonNull,
    slice,
};

unsafe extern "C" {
    fn mmap(addr: *mut u8, len: usize, prot: i32, flags: i32, fd: i32, off: i64) -> *mut u8;
    fn munmap(addr: *mut u8, len: usize) -> i32;
}

thread_local! {static STORE:RefCell<Option<File>> = const {RefCell::new(None)};}

pub fn during_load<T>(load: impl FnOnce() -> T) -> T {
    static SERIAL: AtomicUsize = AtomicUsize::new(0);
    let name = std::env::temp_dir().join(format!(
        "cricket-{}-{}.weights",
        std::process::id(),
        SERIAL.fetch_add(1, Ordering::Relaxed)
    ));
    let f = File::options()
        .create_new(true)
        .read(true)
        .write(true)
        .mode(0o600)
        .open(&name)
        .ok()
        .and_then(|file| std::fs::remove_file(&name).ok().map(|_| file));
    let previous = STORE.replace(f);
    let result = load();
    STORE.replace(previous);
    result
}

pub struct Weights(Backing);
enum Backing {
    Heap(Vec<u8>),
    Mapped(NonNull<u8>, usize),
}

// SAFETY: each region is read-only, page aligned, never overwritten or truncated,
// and uniquely owned until Drop. Readers borrow a slice tied to &self.
unsafe impl Send for Weights {}
unsafe impl Sync for Weights {}
impl Weights {
    pub fn new(v: Vec<u8>) -> Self {
        if v.len() >= 16384 {
            let map = STORE.with_borrow_mut(|store| {
                let f = store.as_mut()?;
                let end = f.seek(SeekFrom::End(0)).ok()?;
                let offset = end.next_multiple_of(16384);
                f.seek(SeekFrom::Start(offset)).ok()?;
                f.write_all(&v).ok()?;
                // Darwin PROT_READ, MAP_PRIVATE. No other owner of the file.
                let ptr = unsafe {
                    mmap(
                        std::ptr::null_mut(),
                        v.len(),
                        1,
                        2,
                        f.as_raw_fd(),
                        offset as i64,
                    )
                };
                if ptr as isize == -1 {
                    return None;
                }
                Some(Backing::Mapped(NonNull::new(ptr)?, v.len()))
            });
            if let Some(region) = map {
                return Self(region);
            }
        }
        Self(Backing::Heap(v))
    }
}
impl Deref for Weights {
    type Target = [u8];
    fn deref(&self) -> &[u8] {
        match &self.0 {
            Backing::Heap(v) => v,
            Backing::Mapped(ptr, len) => unsafe { slice::from_raw_parts(ptr.as_ptr(), *len) },
        }
    }
}
impl Drop for Weights {
    fn drop(&mut self) {
        if let Backing::Mapped(ptr, len) = self.0 {
            unsafe {
                munmap(ptr.as_ptr(), len);
            }
        }
    }
}
