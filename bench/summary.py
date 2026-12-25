"""Prints the median of each measurement, and its lowest and highest. usage: summary.py RESULT.tsv..."""
import sys, collections, statistics as st
data, order, notes = collections.defaultdict(list), [], []
for path in sys.argv[1:]:
    for line in open(path):
        server, name, unit, value = line.rstrip('\n').split('\t')
        if unit in ('text', 'hash'):
            notes.append((name, server, value)); continue
        if name not in order: order.append(name)
        data[name, server].append(float(value))
servers = ['postgres', 'pgrust', 'pgrattle']
print(f"{'':20}" + ''.join(f'{s:>30}' for s in servers))
for name in order:
    print(f'{name:20}' + ''.join(f'{st.median(v):12.2f} ({min(v):.4g}-{max(v):.4g})'.rjust(30) for s in servers if (v := data[name, s])))
for note in sorted(notes): print(*note)
