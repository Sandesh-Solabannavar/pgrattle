#!/usr/bin/env python3
"""stemmers.py FOLDER OUT: makes src/catalog/stemmers.bin of the Snowball stemmers in PostgreSQL's
src/backend/snowball/libstemmer. Each function of each language becomes steps for the small machine in src/stem.rt."""
import re, sys, glob, os

OPS = "num get set c l lb bra ket setc setl setlb setbra setket geti seti byte add sub shr and neg not lt le gt ge eq ne " \
      "jump unless call ret among among_b eq_s eq_s_b eq_v_b eq_v group skip skip_b from del to insert len from_v".split()
OP = {n: i for i, n in enumerate(OPS)}
TOKEN = re.compile(r"\s*(?:(0x[0-9a-fA-F]+|\d+)|('(?:\\.|[^'])')|([A-Za-z_]\w*)|(->|\|\||&&|>>|<=|>=|==|!=|\+\+|--|\+=|-=|[-+*/<>=!&|(){}\[\];:,]))")

def tokens(text):
    out, i = [], 0
    while i < len(text):
        m = TOKEN.match(text, i)
        if not m:
            if not text[i:].strip(): break
            raise SystemExit("odd text: " + text[i:i + 60])
        i = m.end()
        n, ch, name, sign = m.groups()
        if n: out.append(int(n, 0))
        elif ch: out.append(ord(ch[1:-1].encode().decode("unicode_escape")))
        else: out.append(name or sign)
    return out

