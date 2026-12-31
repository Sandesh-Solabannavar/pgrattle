//! Stands in for what native Rattle's library does differently, so that rustc can check src/*.rt.
pub use std::sync::{Arc, OnceLock, RwLockReadGuard, RwLockWriteGuard, Weak};
use std::ops::{Add, Div, Mul};
#[derive(Debug, Default)]
pub struct Mutex<T>(std::sync::Mutex<T>);
pub type MutexGuard<'a, T> = std::sync::MutexGuard<'a, T>;
impl<T> Mutex<T> {
    pub const fn new(v: T) -> Self { Mutex(std::sync::Mutex::new(v)) }
    pub fn lock(&self) -> MutexGuard<'_, T> { self.0.lock().unwrap() }
    pub fn try_lock(&self) -> Result<MutexGuard<'_, T>, ()> { self.0.try_lock().map_err(|_| ()) }
    pub fn get_mut(&mut self) -> &mut T { self.0.get_mut().unwrap() }
}
#[derive(Debug, Default)]
pub struct RwLock<T>(std::sync::RwLock<T>);
impl<T> RwLock<T> {
    pub const fn new(v: T) -> Self { RwLock(std::sync::RwLock::new(v)) }
    pub fn read(&self) -> std::sync::RwLockReadGuard<'_, T> { self.0.read().unwrap() }
    pub fn write(&self) -> std::sync::RwLockWriteGuard<'_, T> { self.0.write().unwrap() }
    pub fn try_read(&self) -> Result<std::sync::RwLockReadGuard<'_, T>, ()> { self.0.try_read().map_err(|_| ()) }
    pub fn get_mut(&mut self) -> &mut T { self.0.get_mut().unwrap() }
    pub fn try_write(&self) -> Result<std::sync::RwLockWriteGuard<'_, T>, ()> { self.0.try_write().map_err(|_| ()) }
}
pub struct Condvar(std::sync::Condvar);
impl Condvar {
    pub const fn new() -> Self { Condvar(std::sync::Condvar::new()) }
    pub fn wait<'a, T>(&self, g: MutexGuard<'a, T>) -> MutexGuard<'a, T> { self.0.wait(g).unwrap() }
    pub fn notify_all(&self) { self.0.notify_all() }
}
#[derive(Clone, Copy)]
pub struct MaybeNan(f64);
impl MaybeNan { pub const fn new(v: f64) -> Self { MaybeNan(v) } pub fn to_bits(self) -> u64 { self.0.to_bits() } }
impl Add for MaybeNan { type Output = Self; fn add(self, o: Self) -> Self { MaybeNan(self.0 + o.0) } }
impl Mul for MaybeNan { type Output = Self; fn mul(self, o: Self) -> Self { MaybeNan(self.0 * o.0) } }
impl Div for MaybeNan { type Output = Self; fn div(self, o: Self) -> Self { MaybeNan(self.0 / o.0) } }
pub trait FloatCast<T> { fn cast(self) -> T; }
impl FloatCast<f32> for f64 { fn cast(self) -> f32 { self as f32 } }
impl FloatCast<i64> for f64 { fn cast(self) -> i64 { self as i64 } }
pub trait Join<T> { fn joined(self) -> T; }
impl<T> Join<T> for std::thread::ScopedJoinHandle<'_, T> { fn joined(self) -> T { self.join().unwrap() } }
pub fn umask(mode: u32) -> isize {
    unsafe extern "C" { fn umask(mode: u32) -> u32; }
    unsafe { umask(mode) as isize }
}
pub fn flock(fd: u32, how: u32) -> isize {
    unsafe extern "C" { fn flock(fd: i32, how: i32) -> i32; }
    unsafe { flock(fd as i32, how as i32) as isize }
}
pub fn poll(asked: &mut [u8], count: u32, ms: u32) -> isize {
    unsafe extern "C" { fn poll(asked: *mut u8, count: u64, ms: i32) -> i32; }
    assert_eq!(asked.len(), count as usize * 8);
    unsafe { poll(asked.as_mut_ptr(), count as u64, ms as i32) as isize }
}
pub fn ioctl_fionread(fd: u32, what: u32, out: &mut [u8]) -> isize {
    unsafe extern "C" { fn ioctl(fd: i32, what: u64, out: *mut u8) -> i32; }
    assert_eq!(out.len(), 4);
    unsafe { ioctl(fd as i32, what as u64, out.as_mut_ptr()) as isize }
}
pub fn set_option(fd: u32, level: u32, name: u32, value: Option<&[u8]>, size: u32) -> isize {
    unsafe extern "C" { fn setsockopt(fd: i32, level: i32, name: i32, value: *const u8, size: u32) -> i32; }
    assert_eq!(value.map_or(0, |v| v.len()), size as usize);
    unsafe { setsockopt(fd as i32, level as i32, name as i32, value.map_or(std::ptr::null(), |v| v.as_ptr()), size) as isize }
}
pub use set_option as setsockopt_keepalive;
pub use set_option as setsockopt_keepidle;
pub use set_option as setsockopt_keepintvl;
pub use set_option as setsockopt_keepcnt;
pub use set_option as setsockopt_user_timeout;
pub fn getsockopt_peercred(fd: u32, level: u32, name: u32, out: &mut [u8], size: &mut [u8]) -> isize {
    unsafe extern "C" { fn getsockopt(fd: i32, level: i32, name: i32, value: *mut u8, size: *mut u8) -> i32; }
    assert_eq!((out.len(), &*size), (128, &128u32.to_ne_bytes()[..]));
    unsafe { getsockopt(fd as i32, level as i32, name as i32, out.as_mut_ptr(), size.as_mut_ptr()) as isize }
}
#[derive(Clone, Copy)]
pub enum Signal { Hangup = 1, Interrupt = 2, Quit = 3, User1 = 10, User2 = 12, Terminate = 15, WindowChange = 28 }
/// Threads that start after `new` leave the signals to `wait`.
pub struct Signals(Vec<Signal>);
unsafe extern "C" {
    fn pthread_sigmask(how: i32, set: *const u64, old: *mut u64) -> i32;
    fn sigwait(set: *const u64, got: *mut i32) -> i32;
}
impl Signals {
    fn set(&self) -> [u64; 16] {
        let mut set = [0; 16];
        self.0.iter().for_each(|s| set[0] |= 1 << (*s as u64 - 1));
        set
    }
    pub fn new(all: &[Signal]) -> std::io::Result<Signals> {
        let new = Signals(all.to_vec());
        unsafe { pthread_sigmask(0, new.set().as_ptr(), std::ptr::null_mut()) };
        Ok(new)
    }
    pub fn wait(&self) -> std::io::Result<Signal> {
        loop {
            let mut got = 0;
            unsafe { sigwait(self.set().as_ptr(), &mut got) };
            if let Some(s) = self.0.iter().find(|s| **s as i32 == got) {
                return Ok(*s);
            }
        }
    }
}

/// Only a hint, which the checker's build does without.
pub fn fadvise64(_fd: u32, _at: usize, _len: usize, _what: u32) -> isize { 0 }
