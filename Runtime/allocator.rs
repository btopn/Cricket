// TinyASR only. Swift, AppKit and UIKit continue to use the system allocator.
extern crate tinyasr;
use std::alloc::{GlobalAlloc, Layout, System};
use std::ptr::null_mut;

#[cfg(not(all(any(target_os = "macos", target_os = "ios"), target_arch = "aarch64")))]
compile_error!("Cricket uses Darwin mmap flags and Apple Silicon page alignment.");

unsafe extern "C" {
    fn mmap(addr: *mut u8, len: usize, prot: i32, flags: i32, fd: i32, off: i64) -> *mut u8;
    fn munmap(addr: *mut u8, len: usize) -> i32;
}
struct Pages;
fn mapped(l: Layout) -> bool {
    l.size() >= 32768 && l.align() <= 16384
}

#[global_allocator]
static ALLOCATOR: Pages = Pages;

// SAFETY: private anonymous pages are zeroed and page aligned. Matching Layout
// determines the deallocation strategy. GlobalAlloc's default realloc copies data.
unsafe impl GlobalAlloc for Pages {
    unsafe fn alloc(&self, l: Layout) -> *mut u8 {
        if !mapped(l) {
            return unsafe { System.alloc(l) };
        }
        let p = unsafe { mmap(null_mut(), l.size(), 3, 0x1002, -1, 0) };
        if p as isize == -1 { null_mut() } else { p }
    }
    unsafe fn alloc_zeroed(&self, l: Layout) -> *mut u8 {
        if mapped(l) {
            unsafe { self.alloc(l) }
        } else {
            unsafe { System.alloc_zeroed(l) }
        }
    }
    unsafe fn dealloc(&self, p: *mut u8, l: Layout) {
        if mapped(l) {
            unsafe {
                munmap(p, l.size());
            }
        } else {
            unsafe { System.dealloc(p, l) }
        }
    }
}
