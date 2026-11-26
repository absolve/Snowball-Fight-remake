#!/usr/bin/env python3
"""Minimal JVM .class reader used to verify decompiled output.

The decompiled GameScreen.java in this project came from a J2ME jar.  A few
places in it are type-ambiguous (a `boolean` flag that is also used as an int
step, nested `? true : true` ternaries) because `boolean` and `int` share a
stack slot in bytecode.  This script dumps the real instruction stream so the
actual constants can be read instead of guessed.

Usage:
    python java_class_probe.py <file.class> [method ...]
    python java_class_probe.py <file.class> --list
    python java_class_probe.py <file.class> <method> --consts

With no method names, every method is dumped.  --consts prints only the
iconst/bipush/sipush/ldc constants seen in the method, which answers
"is that flag 1 or -1?" without reading a page of bytecode.
"""
import struct
import sys

OPS = {
    0x00: "nop", 0x01: "aconst_null", 0x02: "iconst_m1", 0x03: "iconst_0",
    0x04: "iconst_1", 0x05: "iconst_2", 0x06: "iconst_3", 0x07: "iconst_4",
    0x08: "iconst_5", 0x09: "lconst_0", 0x0A: "lconst_1", 0x0B: "fconst_0",
    0x0C: "fconst_1", 0x0D: "fconst_2", 0x0E: "dconst_0", 0x0F: "dconst_1",
    0x10: "bipush", 0x11: "sipush", 0x12: "ldc", 0x13: "ldc_w", 0x14: "ldc2_w",
    0x15: "iload", 0x16: "lload", 0x17: "fload", 0x18: "dload", 0x19: "aload",
    0x1A: "iload_0", 0x1B: "iload_1", 0x1C: "iload_2", 0x1D: "iload_3",
    0x1E: "lload_0", 0x1F: "lload_1", 0x20: "lload_2", 0x21: "lload_3",
    0x22: "fload_0", 0x23: "fload_1", 0x24: "fload_2", 0x25: "fload_3",
    0x26: "dload_0", 0x27: "dload_1", 0x28: "dload_2", 0x29: "dload_3",
    0x2A: "aload_0", 0x2B: "aload_1", 0x2C: "aload_2", 0x2D: "aload_3",
    0x2E: "iaload", 0x2F: "laload", 0x30: "faload", 0x31: "daload",
    0x32: "aaload", 0x33: "baload", 0x34: "caload", 0x35: "saload",
    0x36: "istore", 0x37: "lstore", 0x38: "fstore", 0x39: "dstore", 0x3A: "astore",
    0x3B: "istore_0", 0x3C: "istore_1", 0x3D: "istore_2", 0x3E: "istore_3",
    0x3F: "lstore_0", 0x40: "lstore_1", 0x41: "lstore_2", 0x42: "lstore_3",
    0x43: "fstore_0", 0x44: "fstore_1", 0x45: "fstore_2", 0x46: "fstore_3",
    0x47: "dstore_0", 0x48: "dstore_1", 0x49: "dstore_2", 0x4A: "dstore_3",
    0x4B: "astore_0", 0x4C: "astore_1", 0x4D: "astore_2", 0x4E: "astore_3",
    0x4F: "iastore", 0x50: "lastore", 0x51: "fastore", 0x52: "dastore",
    0x53: "aastore", 0x54: "bastore", 0x55: "castore", 0x56: "sastore",
    0x57: "pop", 0x58: "pop2", 0x59: "dup", 0x5A: "dup_x1", 0x5B: "dup_x2",
    0x5C: "dup2", 0x5D: "dup2_x1", 0x5E: "dup2_x2", 0x5F: "swap",
    0x60: "iadd", 0x61: "ladd", 0x62: "fadd", 0x63: "dadd",
    0x64: "isub", 0x65: "lsub", 0x66: "fsub", 0x67: "dsub",
    0x68: "imul", 0x69: "lmul", 0x6A: "fmul", 0x6B: "dmul",
    0x6C: "idiv", 0x6D: "ldiv", 0x6E: "fdiv", 0x6F: "ddiv",
    0x70: "irem", 0x71: "lrem", 0x72: "frem", 0x73: "drem",
    0x74: "ineg", 0x75: "lneg", 0x76: "fneg", 0x77: "dneg",
    0x78: "ishl", 0x79: "lshl", 0x7A: "ishr", 0x7B: "lshr",
    0x7C: "iushr", 0x7D: "lushr", 0x7E: "iand", 0x7F: "land",
    0x80: "ior", 0x81: "lor", 0x82: "ixor", 0x83: "lxor",
    0x84: "iinc", 0x85: "i2l", 0x86: "i2f", 0x87: "i2d",
    0x88: "l2i", 0x89: "l2f", 0x8A: "l2d", 0x8B: "f2i",
    0x8C: "f2l", 0x8D: "f2d", 0x8E: "d2i", 0x8F: "d2l",
    0x90: "d2f", 0x91: "i2b", 0x92: "i2c", 0x93: "i2s",
    0x94: "lcmp", 0x95: "fcmpl", 0x96: "fcmpg", 0x97: "dcmpl", 0x98: "dcmpg",
    0x99: "ifeq", 0x9A: "ifne", 0x9B: "iflt", 0x9C: "ifge", 0x9D: "ifgt",
    0x9E: "ifle", 0x9F: "if_icmpeq", 0xA0: "if_icmpne", 0xA1: "if_icmplt",
    0xA2: "if_icmpge", 0xA3: "if_icmpgt", 0xA4: "if_icmple",
    0xA5: "if_acmpeq", 0xA6: "if_acmpne", 0xA7: "goto", 0xA8: "jsr",
    0xA9: "ret", 0xAA: "tableswitch", 0xAB: "lookupswitch",
    0xAC: "ireturn", 0xAD: "lreturn", 0xAE: "freturn", 0xAF: "dreturn",
    0xB0: "areturn", 0xB1: "return",
    0xB2: "getstatic", 0xB3: "putstatic", 0xB4: "getfield", 0xB5: "putfield",
    0xB6: "invokevirtual", 0xB7: "invokespecial", 0xB8: "invokestatic",
    0xB9: "invokeinterface", 0xBB: "new", 0xBC: "newarray", 0xBD: "anewarray",
    0xBE: "arraylength", 0xBF: "athrow", 0xC0: "checkcast", 0xC1: "instanceof",
    0xC2: "monitorenter", 0xC3: "monitorexit", 0xC4: "wide",
    0xC5: "multianewarray", 0xC6: "ifnull", 0xC7: "ifnonnull", 0xC8: "goto_w",
}

