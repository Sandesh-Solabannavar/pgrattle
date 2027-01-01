"""regress.py [-v] TEST...: how many statements of PostgreSQL's regression tests gave the expected output.

regress.sh and contrib.sh use it. A test of an extension is EXTENSION/TEST.
The output has the input in it, which splits both outputs into statements. A statement counts if all that comes after it is
the same, apart from the lines `LINE n:` and the `^` below them, which show an error's position."""
import re, sys, glob, os
SOURCE = 'run/deps/postgres'

def paths(test):
    """Its SQL, its expected output, and what came out here, each without the ending."""
    ext, _, t = test.rpartition('/')
    r = 'run/deps/pgvector/test' if ext == 'vector' else f'{SOURCE}/src/test/modules/{ext}' if ext == 'test_extensions' else f'{SOURCE}/contrib/{ext}' if ext else f'{SOURCE}/src/test/regress'
    return f'{r}/sql/{t}', f'{r}/expected/{t}', f'run/out/contrib/{test}' if ext else f'run/out/regress/{t}'

def pieces(lines, script):
    """What came after each line of the script, by the line's number."""
    out, at = {}, -1
    for line in lines:
        if line == '': continue
        if at + 1 < len(script) and line == script[at + 1]:
            at += 1
        else:
            out.setdefault(at, []).append(line)
    return out, at + 1

def echoed(lines, script):
    """The script without the lines that psql doesn't show, such as those after \\set ECHO none."""
    out, at = [], 0
    for l in script:
        try: at = lines.index(l, at) + 1
        except ValueError: continue
        out.append(l)
    return out

def read(path):
    return open(path, encoding='utf8', errors='replace').read().split('\n')

def compare(test):
    sql, expected, result = paths(test)
    # psql doesn't echo empty lines, nor the rows of COPY.
    script, stmt, copying = [], '', False
    for l in read(sql + '.sql'):
        if copying:
            copying = l != '\\.'
            continue
        if l == '': continue
        script.append(l)
        if l.startswith('\\'): continue
        stmt += ' ' + l.split('--')[0]
        if ';' in stmt:
            copying = bool(re.match(r'\s*copy\b.*\bfrom\s+stdin\b', stmt, re.I | re.S))
            stmt = ''
    if pieces(read(expected + '.out'), script)[1] < len(script): script = echoed(read(expected + '.out'), script)
    ends = [i for i, l in enumerate(script) if ';' in re.sub(r"'[^']*'", '', l).split('--')[0] or l.startswith('\\')]
    if not os.path.exists(result + '.out'): return None
    # A test that was stopped fails from there on.
    got, last = pieces(read(result + '.out'), script)
    best = None
    for path in [expected + '.out'] + sorted(glob.glob(expected + '_[0-9].out')):
        want, reached = pieces(read(path), script)
        # PostgreSQL itself leaves this one by its first lines unless it runs on Windows.
        if test == 'collate.windows.win1252' and path.endswith('_1.out'):
            ends, best = [i for i in ends if i < reached], None
        elif reached < len(script): continue
        clean = lambda d, i: [x.rstrip() for x in d.get(i, []) if not re.match(r'^(LINE \d+:| *\^)', x)]
        # The output of a statement comes after its last line, or after one of the comments that follow.
        def of(d, k):
            stop = ends[k + 1] if k + 1 < len(ends) else len(script)
            return [x for i in range(ends[k], stop) for x in clean(d, i) if x != '']
        bad = [k for k in range(len(ends)) if ends[k] >= last or of(want, k) != of(got, k)]
        if best is None or len(bad) < best[1]:
            show = []
            for k in bad:
                start = ends[k - 1] + 1 if k else 0
                show.append(('\n'.join(l for l in script[start:ends[k] + 1] if l and not l.startswith('--')), of(want, k), of(got, k)))
            best = (len(ends) - len(bad), len(bad), show)
    return best and (best[0], len(ends), best[2])

verbose = '-v' in sys.argv
causes = '-c' in sys.argv  # What the statements that fail say most often.
count = {}
tests = [a for a in sys.argv[1:] if a not in ('-v', '-c')]
good = total = whole = 0
for t in tests:
    r = compare(t)
    if r is None:
        print(f'{t}: no result'); continue
    good += r[0]; total += r[1]; whole += r[0] == r[1]
    row = f'{t} {r[0]}/{r[1]}' + ('*' if r[0] == r[1] else '')
    print(row, end='\n' if verbose else ', ')
    if causes:
        for sql, want, got in r[2]:
            first = next((g for g in got if 'ERROR' in g or 'FATAL' in g), 'other output' if got else 'nothing')
            if 'closed the connection' in ' '.join(got) or 'current transaction is aborted' in first: first = 'follows from another'
            count.setdefault(re.sub(r'\d+', 'N', first), []).append((t, sql))
    if verbose:
        for sql, want, got in r[2]:
            print('  >>', sql[:300].replace('\n', '\n     '))
            print('  want', '\n       '.join(want[:6])); print('  got ', '\n       '.join(got[:4]))
print(f'\n{good} of {total} statements ({100 * good / max(total, 1):.1f}%), {whole} of {len(tests)} tests whole')
for cause, all in sorted(count.items(), key=lambda c: -len(c[1]))[:int(os.environ.get('N', 60))]:
    print(len(all), cause[:150], '|', all[0][0], all[len(all) // 2][0], '|', ' '.join(all[len(all) // 2][1].split())[:160])
if 'OTHER' in os.environ:  # Statements that ran and gave something else.
    for t in tests:
        n = 0
        for sql, want, got in compare(t)[2] if compare(t) else []:
            if got and not any('ERROR' in g or 'FATAL' in g or 'connection' in g for g in got) or os.environ['OTHER'] == 'all':
                n += 1
                if n > int(os.environ.get('N', 60)): break
                diff = [(a, b) for a, b in zip(want + [''] * 99, got + [''] * 99) if a != b][:3]
                print(f'{t} >>', ' '.join(sql.split())[-260:])
                for a, b in diff: print('   want', a[:170]); print('   got ', b[:170])
