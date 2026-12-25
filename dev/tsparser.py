"""Turns the state table of PostgreSQL's text search parser into src/catalog/tsparser.tsv.

    python3 dev/tsparser.py .../src/backend/tsearch/wparser_def.c .../src/include/common/unicode_nonspacing_table.h src/catalog/tsparser.tsv

The first two lines have the characters without a width, as ranges, and the letters that iswalpha() doesn't know.
Each other line is a state, with its rules: test, character, flags, next state, kind of token, extra step.
"""
import re
import sys

text = re.sub(r"/\*.*?\*/", "", open(sys.argv[1]).read(), flags=re.S)
wide = re.findall(r"\{\s*(0x[0-9A-Fa-f]+),\s*(0x[0-9A-Fa-f]+)\s*\}", open(sys.argv[2]).read())
strange = re.findall(r"0x[0-9A-F]+", text[text.index("strange_letter[] = {"):text.index("StopLow = strange_letter")])
kinds = {name: int(n) for name, n in re.findall(r"^#define (\w+)\s+(\d+)\s*$", text, re.M)}
flags = {name: int(n, 16) for name, n in re.findall(r"^#define (A_\w+)\s+(0x\w+)", text, re.M)}
states = re.findall(r"\b(TPS_\w+)", text[text.index("TPS_Base = 0"):text.index("} TParserState;")])
out = [" ".join(f"{int(a, 16)}-{int(b, 16)}" for a, b in wide), " ".join(str(int(s, 16)) for s in strange)]
for state in states[:-1]:
    body = re.search(rf"actionTPS_{state[4:]}\[\] = \{{(.*?)\n\}};", text, re.S)[1]
    rules = re.findall(r"\{(\w+), (0|'\\?.'), ([\w| ]+), (\w+), (\w+), (\w+)\}", body)
    assert len(rules) == body.count("{p_") + body.count("{NULL"), state
    line = []
    for test, c, how, to, kind, special in rules:
        c = 0 if c == "0" else ord(c[-2])
        how = sum(flags[f.strip()] for f in how.split("|"))
        line.append(f"{test.removeprefix('p_is').replace('NULL', 'any')} {c} {how} {states.index(to)} {kinds.get(kind, kind)} {special.removeprefix('Special').replace('NULL', '-')}")
    out.append("\t".join(line))
open(sys.argv[3], "w").write("\n".join(out) + "\n")
print(len(states) - 1, "states")
