#!/usr/bin/env python3
"""replay.py TRACE BEFORE DB OUT SEED: what the disk could hold after a power cut.

TRACE is strace's list of a server's calls on the folder DB, BEFORE a copy of that folder from when the list began. The
cut is at a random place in the list. What was synced by then is there. Of all other writes a random part is, down to
single sectors, and of all new, renamed or removed names those up to a random one in each folder. This is less than
file systems like ext4 promise. OUT gets the folder. Prints the time of the cut and what became of the writes.
"""
import os, pickle, random, re, shutil, sys

SECTOR = 512


class File:
    def __init__(self, source=None):
        self.source, self.ops, self.syncs = source, [], []


class Handle:
    def __init__(self, what, is_append):
        self.what, self.is_append, self.place = what, is_append, 0


def calls(trace):
    """Each call as its first and last line, when it began, name, arguments and result, in the order they ended."""
    waiting = {}
    for number, line in enumerate(open(trace, encoding='latin-1')):
        who, time, rest = line.rstrip('\n').split(None, 2)
        if rest.startswith(('+++', '---')):
            continue
        if m := re.match(r'<\.\.\. \w+ resumed>(.*)', rest):
            if who not in waiting:
                continue
            first, time, begun = waiting.pop(who)
            rest = begun + m[1]
        elif rest.startswith('close(') and rest.endswith('<unfinished ...>'):
            # Another thread may get the number again before this one goes on.
            yield number, number, float(time), 'close', rest[6:].split(' ')[0].rstrip(')'), 0
            continue
        elif rest.endswith('<unfinished ...>'):
            waiting[who] = (number, time, rest.removesuffix('<unfinished ...>'))
            continue
        else:
            first = number
        if m := re.match(r'(\w+)\((.*)\)\s+= (-?\d+)', rest):
            yield first, number, float(time), m[1], m[2], int(m[3])
    # Those that never came back may have done their work all the same.
    for first, time, rest in waiting.values():
        name, args = rest.split('(', 1)
        if name.startswith(('pwrite', 'write')):
            yield first, 1 << 60, float(time), name, args, None


def text(s):
    return bytes.fromhex(s.replace('\\x', ''))


def parse(trace, before, db):
    names, folders = {}, {db}
    for folder, below, files in os.walk(before):
        at = db + folder[len(before):]
        folders.update(f'{at}/{b}' for b in below)
        names.update({f'{at}/{f}': File(f'{folder}/{f}') for f in files})
    start = dict(names), set(folders)
    handles, changes, syncs = {}, [], {}

    def moved(kind, *what):
        changes.append((first, last, kind, *what))

    for first, last, time, name, args, result in calls(trace):
        if result is not None and result < 0:
            continue
        paths = [text(p).decode() for p in re.findall(r'"((?:\\x[0-9a-f]{2})*)"', args)] if name not in ('write', 'pwrite64', 'writev', 'pwritev') else []
        numbers = args.strip().split(', ')
        handle = handles.get(int(numbers[0])) if numbers[0].isdigit() else None
        ours = [p for p in paths if p == db or p.startswith(db + '/')]
        if name in ('openat', 'open', 'creat'):
            handles.pop(result, None)
            if not ours:
                continue
            path = ours[0].rstrip('/')
            if path in folders:
                handles[result] = Handle(path, False)
                continue
            if path not in names:
                assert 'O_CREAT' in args, args
                names[path] = File()
                moved('add', path, names[path])
            if 'O_TRUNC' in args:
                names[path].ops.append((first, last, 'size', 0))
            handles[result] = Handle(names[path], 'O_APPEND' in args)
        elif name == 'close':
            handles.pop(int(numbers[0]), None)
        elif name == 'fcntl' and 'F_DUPFD' in args or name in ('dup', 'dup2', 'dup3'):
            handles.pop(result, None)
            if handle:
                handles[result] = handle
        elif name in ('fsync', 'fdatasync') and handle:
            (syncs.setdefault(handle.what, []) if isinstance(handle.what, str) else handle.what.syncs).append((first, last))
        elif name in ('write', 'pwrite64', 'writev', 'pwritev') and handle:
            data = b''.join(text(p) for p in re.findall(r'"((?:\\x[0-9a-f]{2})*)"', args))
            assert result is None or len(data) >= result, 'strace has cut a write short'
            data = data[:result]
            place = int(numbers[-1]) if name.startswith('p') else -1 if handle.is_append else handle.place
            if not name.startswith('p'):
                handle.place += len(data)
            handle.what.ops.append((first, last, place, data))
        elif name == 'lseek' and handle:
            handle.place = result
        elif name == 'ftruncate' and handle:
            handle.what.ops.append((first, last, 'size', int(numbers[1])))
        elif name.startswith('mkdir') and ours:
            folders.add(ours[0])
            moved('folder', ours[0])
        elif name.startswith('rename') and ours:
            old, new = ours
            assert old not in folders or new not in folders
            if old in folders:
                folders.difference_update(was := {f for f in folders if (f + '/').startswith(old + '/')})
                folders.update(new + f[len(old):] for f in was)
                for path in [p for p in names if p.startswith(old + '/')]:
                    names[new + path[len(old):]] = names.pop(path)
            else:
                names[new] = names.pop(old)
            moved('rename', old, new)
        elif name.startswith(('unlink', 'rmdir')) and ours:
            names.pop(ours[0], None)
            folders.discard(ours[0])
            moved('remove', ours[0])
        else:
            assert not (handle and name not in ('lseek',)) and not ours, f'{name}({args[:200]}'
    return start, changes, syncs, [line.split(None, 2)[1] for line in open(trace, encoding='latin-1')]


