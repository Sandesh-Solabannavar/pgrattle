"""isolation.py [-v] EXPECTED RESULTS TEST...: how many of the orders of steps came out as in PostgreSQL. With -v it shows what differs."""
import difflib, glob, re, sys

args = sys.argv[1:]
shows = args[0] == '-v'
expected, results, *tests = args[shows:]


def parts(path):
    """The orders of steps, each with what it gave. Blanks at the end of a line don't count, as in PostgreSQL's own check."""
    try:
        text = open(path, errors='replace').read()
    except FileNotFoundError:
        text = ''
    return [re.sub(r'[ \t]+', ' ', p).strip() for p in re.split(r'(?m)^(?=starting permutation: )', text)[1:]]


good = whole = total = 0
for test in tests:
    mine = parts(f'{results}/{test}.out')
    # Some have more than one right result.
    wanted = [parts(p) for p in [f'{expected}/{test}.out'] + sorted(glob.glob(f'{expected}/{test}_[0-9].out'))]
    hits = [sum(a == b for a, b in zip(w, mine)) for w in wanted]
    best = max(range(len(wanted)), key=lambda i: hits[i])
    total += len(wanted[best])
    good += hits[best]
    whole += wanted[best] == mine
    if wanted[best] != mine:
        print(f'{test}: {hits[best]} of {len(wanted[best])}')
        if shows:
            for i, want in enumerate(wanted[best]):
                have = mine[i] if i < len(mine) else ''
                if want != have:
                    print('\n'.join(['==='] + list(difflib.unified_diff(want.split('\n'), have.split('\n'), 'postgres', 'pgrattle', lineterm='', n=2))[2:]))
print(f'{good} of {total} orders ({100 * good / max(total, 1):.1f}%), {whole} of {len(tests)} tests whole')