# operand widths for the fixed-arity opcodes we care about
OPERANDS = {
    "bipush": 1, "ldc": 1, "newarray": 1,
    "sipush": 2, "ldc_w": 2, "ldc2_w": 2, "iinc": 2,
    "iload": 1, "lload": 1, "fload": 1, "dload": 1, "aload": 1,
    "istore": 1, "lstore": 1, "fstore": 1, "dstore": 1, "astore": 1,
    "ifeq": 2, "ifne": 2, "iflt": 2, "ifge": 2, "ifgt": 2, "ifle": 2,
    "if_icmpeq": 2, "if_icmpne": 2, "if_icmplt": 2, "if_icmpge": 2,
    "if_icmpgt": 2, "if_icmple": 2, "if_acmpeq": 2, "if_acmpne": 2,
    "goto": 2, "jsr": 2, "ifnull": 2, "ifnonnull": 2,
    "getstatic": 2, "putstatic": 2, "getfield": 2, "putfield": 2,
    "invokevirtual": 2, "invokespecial": 2, "invokestatic": 2,
    "new": 2, "anewarray": 2, "checkcast": 2, "instanceof": 2,
    "invokeinterface": 4, "multianewarray": 3, "goto_w": 4, "jsr_w": 4,
}

CONST_OPS = {
    0x02: -1, 0x03: 0, 0x04: 1, 0x05: 2, 0x06: 3, 0x07: 4, 0x08: 5,
}


class Reader:
    def __init__(self, data):
        self.d = data
        self.p = 0

    def u1(self):
        v = self.d[self.p]
        self.p += 1
        return v

    def u2(self):
        v = struct.unpack_from(">H", self.d, self.p)[0]
        self.p += 2
        return v

    def u4(self):
        v = struct.unpack_from(">I", self.d, self.p)[0]
        self.p += 4
        return v

    def bytes(self, n):
        v = self.d[self.p:self.p + n]
        self.p += n
        return v


