"""collations.py ALLKEYS_CLDR ICU_COLL_FOLDER: writes src/catalog/collation.tsv, how text is sorted by language, from the
sort weights of Unicode's CLDR (common/uca/allkeys_CLDR.txt) and the rules of each language as ICU has them (icu4c/source/data/coll)."""
import glob, os, re, subprocess, sys, unicodedata
keys, folder = sys.argv[1:]
out, run, first = [], None, {}
def end():
    if run: out.append('R\t%X\t%d\t%s\t%s' % (run[0], run[1], '%s%X' % (run[3], run[2]), run[4]))
entries = []
for line in open(keys):
    m = re.match(r'([0-9A-F ]+?)\s*; (\S+)', line)
    if not m: continue
    codes = [int(c, 16) for c in m[1].split()]
    # Text is taken apart before it is looked up.
    if len(codes) == 1 and re.match('[0-9A-F]', unicodedata.decomposition(chr(codes[0]))): continue
    entries.append((codes, [(v, int(p, 16), int(s, 16), int(t, 16)) for v, p, s, t in re.findall(r'\[([.*])(\w+)\.(\w+)\.(\w+)\]', m[2])]))
entries.sort()
for codes, ces in entries:
    if len(codes) == 1 and len(ces) == 1:
        v, p, s, t = ces[0]
        mark, rest = '*' if v == '*' else '', '%X.%X' % (s, t)
        if run and codes[0] == run[0] + run[1] and p == run[2] + (run[1] if run[2] else 0) and (mark, rest) == (run[3], run[4]): run[1] += 1; continue
        end(); run = [codes[0], 1, p, mark, rest]; continue
    end(); run = None
    out.append('E\t%s\t%s' % (' '.join('%X' % c for c in codes), ' '.join('%s%X.%X.%X' % ('*' if v == '*' else '', p, s, t) for v, p, s, t in ces)))
end()
# Where each script begins, for the languages that put their own one first.
single = [(c[0], e[0][1]) for c, e in entries if len(c) == 1 and e[0][1]]
names = 'Latn Grek Copt Cyrl Glag Perm Geor Armn Hebr Phnx Samr Arab Syrc Mand Thaa Nkoo Tfng Ethi Deva Beng Guru Gujr Orya Taml Telu Knda Mlym Sinh Thai Lana Laoo Tibt Phag Mymr Khmr Mong Cher Hang Hira Bopo Yiii'.split()
perl = 'chomp; my $c = chr hex; ' + ' '.join(f'if ($c =~ /\\p{{sc={n}}}/) {{ print "{n}\n"; next }}' for n in names) + ' print "\n"'
scripts = subprocess.run(['perl', '-ne', perl], input='\n'.join('%X' % c for c, _ in single), capture_output=True, text=True, check=True).stdout.split('\n')
# A script begins where most of the next letters are its own, as a few of its signs stand among others.
order = sorted((p, s) for (c, p), s in zip(single, scripts) if s and p >= dict(single)[ord('a')])
for i, (p, s) in enumerate(order):
    if s not in first and sum(o[1] == s for o in order[i:i + 12]) > 6: first[s] = p
for s, p in sorted(first.items(), key=lambda x: x[1]): out.append('P\t%s\t%X' % ('Kana' if s == 'Hira' else s, p))
# Those that few would miss, and that are long.
skipped = ('emoji', 'eor', 'search', 'searchjl', 'unihan', 'private-unihan', 'big5han', 'gb2312han', 'zhuyin')
for path in sorted(glob.glob(os.path.join(folder, '*.txt'))):
    text, name = open(path, encoding='utf-8-sig').read(), os.path.basename(path)[:-4]
    for m in re.finditer(r'%%(?:Parent|ALIAS)\{"(\w+)"\}', text): out.append(f'A\t{name}\t{m[1]}')
    for m in re.finditer(r'default\{"([\w-]+)"\}', text): out.append(f'D\t{name}\t{m[1]}')
    for m in re.finditer(r'\n        ([\w-]+)\{\s*Sequence\{(.*?)\n?\s*\}\n', text, re.S):
        rules = ' '.join(re.findall(r'"((?:[^"\\]|\\.)*)"', m[2]))
        rules = re.sub(r'\\u([0-9A-Fa-f]{4})|\\U([0-9A-Fa-f]{8})|\\(.)', lambda e: chr(int(e[1] or e[2], 16)) if e[1] or e[2] else e[3], rules)
        if m[1] not in skipped: out.append('T\t%s\t%s\t%s' % (name, m[1], re.sub(r'\[optimize \[[^]]*\]\] *', '', rules)))
open('src/catalog/collation.tsv', 'w').write('\n'.join(out) + '\n')
