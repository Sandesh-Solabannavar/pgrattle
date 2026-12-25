"""encodings.py FOLDER: writes src/catalog/encodings.bin from the maps in PostgreSQL's source, src/backend/utils/mb/Unicode.

For each encoding: its number, then three lists, each with its length first. All numbers have 6 bits in a byte, so that the file is ASCII, and
64 where more follow. The second of a pair is signed.
1. A character's code and its code point, both as the difference from the pair before.
2. A code point and its code, where that isn't what list 1 says: 0 if there is none.
3. A code and the two code points that it is."""
import re, sys

FILES = {'EUC_JP': 1, 'EUC_CN': 2, 'EUC_KR': 3, 'EUC_TW': 4, 'EUC_JIS_2004': 5, 'ISO8859_2': 9, 'ISO8859_3': 10, 'ISO8859_4': 11, 'ISO8859_9': 12, 'ISO8859_10': 13,
         'ISO8859_13': 14, 'ISO8859_14': 15, 'ISO8859_15': 16, 'ISO8859_16': 17, 'WIN1256': 18, 'WIN1258': 19, 'WIN866': 20, 'WIN874': 21, 'KOI8R': 22, 'WIN1251': 23, 'WIN1252': 24,
         'ISO8859_5': 25, 'ISO8859_6': 26, 'ISO8859_7': 27, 'ISO8859_8': 28, 'WIN1250': 29, 'WIN1253': 30, 'WIN1254': 31, 'WIN1255': 32, 'WIN1257': 33, 'KOI8U': 34, 'SJIS': 35,
         'BIG5': 36, 'GBK': 37, 'UHC': 38, 'GB18030': 39, 'JOHAB': 40, 'SHIFT_JIS_2004': 41}
folder = sys.argv[1]


def read(path):
    """The pairs of a map, whose tree has a table for each byte of a character."""
    text = re.sub(r'/\*.*?\*/', '', open(f'{folder}/{path}').read(), flags=re.S)
    head = text[text.index('pg_mb_radix_tree'):]
    numbers = [int(n, 16) for n in re.findall(r'0x[0-9a-f]+', head[:head.index('};')])]
    table = [int(n, 16) for n in re.findall(r'0x[0-9a-f]+', text[text.rindex('_table['):].split('{', 1)[1].split('};', 1)[0])]
    out, at = [], 0
    for size in range(1, 5):
        root, bounds, at = numbers[at], numbers[at + 1:at + 1 + 2 * size], at + 1 + 2 * size
        if not bounds[1]:
            continue
        places = [(root, 0)]
        for low, high in zip(bounds[::2], bounds[1::2]):
            places = [(table[place + b - low], code << 8 | b) for place, code in places if place or code == 0 for b in range(low, high + 1)]
            # A place of 0 leads nowhere.
            places = [p for p in places if p[0]]
        out += [(code, value) for value, code in places]
    pairs = re.findall(r'\{\s*(0x[0-9a-f]+), (0x[0-9a-f]+), (0x[0-9a-f]+)\s*\}', text)
    return sorted(out), [tuple(int(n, 16) for n in p) for p in pairs]


def point(packed):
    return ord(packed.to_bytes((packed.bit_length() + 7) // 8, 'big').decode())


def varint(n):
    out = bytearray()
    while n > 63:
        out.append(n & 63 | 64)
        n >>= 6
    return bytes(out + bytes([n]))


def signed(n):
    return varint(n * 2 if n >= 0 else -n * 2 - 1)


def pairs(list):
    out, before = varint(len(list)), (0, 0)
    for a, b in list:
        out += varint(a - before[0]) + signed(b - before[1])
        before = (a, b)
    return out


out = b''
for name, number in FILES.items():
    file = name.lower()
    there, joined = read(f'{file}_to_utf8.map')
    back, split = read(f'utf8_to_{file}.map')
    there = [(code, point(p)) for code, p in there if code > 127]
    back = {point(p): code for p, code in back if p > 127}
    first = {}
    for code, p in there:
        first.setdefault(p, code)
    others = sorted((p, back.get(p, 0)) for p in back.keys() | first.keys() if back.get(p, 0) != first.get(p, 0))
    joined = sorted((code, point(a), point(b)) for code, a, b in joined)
    assert joined == sorted((code, point(a), point(b)) for a, b, code in split), name
    three = varint(len(joined)) + b''.join(varint(n) for p in joined for n in p)
    print(name, len(there), len(others), len(joined))
    out += bytes([number]) + pairs(there) + pairs(others) + three
open('src/catalog/encodings.bin', 'wb').write(out)
print(len(out))
