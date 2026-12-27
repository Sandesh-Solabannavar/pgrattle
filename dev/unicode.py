"""unicode.py: writes src/catalog/unicode.tsv, what normalization, `unicode_assigned` and SASLprep need, from Python's copy of Unicode's data."""
import stringprep as s, unicodedata as u
out = [f'V\t{u.unidata_version}']
for c in map(chr, range(0x110000)):
    if 0xAC00 <= ord(c) < 0xD7A4: continue  # Hangul syllables follow a rule.
    d, k = u.decomposition(c), u.combining(c)
    if d or k:
        # A decomposition that isn't for composing again: a compatible one, or one that is excluded.
        kind = 'k' if d.startswith('<') else 'x' if d and u.normalize('NFC', c) != c else 'c'
        codes = ' '.join(p for p in d.split() if p[0] != '<')
        out.append(f'D\t{ord(c):X}\t{k}\t{kind}\t{codes}')
def ranges(kind, is_in):
    start = None
    for n in range(0x110001):
        has = n < 0x110000 and is_in(chr(n))
        if has and start is None: start = n
        if not has and start is not None: out.append(f'{kind}\t{start:X}\t{n - 1:X}'); start = None
ranges('A', lambda c: u.category(c) != 'Cn')
# RFC 4013: spaces, what is left out, what is refused, and letters that are written from right to left or from left to right.
ranges('S', s.in_table_c12)
ranges('N', s.in_table_b1)
ranges('P', lambda c: any(f(c) for f in (s.in_table_a1, s.in_table_c12, s.in_table_c21_c22, s.in_table_c3, s.in_table_c4, s.in_table_c5, s.in_table_c6, s.in_table_c7, s.in_table_c8, s.in_table_c9)))
ranges('R', s.in_table_d1)
ranges('L', s.in_table_d2)
open('src/catalog/unicode.tsv', 'w').write('\n'.join(out) + '\n')
