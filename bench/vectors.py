#!/usr/bin/env python3
"""vectors.py KIND ROWS FOLDER: makes vectors, always the same, as a file for COPY and 200 more to ask for.
`groups` are 768 numbers around 300 places, `spread` 768 numbers without such places, both with 64 directions that count
most, as in embeddings of texts, and `random` 96 numbers that have nothing to do with each other, the worst case."""
import array, math, random, struct, sys
kind, rows, folder = sys.argv[1], int(sys.argv[2]), sys.argv[3]
r = random.Random(1); gauss = r.gauss; size = 96 if kind == 'random' else 768
mix = [(r.randrange(64), gauss(0, 1), r.randrange(64), gauss(0, 1), r.randrange(64), gauss(0, 1)) for _ in range(size)]
places = [[gauss(0, 1.5) for _ in range(64)] for _ in range(300)]
weight = [1 / math.sqrt(i + 1) for i in range(64)]
def vector():
    if kind == 'random': return [gauss(0, 1) for _ in range(size)]
    z = [p + gauss(0, 1) for p in r.choice(places)] if kind == 'groups' else [gauss(0, w) for w in weight]
    # Noise is taken from another place of a long list each time, which is quicker than to make it anew.
    at = r.randrange(len(noise) - size)
    return [z[a] * x + z[b] * y + z[c] * w + n for (a, x, b, y, c, w), n in zip(mix, noise[at:at + size])]
noise = [gauss(0, 0.5) for _ in range(100000)]
def packed(i, xs):
    a = array.array('f', xs); a.byteswap(); b = struct.pack('>hh', size, 0) + a.tobytes()
    return struct.pack('>hiii', 2, 4, i, len(b)) + b
for name, count in ('rows', rows), ('asked', 200):
    with open(f'{folder}/{name}', 'wb') as f:
        f.write(b'PGCOPY\n\xff\r\n\0' + bytes(8)); f.writelines(packed(i, vector()) for i in range(count)); f.write(b'\xff\xff')
