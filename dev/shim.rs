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
}
#[derive(Debug, Default)]
pub struct RwLock<T>(std::sync::RwLock<T>);
impl<T> RwLock<T> {
    pub const fn new(v: T) -> Self { RwLock(std::sync::RwLock::new(v)) }
    pub fn read(&self) -> std::sync::RwLockReadGuard<'_, T> { self.0.read().unwrap() }
    pub fn write(&self) -> std::sync::RwLockWriteGuard<'_, T> { self.0.write().unwrap() }
    pub fn try_read(&self) -> Result<std::sync::RwLockReadGuard<'_, T>, ()> { self.0.try_read().map_err(|_| ()) }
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
