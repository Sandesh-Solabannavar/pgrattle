#!/usr/bin/env python3
"""checked.py: builds the server with rustc so that it reports what native Rattle takes on trust: a cast that loses
something, or a sum that is too large. Run dev/rustcheck.sh first. The program goes to run/pgrattle-checked,
and writes `LOSSY file:line value` or a panic to its log."""
import json, os, re, shutil, subprocess, sys
here = os.path.dirname(os.path.abspath(__file__))
source, out = f'{here}/../run/rustcheck', f'{here}/../run/checked'
shutil.rmtree(f'{out}/src', ignore_errors=True)
shutil.copytree(f'{source}/src', f'{out}/src')
shutil.copy(f'{source}/Cargo.toml', out)
lints = ['possible_truncation', 'sign_loss', 'possible_wrap', 'precision_loss'][:3]
flags = [f for l in lints for f in ('-W', f'clippy::cast_{l}')]
run = subprocess.run(['cargo', 'clippy', '--message-format=json', '--', '-A', 'clippy::all'] + flags, cwd=out, capture_output=True, text=True)
spans = {}
for line in run.stdout.splitlines():
    m = json.loads(line)
    if m.get('reason') != 'compiler-message' or not (m['message'].get('code') or {}).get('code', '').startswith('clippy::cast_'):
        continue
    for s in m['message']['spans']:
        if s['is_primary'] and not s['expansion']:
            spans.setdefault(s['file_name'], {})[(s['byte_start'], s['byte_end'])] = s['line_start']
print(sum(map(len, spans.values())), 'casts')
is_const = lambda before: before[:before.rfind(b'fn ')].rstrip().endswith(b'const')  # What reports can't be called there.
skip = set(tuple(l.split(':')) for l in os.environ.get('SKIP', '').split())
for name, all in spans.items():
    data = open(f'{out}/{name}', 'rb').read()

    for (a, b), line in list(all.items()):
        text = data[a:b]
        # Some spans have the brackets around the cast.
        while text.startswith(b'(') and text.endswith(b')') and text[text.rfind(b' as '):].count(b')') > text[text.rfind(b' as '):].count(b'('):
            all.pop((a, b))
            a, b, text = a + 1, b - 1, text[1:-1]
            all[(a, b)] = line
        i = text.rfind(b' as ')
        if (os.path.basename(name), str(line)) in skip or name.endswith('shim.rs') or re.match(rb'[A-Z_]+ as ', text) or is_const(data[:a]):
            continue
        spans[name][(a, b)] = (line, a + i, text[i + 4:])
    # `x as T` becomes `fit::<_, T>(x, line, file)`.
    out_bytes, edits = data, []
    for (a, b), found in all.items():
        if isinstance(found, tuple):
            _, at_as, ty = found
            edits += [(a, 1, -b, a, b'(crate::shim::fit::<_, ' + ty.strip() + b'>('), (at_as, 0, -a, b, b', line!(), file!()))')]
    pieces, last = [], 0
    for (at, _, _, to, new) in sorted(edits, key=lambda e: (e[0], e[1], e[2])):
        pieces += [data[last:at], new]
        last = max(at, to) if new.startswith(b', line') else at
    pieces.append(data[last:])
    open(f'{out}/{name}', 'wb').write(b''.join(pieces))
open(f'{out}/src/shim.rs', 'a').write('''
/// A cast that says so when it loses something.
#[track_caller]
pub fn fit<A: Wide, B: Wide>(a: A, line: u32, file: &str) -> B {
    let b = B::cast(a.wide(), a.real());
    if a.real().is_none() && b.wide() != a.wide() {
        static SEEN: std::sync::Mutex<std::collections::BTreeSet<(String, u32)>> = std::sync::Mutex::new(std::collections::BTreeSet::new());
        if SEEN.lock().unwrap().insert((file.to_string(), line)) {
            eprintln!("LOSSY {file}:{line} {}", a.wide());
        }
    }
    if let Some(x) = a.real() {
        if (b.wide() as f64) != x.trunc() {
            eprintln!("LOSSY {file}:{line} {x}");
        }
    }
    b
}
pub trait Wide: Copy {
    fn wide(self) -> i128;
    fn real(self) -> Option<f64> { None }
    fn cast(n: i128, x: Option<f64>) -> Self;
}
macro_rules! wide { ($($t:ty)*) => { $(impl Wide for $t {
    fn wide(self) -> i128 { self as i128 }
    fn cast(n: i128, x: Option<f64>) -> $t { match x { Some(x) => x as $t, None => n as $t } }
})* } }
wide!(i8 i16 i32 i64 i128 isize u8 u16 u32 u64 u128 usize);
impl Wide for f64 {
    fn wide(self) -> i128 { self as i128 }
    fn real(self) -> Option<f64> { Some(self) }
    fn cast(n: i128, x: Option<f64>) -> f64 { x.unwrap_or(n as f64) }
}
impl Wide for f32 {
    fn wide(self) -> i128 { self as i128 }
    fn real(self) -> Option<f64> { Some(self as f64) }
    fn cast(n: i128, x: Option<f64>) -> f32 { x.unwrap_or(n as f64) as f32 }
}
impl Wide for char {
    fn wide(self) -> i128 { self as u32 as i128 }
    fn cast(n: i128, _: Option<f64>) -> char { char::from_u32(n as u32).unwrap_or('?') }
}
''')
toml = open(f'{out}/Cargo.toml').read()
if 'profile.checked' not in toml:
    open(f'{out}/Cargo.toml', 'a').write('\n[profile.checked]\ninherits = "release"\nopt-level = 1\noverflow-checks = true\ndebug-assertions = true\nlto = false\ncodegen-units = 16\npanic = "unwind"\n')
run = subprocess.run(['cargo', 'build', '--profile', 'checked', '--message-format=short', '--target', 'x86_64-unknown-linux-gnu'], cwd=out,
    env={**os.environ, 'RUSTFLAGS': '-C target-feature=+crt-static'},  # A static program also runs in the tests' container.
    capture_output=True, text=True)
print('\n'.join(l for l in run.stderr.splitlines() if 'error' in l)[:4000])
program = f'{out}/target/x86_64-unknown-linux-gnu/checked/pgrattle'
if run.returncode == 0:
    shutil.copy(program, f'{here}/../run/pgrattle-checked')