class Function:
    def __init__(self, lang, body):
        self.lang, self.t, self.i = lang, tokens(body), 0
        self.code, self.scopes, self.count = [], [], 0
        self.labels, self.gotos, self.loops = {}, [], []

    def peek(self, k=0): return self.t[self.i + k] if self.i + k < len(self.t) else None
    def next(self): self.i += 1; return self.t[self.i - 1]
    def want(self, x):
        got = self.next()
        if got != x: raise SystemExit(f"{self.lang.name}: wanted {x}, got {got} near {self.t[max(0, self.i - 12):self.i + 6]}")
    def eat(self, x):
        if self.peek() == x: self.i += 1; return True
        return False
    def emit(self, op, *args): self.code += [OP[op], *args]; return len(self.code) - 1
    def slot(self, name):
        for s in reversed(self.scopes):
            if name in s: return s[name]
        raise SystemExit(f"{self.lang.name}: unknown {name}")

    # Statements.
    def block(self):
        self.want("{"); self.scopes.append({})
        while not self.eat("}"): self.statement()
        self.scopes.pop()

    def assign(self, name):
        self.expr(); self.emit("set", self.slot(name))

    def statement(self):
        t = self.peek()
        if t == "{": return self.block()
        if self.eat(";"): return
        if t == "int":
            self.next()
            name = self.next()
            self.scopes[-1][name] = self.count; self.count += 1
            if self.eat("="): self.assign(name)
            return self.want(";")
        if t == "(" and self.peek(1) == "void":
            while self.next() != ";": pass
            return
        if t == "if":
            self.next(); self.want("("); self.expr(); self.want(")")
            hole = self.emit("unless", 0)
            self.statement()
            if self.eat("else"):
                end = self.emit("jump", 0)
                self.code[hole] = len(self.code)
                self.statement()
                self.code[end] = len(self.code)
            else: self.code[hole] = len(self.code)
            return
        if t == "goto":
            self.next(); self.gotos.append((self.emit("jump", 0), self.next())); return self.want(";")
        if t == "return":
            self.next(); self.expr(); self.emit("ret"); return self.want(";")
        if t == "while":
            self.next(); self.want("("); self.want(1); self.want(")")
            start = len(self.code)
            self.loops.append(("while", start, []))
            self.statement()
            self.emit("jump", start)
            for hole in self.loops.pop()[2]: self.code[hole] = len(self.code)
            return
        if t == "for":
            # The one there is counts down to zero.
            self.next(); self.want("("); name = self.next(); self.want("="); self.assign(name); self.want(";")
            start = len(self.code)
            self.expr(); self.want(";"); self.want(name); self.want("--"); self.want(")")
            hole = self.emit("unless", 0)
            self.statement()
            self.emit("get", self.slot(name)); self.emit("num", 1); self.emit("sub"); self.emit("set", self.slot(name)); self.emit("jump", start)
            self.code[hole] = len(self.code)
            return
        if t == "switch":
            self.next(); self.want("("); name = self.next(); self.want(")"); self.want("{")
            self.scopes.append({}); holes = []; last = None
            self.loops.append(("switch", None, holes))
            while not self.eat("}"):
                if self.eat("case"):
                    n = self.next(); self.want(":")
                    over = self.emit("jump", 0) if last is not None else None
                    if last is not None: self.code[last] = len(self.code)
                    self.emit("get", self.slot(name)); self.emit("num", n); self.emit("eq")
                    last = self.emit("unless", 0)
                    if over is not None: self.code[over] = len(self.code)
                else: self.statement()
            if last is not None: self.code[last] = len(self.code)
            self.loops.pop(); self.scopes.pop()
            for hole in holes: self.code[hole] = len(self.code)
            return
        if t == "break":
            self.next(); self.loops[-1][2].append(self.emit("jump", 0)); return self.want(";")
        if t == "continue":
            self.next(); self.emit("jump", [l for l in self.loops if l[0] == "while"][-1][1]); return self.want(";")
        if isinstance(t, str) and self.peek(1) == ":":
            self.labels[self.next()] = len(self.code); self.next(); return
        self.simple(); self.want(";")

    def simple(self):
        """An assignment."""
        if self.peek() == "z":
            self.next(); self.want("->"); field = self.next(); index = None
            if self.eat("["): index = self.next(); self.want("]")
            if field == "S":
                self.want("="); self.want("slice_to")
                while self.next() != ")": pass
                return self.emit("to", index)
            read = lambda: self.emit("geti", index) if field == "I" else self.emit(field)
            sign = self.next()
            if sign == "=": self.expr()
            elif sign in ("+=", "-="): read(); self.expr(); self.emit("add" if sign == "+=" else "sub")
            elif sign in ("++", "--"): read(); self.emit("num", 1); self.emit("add" if sign == "++" else "sub")
            else: raise SystemExit("odd " + str(sign))
            return self.emit("seti", index) if field == "I" else self.emit("set" + field)
        name = self.next()
        if self.peek() == "-":  # `v_1--` has its own token
            raise SystemExit("odd")
        sign = self.next()
        if sign == "=": return self.assign(name)
        if sign in ("++", "--"):
            self.emit("get", self.slot(name)); self.emit("num", 1); self.emit("add" if sign == "++" else "sub"); return self.emit("set", self.slot(name))
        raise SystemExit(f"{self.lang.name}: odd {name} {sign}")

    # Expressions, by rising priority.
    def expr(self):
        self.both()
        while self.eat("||"):
            # Leaves 1 if the left side holds.
            hole = self.emit("unless", 0); self.emit("num", 1); end = self.emit("jump", 0)
            self.code[hole] = len(self.code); self.both(); self.code[end] = len(self.code)

    def both(self):
        self.binary(0)
        while self.eat("&&"):
            hole = self.emit("unless", 0); self.binary(0); end = self.emit("jump", 0)
            self.code[hole] = len(self.code); self.emit("num", 0); self.code[end] = len(self.code)

    LEVELS = [{"==": "eq", "!=": "ne"}, {"<": "lt", "<=": "le", ">": "gt", ">=": "ge"}, {">>": "shr"}, {"+": "add", "-": "sub"}]
    # In C, `&` binds weaker than comparisons, but here it is always in braces.
    def binary(self, level):
        if level == len(self.LEVELS): return self.unary()
        self.binary(level + 1)
        while True:
            t = self.peek()
            if t in self.LEVELS[level]:
                self.next(); self.binary(level + 1); self.emit(self.LEVELS[level][t])
            elif level == 0 and t == "&":
                self.next(); self.binary(1); self.emit("and")
            else: return

    def unary(self):
        if self.eat("!"): self.unary(); return self.emit("not")
        if self.eat("-"): self.unary(); return self.emit("neg")
        if self.eat("("): self.expr(); return self.want(")")
        t = self.next()
        if isinstance(t, int): return self.emit("num", t)
        if t == "z":
            self.want("->"); field = self.next()
            if field == "p": self.want("["); self.expr(); self.want("]"); return self.emit("byte")
            if field == "I": self.want("["); n = self.next(); self.want("]"); return self.emit("geti", n)
            if field == "S":
                self.want("["); n = self.next(); self.want("]"); self.want("=="); self.want(0); return self.emit("num", 0)
            return self.emit(field)
        if self.peek() != "(": return self.emit("get", self.slot(t))
        self.next()
        return self.call(t)

    def rest(self):
        while self.next() != ")": pass

    def call(self, name):
        lang = self.lang
        if name.startswith("r_") or name.endswith("_stem"): self.rest(); return self.emit("call", lang.functions[name])
        if name == "len_utf8": self.want("z"); self.want("->"); self.want("p"); self.want(")"); return self.emit("len")
        if name in ("skip_utf8", "skip_b_utf8"):
            for x in ("z", "->", "p", ",", "z", "->", "c", ",", "z", "->", "l" if name == "skip_utf8" else "lb", ","): self.want(x)
            self.expr(); self.want(")"); return self.emit("skip" if name == "skip_utf8" else "skip_b")
        self.want("z")
        if name == "slice_del": self.want(")"); return self.emit("del")
        self.want(",")
        if name in ("find_among", "find_among_b"):
            a = self.next(); self.rest(); return self.emit("among" if name == "find_among" else "among_b", lang.among(a))
        if name in ("eq_s", "eq_s_b", "slice_from_s"):
            self.next(); self.want(","); s = self.next(); self.want(")")
            return self.emit({"eq_s": "eq_s", "eq_s_b": "eq_s_b", "slice_from_s": "from"}[name], lang.string(s))
        if name in ("eq_v_b", "eq_v", "slice_from_v"):
            self.want("z"); self.want("->"); self.want("S"); self.want("["); n = self.next(); self.want("]"); self.want(")")
            return self.emit({"eq_v_b": "eq_v_b", "eq_v": "eq_v", "slice_from_v": "from_v"}[name], n)
        if name == "insert_s":
            for x in ("z", "->", "c", ",", "z", "->", "c", ","): self.want(x)
            self.next(); self.want(","); s = self.next(); self.want(")"); return self.emit("insert", lang.string(s))
        m = re.fullmatch(r"(in|out)_grouping(_b)?_U", name)
        if m:
            g = self.next(); self.want(","); lo = self.next(); self.want(","); hi = self.next(); self.want(","); again = self.next(); self.want(")")
            return self.emit("group", (m[1] == "out") | bool(m[2]) << 1 | again << 2, lang.group(g), lo, hi)
        raise SystemExit(f"{lang.name}: unknown function {name}")

    def run(self):
        self.block()
        for hole, label in self.gotos: self.code[hole] = self.labels[label]
        return self.code