def parse(data):
    r = Reader(data)
    if r.u4() != 0xCAFEBABE:
        raise SystemExit("not a class file")
    minor, major = r.u2(), r.u2()
    count = r.u2()
    cp = [None] * count
    i = 1
    while i < count:
        tag = r.u1()
        if tag == 1:
            n = r.u2()
            cp[i] = ("utf8", r.bytes(n).decode("utf-8", "replace"))
        elif tag == 3:
            cp[i] = ("int", struct.unpack(">i", r.bytes(4))[0])
        elif tag == 4:
            cp[i] = ("float", struct.unpack(">f", r.bytes(4))[0])
        elif tag == 5:
            cp[i] = ("long", struct.unpack(">q", r.bytes(8))[0])
            i += 1
        elif tag == 6:
            cp[i] = ("double", struct.unpack(">d", r.bytes(8))[0])
            i += 1
        elif tag in (7, 8, 16, 19, 20):
            cp[i] = ({7: "class", 8: "string", 16: "mtype",
                      19: "module", 20: "package"}[tag], r.u2())
        elif tag in (9, 10, 11, 12, 17, 18):
            a, b = r.u2(), r.u2()
            cp[i] = ({9: "field", 10: "method", 11: "imethod", 12: "nat",
                      17: "dynamic", 18: "indy"}[tag], a, b)
        elif tag == 15:
            r.u1(), r.u2()
            cp[i] = ("methodhandle", None)
        else:
            raise SystemExit("bad cp tag %d at %d" % (tag, i))
        i += 1

    def utf(idx):
        if idx == 0:
            return ""
        e = cp[idx]
        if not e or e[0] != "utf8":
            return "?"
        return e[1]

    def cls(idx):
        e = cp[idx]
        return utf(e[1]) if e and e[0] == "class" else "?"

    def const_str(idx):
        """Render a constant-pool entry, resolving ints/strings."""
        if idx == 0:
            return "null"
        e = cp[idx]
        if not e:
            return "?"
        if e[0] == "utf8":
            return repr(e[1])
        if e[0] == "int":
            return str(e[1])
        if e[0] == "string":
            return repr(utf(e[1]))
        if e[0] in ("class",):
            return cls(idx).replace("/", ".")
        if e[0] == "field":
            return "%s.%s:%s" % (cls(e[1]).replace("/", "."), utf(cp[e[2]][1]),
                                 utf(cp[e[2]][2]))
        if e[0] == "method":
            return "%s.%s%s" % (cls(e[1]).replace("/", "."),
                                utf(cp[e[2]][1]), utf(cp[e[2]][2]))
        return str(e)

    r.u2()  # access
    this_cls = cls(r.u2())
    r.u2()  # super
    for _ in range(r.u2()):
        r.u2()

    def skip_attrs_field():
        for _ in range(r.u2()):
            r.u2()
            r.bytes(r.u4())

    for _ in range(r.u2()):
        r.u2()
        r.u2()
        r.u2()
        skip_attrs_field()

    methods = []
    for _ in range(r.u2()):
        access = r.u2()
        name = utf(r.u2())
        desc = utf(r.u2())
        code = None
        for _ in range(r.u2()):
            aname = utf(r.u2())
            alen = r.u4()
            blob = r.bytes(alen)
            if aname == "Code":
                cr = Reader(blob)
                cr.u2()          # max_stack
                cr.u2()          # max_locals
                clen = cr.u4()
                code = cr.bytes(clen)
        methods.append((name, desc, code))
    return {"major": major, "minor": minor, "class": this_cls,
            "cp": cp, "utf": utf, "const": const_str, "methods": methods}


def decode(code, cp, const):
    """Yield (offset, mnemonic, operand-text, raw-const-value) tuples."""
    i = 0
    out = []
    n = len(code)
    while i < n:
        start = i
        op = code[i]
        i += 1
        name = OPS.get(op)
        if name is None:
            out.append((start, "0x%02x" % op, "", None))
            continue
        val = None
        text = ""
        if op in CONST_OPS:
            val = CONST_OPS[op]
        elif name == "bipush":
            val = struct.unpack_from(">b", code, i)[0]
            text = str(val)
            i += 1
        elif name == "sipush":
            val = struct.unpack_from(">h", code, i)[0]
            text = str(val)
            i += 2
        elif name in ("ldc", "ldc_w", "ldc2_w"):
            if name == "ldc":
                idx = code[i]
                i += 1
            else:
                idx = struct.unpack_from(">H", code, i)[0]
                i += 2
            text = "// " + const(idx)
            e = cp[idx]
            if e and e[0] == "int":
                val = e[1]
        elif name in ("tableswitch", "lookupswitch"):
            pad = (4 - (i % 4)) % 4
            i += pad
            i = n  # not needed by this project
            text = "<switch>"
        elif name in ("wide",):
            i += 1
            sub = code[i]
            i += 1
            text = OPS.get(sub, "?")
            i += 2 if sub == 0x84 else 1
        else:
            width = OPERANDS.get(name, 0)
            if name == "invokeinterface":
                idx = struct.unpack_from(">H", code, i)[0]
                text = const(idx)
                i += 4
            elif width == 2 and name.startswith(("get", "put", "invoke", "new",
                                                 "checkcast", "instanceof",
                                                 "anewarray", "ldc_w", "ldc2")):
                idx = struct.unpack_from(">H", code, i)[0]
                text = const(idx)
                i += 2
            elif width:
                raw = code[i:i + width]
                text = str(struct.unpack(">h", raw)[0]) if width == 2 else str(raw[0])
                i += width
        out.append((start, name, text, val))
    return out


def main(argv):
    if len(argv) < 2:
        print(__doc__)
        return 1
    path = argv[1]
    rest = argv[2:]
    only_consts = "--consts" in rest
    rest = [a for a in rest if not a.startswith("--")]
    info = parse(open(path, "rb").read())
    utf, const, cp = info["utf"], info["const"], info["cp"]

    if "--list" in argv:
        print("class %s  (major %d)" % (info["class"], info["major"]))
        for name, desc, code in info["methods"]:
            extra = " code=%dB" % len(code) if code else ""
            print("  %-24s %s%s" % (name, desc, extra))
        return 0

    for name, desc, code in info["methods"]:
        if rest and name not in rest:
            continue
        if code is None:
            continue
        print("=== %s%s ===" % (name, desc))
        ins = decode(code, cp, const)
        if only_consts:
            seen = {}
            for off, mn, text, val in ins:
                if val is not None:
                    seen[val] = seen.get(val, 0) + 1
            for v in sorted(seen):
                print("  const %-6s x%d" % (v, seen[v]))
            continue
        for off, mn, text, val in ins:
            print("  %4d  %-16s %s" % (off, mn, text))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
