"""unicode.py: writes src/catalog/unicode.tsv, what normalization and `unicode_assigned` need, from Python's copy of Unicode's data."""
import unicodedata as u
out = [f'V\t{u.unidata_version}']
for c in map(chr, range(0x110000)):
    if 0xAC00 <= ord(c) < 0xD7A4: continue  # Hangul syllables follow a rule.
    d, k = u.decomposition(c), u.combining(c)
    if d or k:
        # A decomposition that isn't for composing again: a compatible one, or one that is excluded.
        kind = 'k' if d.startswith('<') else 'x' if d and u.normalize('NFC', c) != c else 'c'
        codes = ' '.join(p for p in d.split() if p[0] != '<')
        out.append(f'D\t{ord(c):X}\t{k}\t{kind}\t{codes}')
start = None
for n in range(0x110001):
    has = n < 0x110000 and u.category(chr(n)) != 'Cn'
    if has and start is None: start = n
    if not has and start is not None: out.append(f'A\t{start:X}\t{n - 1:X}'); start = None
open('src/catalog/unicode.tsv', 'w').write('\n'.join(out) + '\n')