def is_safe(op, syncs, cut):
    return any(op[1] < first and last <= cut for first, last in syncs)


def main():
    trace, before, db, out, seed = sys.argv[1:]
    if not os.path.exists(trace + '.parsed'):
        with open(trace + '.parsed', 'wb') as f:
            sys.setrecursionlimit(10000)
            pickle.dump(parse(trace, before, db), f)
    with open(trace + '.parsed', 'rb') as f:
        (names, folders), changes, syncs, times = pickle.load(f)
    count = len(times)
    r = random.Random(int(seed))
    cut = r.randrange(count // 50, count)
    # At times all or nothing of the rest is there.
    part = r.choice([0, 1, r.random(), r.random()])
    tally = {'safe': 0, 'there': 0, 'torn': 0, 'lost': 0}
    pending = {}
    for change in changes:
        if change[0] <= cut and not is_safe(change, syncs.get(os.path.dirname(change[-1] if change[2] == 'rename' else change[3]), []), cut):
            pending.setdefault(os.path.dirname(change[3]), []).append(change)
    lost = set()
    for list_ in pending.values():
        kept = {0: 0, 1: len(list_)}.get(part, r.randint(0, len(list_)))
        lost.update(map(id, list_[kept:]))
    for change in changes:
        if change[0] > cut or id(change) in lost:
            continue
        kind, path = change[2], change[3]
        if kind == 'add':
            names[path] = change[4]
        elif kind == 'folder':
            folders.add(path)
        elif kind == 'remove':
            names.pop(path, None)
            folders.discard(path)
        elif path in folders:
            new = change[4]
            was = {f for f in folders if (f + '/').startswith(path + '/')}
            folders = folders - was | {new + f[len(path):] for f in was}
            names = {new + p[len(path):] if p.startswith(path + '/') else p: f for p, f in names.items()}
        elif path in names:
            names[change[4]] = names.pop(path)
    shutil.rmtree(out, ignore_errors=True)
    os.makedirs(out)
    os.chmod(out, 0o700)
    for folder in sorted(folders):
        if os.path.isdir(os.path.dirname(out + folder[len(db):])):
            os.makedirs(out + folder[len(db):], exist_ok=True)
    for path, file in names.items():
        to = out + path[len(db):]
        if not os.path.isdir(os.path.dirname(to)):
            continue
        data = bytearray(open(file.source, 'rb').read() if file.source else b'')
        for op in file.ops:
            if op[0] > cut:
                continue
            pieces = None
            if is_safe(op, file.syncs, cut):
                tally['safe'] += 1
            elif part == 1 and op[1] <= cut:
                tally['there'] += 1
            elif part == 0 or r.random() > part:
                tally['lost'] += 1
                continue
            elif op[2] != 'size' and r.random() < 0.5:
                tally['torn'] += 1
                pieces = r.random()
            else:
                tally['there'] += 1
            if op[2] == 'size':
                del data[op[3]:]
                data.extend(bytes(op[3] - len(data)))
                continue
            place = len(data) if op[2] < 0 else op[2]
            data.extend(bytes(max(0, place + len(op[3]) - len(data))))
            if pieces is None:
                data[place:place + len(op[3])] = op[3]
                continue
            at = place
            while at < place + len(op[3]):
                end = min((at // SECTOR + 1) * SECTOR, place + len(op[3]))
                if r.random() < pieces:
                    data[at:end] = op[3][at - place:end - place]
                at = end
        with open(to, 'wb') as f:
            f.write(data)
        os.chmod(to, 0o600)
    print(times[cut], f"line {cut} of {count},", ', '.join(f'{n} {k}' for k, n in tally.items()), f', {len(lost)} names lost', sep=' ')


main()
