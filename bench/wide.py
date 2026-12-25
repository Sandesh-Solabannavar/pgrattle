"""wide.py SQL POSTGRES PGRATTLE: compares the times and answers of wide.sql's statements."""
import re, sys, statistics
sql = [l.strip() for l in open(sys.argv[1]).read().split('\\timing on\n')[1].split('\n') if l]
def load(path):
    parts = re.split(r'^Time: ([\d.]+) ms.*\n', open(path).read(), flags=re.M)
    assert len(parts) == 2 * len(sql) + 1, (path, len(parts) // 2, len(sql))
    return list(zip(map(float, parts[1::2]), parts[::2]))
rows, other = [], 0
for q, (a, x), (b, y) in zip(sql, load(sys.argv[2]), load(sys.argv[3])):
    rows.append((b / a, a, b, q)); other += x != y
    if x != y: print('OTHER ANSWER', q[:150], '\n  PostgreSQL:', x[:150].strip(), '\n  pgrattle:  ', y[:150].strip())
print(f"{'PostgreSQL':>12} {'pgrattle':>12}  times as long")
for r, a, b, q in sorted(rows, reverse=True): print(f'{a:9.1f} ms {b:9.1f} ms {r:6.2f}  {q[:140]}')
print(f'{len(rows)} statements: {sum(r > 1 for r, *_ in rows)} are slower than on PostgreSQL, by up to {max(rows)[0]:.1f} times. The median takes {statistics.median(r for r, *_ in rows):.2f} of its time. {other} gave another answer.')
