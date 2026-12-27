#!/usr/bin/env python3
"""lines.py calls|functions FOLDER[=WEIGHT]...: a profile's lines, by what counting servers left in some folders.
As Rattle's tools/profile/counting.patch writes them for the compiler, but each folder counts the same, whatever its
server had to do, or as much as its weight says."""
import array, sys
HOT, MOST_CALLS, MARKED, EACH = 0.70, 800, 0.98, 1 << 42
DIGITS = "0123456789abcdefghijklmnopqrstuvwxyz"
what, runs = sys.argv[1], [(f.partition("=")[0], float(f.partition("=")[2] or 1)) for f in sys.argv[2:]]
read = lambda f: open(f + "/profile_table").read().splitlines()
table = read(runs[0][0])
total, chosen = None, {}
for folder, weight in runs:
    assert read(folder) == table, folder + " is of another build"
    counts = array.array("Q", open(folder + "/profile_counts", "rb").read())
    if what == "calls":
        sums = {}
        for l in table:
            if l.startswith("c "):
                pair, at = l.rsplit(" ", 1)
                sums[pair] = sums.get(pair, 0) + counts[int(at)]
        most, so_far = sum(sums.values()) * HOT, 0
        for pair, n in sorted(sums.items(), key=lambda p: (-p[1], p[0]))[:int(MOST_CALLS * weight)]:
            if so_far >= most:
                break
            so_far += n
            chosen.setdefault(pair)
    else:
        by = EACH * weight / sum(counts)
        scaled = [int(n * by) or min(n, 1) for n in counts]
        total = scaled if total is None else [a + b for a, b in zip(total, scaled)]
if what == "calls":
    print("\n".join(chosen))
    sys.exit()
first, lines = 0, []
for l in table:
    if not l.startswith("f "):
        continue
    _, id_, shape, blocks, rest = l.split(" ", 4)
    name, marks = rest.rsplit(" ", 1)
    own = total[first:first + int(blocks)]
    first += int(blocks)
    if not own or not own[0] or name.startswith("pgrattle::counts::"):
        continue
    while not own[-1]:
        own.pop()
    digits = "".join(DIGITS[min(n.bit_length(), 35)] for n in own)
    lines.append((sum(own), f"f {id_} {shape} {digits}", f" {name.replace(' ', '')} {marks[:2 * len(digits)]}"))
most, so_far = sum(l[0] for l in lines) * MARKED, 0
for n, line, more in sorted(lines, key=lambda l: (-l[0], l[1])):
    print(line + (more if so_far < most else ""))
    so_far += n