class Language:
    def __init__(self, path):
        self.name = re.search(r"stem_UTF_8_(\w+)\.c", path)[1]
        text = open(path).read()
        self.texts = {}
        for name, body in re.findall(r"static const symbol (\w+)\[\d*\] = \{((?:'(?:\\.|[^'])'|[^}'])*)\}", text):
            self.texts[name] = bytes(t for t in tokens(body) if isinstance(t, int))
        self.among_texts = {n: re.findall(r"\{\s*(-?\d+),\s*(\w+),\s*(-?\d+),\s*(-?\d+),\s*(\w+)\s*\}", b)
                            for n, b in re.findall(r"static const struct among (\w+)\[\d+\] =\s*\{(.*?)\n\};", text, re.S)}
        self.group_texts = {n: bytes(int(x) for x in b.split(",")) for n, b in re.findall(r"static const unsigned char (\w+)\[\] = \{([^}]*)\}", text)}
        bodies = re.findall(r"^(?:static|extern) int (\w+)\(struct SN_env \* z\) (\{.*?^\})", text, re.S | re.M)
        self.functions = {n: i for i, (n, _) in enumerate(bodies)}
        self.strings, self.amongs, self.groups = [], [], []
        self.names = {}
        self.codes = [self.compile(b) for _, b in bodies]
        self.start = self.functions[self.name + "_UTF_8_stem"]
        self.ints, self.saved = map(int, reversed(re.search(r"SN_create_env\((\d+), (\d+)\)", text).groups()))

    def compile(self, body):
        f = Function(self, body)
        code = f.run()
        return f.count, code

    def known(self, kind, name, all, make):
        key = (kind, name)
        if key not in self.names:
            self.names[key] = None
            value = make()
            self.names[key] = len(all); all.append(value)
        return self.names[key]
    def string(self, n): return self.known("s", n, self.strings, lambda: self.texts[n] if n != 0 else b"")
    def group(self, n): return self.known("g", n, self.groups, lambda: self.group_texts[n])
    def among(self, n):
        return self.known("a", n, self.amongs, lambda: [(b"" if s == "0" else self.texts[s], int(sub), int(res), -1 if f == "0" else self.functions[f])
                                                         for _, s, sub, res, f in self.among_texts[n]])

def number(n, out):
    n = n << 1 if n >= 0 else ((-n) << 1) - 1
    while n > 127: out.append(n & 127 | 128); n >>= 7
    out.append(n)

def text(b, out): number(len(b), out); out.extend(b)

if __name__ == "__main__":
    folder, target = sys.argv[1:]
    blob, total = bytearray(), 0
    for path in sorted(glob.glob(os.path.join(folder, "stem_UTF_8_*.c"))):
        lang, out = Language(path), bytearray()
        for n in (lang.ints, lang.saved, lang.start, len(lang.strings)): number(n, out)
        for s in lang.strings: text(s, out)
        number(len(lang.groups), out)
        for g in lang.groups: text(g, out)
        number(len(lang.amongs), out)
        for a in lang.amongs:
            number(len(a), out)
            for s, sub, res, f in a: text(s, out); number(sub, out); number(res, out); number(f, out)
        number(len(lang.codes), out)
        for slots, code in lang.codes:
            number(slots, out); number(len(code), out)
            for n in code: number(n, out)
        text(lang.name.encode(), blob); text(out, blob)
        total += 1
    # The language has no way to embed bytes, so each becomes the character of its number.
    open(target, "w", encoding="utf-8", newline="").write(blob.decode("latin-1"))
    print(total, "languages,", len(blob), "bytes")
