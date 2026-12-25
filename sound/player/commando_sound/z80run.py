"""
Minimal Z80 executor for the Commando sound program.

It executes the *disassembler's own output* (z80dis.decode text), so running
the driver correctly is also a check on the disassembly. Only the Z and C flags
are modelled (the program never tests S, P/V or H). Writes to $8000-$8003 are
logged as YM2203 register writes: (tick, chip, reg, value).
"""
import re
from .z80dis import decode

R8 = ("a", "b", "c", "d", "e", "h", "l")
R16 = ("bc", "de", "hl", "sp", "ix", "iy", "af")


class Z80:
    def __init__(self, rom):
        self.m = bytearray(0x10000)
        self.m[:len(rom)] = rom
        self.r = dict.fromkeys(R8, 0)
        self.f_z = self.f_c = False
        self.ix = self.iy = self.sp = self.pc = 0
        self.alt = {"a": 0, "b": 0, "c": 0, "d": 0, "e": 0, "h": 0, "l": 0, "fz": False, "fc": False}
        self.latch = 0xFF
        self.addr = [0, 0]
        self.log = []
        self.tick = 0
        self.cache = {}
        self.steps = 0
        self.on_ym = None

    # ------------------------------------------------------------- memory
    def rd(self, a):
        a &= 0xFFFF
        if a == 0x6000:
            return self.latch
        return self.m[a]

    def wr(self, a, v):
        a &= 0xFFFF
        v &= 0xFF
        if 0x8000 <= a <= 0x8003:
            chip = (a >> 1) & 1
            if a & 1:
                if self.on_ym is not None:
                    self.on_ym(chip, self.addr[chip], v)
                else:
                    self.log.append((self.tick, chip, self.addr[chip], v))
            else:
                self.addr[chip] = v
            return
        if a < 0x4000:
            raise RuntimeError(f"write to ROM {a:04X} at pc {self.pc:04X}")
        self.m[a] = v

    # ------------------------------------------------------------- registers
    def g16(self, n):
        if n in ("ix", "iy", "sp"):
            return getattr(self, n)
        return (self.r[n[0]] << 8) | self.r[n[1]]

    def s16(self, n, v):
        v &= 0xFFFF
        if n in ("ix", "iy", "sp"):
            setattr(self, n, v)
        else:
            self.r[n[0]], self.r[n[1]] = v >> 8, v & 0xFF

    def push(self, v):
        self.sp = (self.sp - 2) & 0xFFFF
        self.m[self.sp] = v & 0xFF
        self.m[self.sp + 1] = (v >> 8) & 0xFF

    def pop(self):
        v = self.m[self.sp] | (self.m[self.sp + 1] << 8)
        self.sp = (self.sp + 2) & 0xFFFF
        return v

    # ------------------------------------------------------------- operands
    def ea(self, op):
        """address for a memory operand like (hl), (ix+$05), ($4000), (de)"""
        inner = op[1:-1]
        m = re.match(r"(ix|iy)([+-])\$([0-9A-F]+)", inner)
        if m:
            d = int(m.group(3), 16)
            return (getattr(self, m.group(1)) + (d if m.group(2) == "+" else -d)) & 0xFFFF
        if inner.startswith("$"):
            return int(inner[1:], 16)
        return self.g16(inner)

    def get8(self, op):
        if op in self.r:
            return self.r[op]
        if op.startswith("("):
            return self.rd(self.ea(op))
        return int(op[1:], 16)

    def set8(self, op, v):
        v &= 0xFF
        if op in self.r:
            self.r[op] = v
        else:
            self.wr(self.ea(op), v)

    def cond(self, cc):
        return {"z": self.f_z, "nz": not self.f_z, "c": self.f_c, "nc": not self.f_c}[cc]

    # ------------------------------------------------------------- execute
    def step(self):
        pc = self.pc
        ent = self.cache.get(pc)
        if ent is None:
            ins = decode(self.m, pc)
            t = ins.text.split(";")[0].strip()
            mn, _, ops = t.partition(" ")
            ops = [o.strip() for o in ops.split(",")] if ops.strip() else []
            ent = (ins.length, mn, ops, ins)
            self.cache[pc] = ent
        length, mn, ops, ins = ent
        self.pc = (pc + length) & 0xFFFF
        self.steps += 1
        r = self.r
        if mn == "ld":
            d, s = ops
            if d in R16 or s in R16 and d in R16:
                if s.startswith("("):
                    a = self.ea(s)
                    self.s16(d, self.rd(a) | (self.rd(a + 1) << 8))
                elif s in R16:
                    self.s16(d, self.g16(s))
                else:
                    self.s16(d, int(s[1:], 16))
            elif s in R16:                       # ld (nn),hl
                a = self.ea(d)
                v = self.g16(s)
                self.wr(a, v & 0xFF)
                self.wr(a + 1, v >> 8)
            else:
                self.set8(d, self.get8(s))
        elif mn in ("add", "adc", "sub", "sbc", "and", "xor", "or", "cp"):
            if len(ops) == 2 and ops[0] in ("hl", "ix", "iy"):
                a, b = self.g16(ops[0]), self.g16(ops[1])
                if mn == "add":
                    v = a + b
                    self.f_c = v > 0xFFFF
                else:                             # sbc hl,bc
                    v = a - b - (1 if self.f_c else 0)
                    self.f_c = v < 0
                    self.f_z = (v & 0xFFFF) == 0
                self.s16(ops[0], v)
                return
            src = ops[-1]
            b = self.get8(src)
            a = r["a"]
            if mn in ("add", "adc"):
                v = a + b + (1 if (mn == "adc" and self.f_c) else 0)
                self.f_c = v > 0xFF
            elif mn in ("sub", "cp", "sbc"):
                v = a - b - (1 if (mn == "sbc" and self.f_c) else 0)
                self.f_c = v < 0
            elif mn == "and":
                v = a & b
                self.f_c = False
            elif mn == "or":
                v = a | b
                self.f_c = False
            else:
                v = a ^ b
                self.f_c = False
            self.f_z = (v & 0xFF) == 0
            if mn != "cp":
                r["a"] = v & 0xFF
        elif mn in ("inc", "dec"):
            o = ops[0]
            dv = 1 if mn == "inc" else -1
            if o in R16:
                self.s16(o, self.g16(o) + dv)
            else:
                v = (self.get8(o) + dv) & 0xFF
                self.set8(o, v)
                self.f_z = v == 0
        elif mn == "jp":
            if len(ops) == 2:
                if self.cond(ops[0]):
                    self.pc = int(ops[1][1:], 16)
            elif ops[0].startswith("("):
                self.pc = self.g16(ops[0][1:-1])
            else:
                self.pc = int(ops[0][1:], 16)
        elif mn == "jr":
            if len(ops) == 2:
                if self.cond(ops[0]):
                    self.pc = int(ops[1][1:], 16)
            else:
                self.pc = int(ops[0][1:], 16)
        elif mn == "djnz":
            r["b"] = (r["b"] - 1) & 0xFF
            if r["b"]:
                self.pc = int(ops[0][1:], 16)
        elif mn == "call":
            if len(ops) == 2 and not self.cond(ops[0]):
                return
            self.push(self.pc)
            self.pc = int(ops[-1][1:], 16)
        elif mn == "ret":
            if ops and not self.cond(ops[0]):
                return
            self.pc = self.pop()
        elif mn == "rst":
            self.push(self.pc)
            self.pc = int(ops[0][1:], 16)
        elif mn == "push":
            self.push(self.g16(ops[0]))
        elif mn == "pop":
            self.s16(ops[0], self.pop())
        elif mn == "ex":
            if ops == ["de", "hl"]:
                de, hl = self.g16("de"), self.g16("hl")
                self.s16("de", hl)
                self.s16("hl", de)
            else:                                 # ex af,af'
                r["a"], self.alt["a"] = self.alt["a"], r["a"]
                self.f_z, self.alt["fz"] = self.alt["fz"], self.f_z
                self.f_c, self.alt["fc"] = self.alt["fc"], self.f_c
        elif mn == "exx":
            for k in "bcdehl":
                r[k], self.alt[k] = self.alt[k], r[k]
        elif mn == "ldir":
            while True:
                self.wr(self.g16("de"), self.rd(self.g16("hl")))
                self.s16("hl", self.g16("hl") + 1)
                self.s16("de", self.g16("de") + 1)
                self.s16("bc", self.g16("bc") - 1)
                if self.g16("bc") == 0:
                    break
        elif mn in ("bit", "set", "res"):
            n = int(ops[0])
            v = self.get8(ops[1])
            if mn == "bit":
                self.f_z = not (v >> n) & 1
            else:
                self.set8(ops[1], v | (1 << n) if mn == "set" else v & ~(1 << n))
        elif mn in ("srl", "rr"):
            v = self.get8(ops[0])
            c = v & 1
            v = (v >> 1) | ((0x80 if self.f_c else 0) if mn == "rr" else 0)
            self.f_c = bool(c)
            self.f_z = v == 0
            self.set8(ops[0], v)
        elif mn == "rlca":
            a = r["a"]
            self.f_c = bool(a & 0x80)
            r["a"] = ((a << 1) | (a >> 7)) & 0xFF
        elif mn == "rrca":
            a = r["a"]
            self.f_c = bool(a & 1)
            r["a"] = ((a >> 1) | ((a & 1) << 7)) & 0xFF
        elif mn in ("nop", "di", "ei", "im"):
            pass
        else:
            raise NotImplementedError(f"{pc:04X}: {ins.text}")

    # ------------------------------------------------------------- driving
    def call(self, addr, limit=2_000_000):
        """Run a subroutine until it returns."""
        self.push(0xFFFF)
        self.pc = addr
        n = 0
        while self.pc != 0xFFFF:
            self.step()
            n += 1
            if n > limit:
                raise RuntimeError(f"runaway at {self.pc:04X}")

    def boot(self):
        self.sp = 0x4800
        for a in range(0x4000, 0x4800):
            self.m[a] = 0
        # INIT's prescaler writes ($2D then $2E = FM /3, SSG /2)
        for a in (0x8000, 0x8002):
            self.wr(a, 0x2D)
            self.wr(a, 0x2E)

    def irq(self):
        """One 238.5Hz tick: the RST $38 handler body ($003C)."""
        self.call(0x003C)
        self.tick += 1
