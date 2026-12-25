"""
Compact Z80 disassembler with flow info, using the standard x/y/z/p/q opcode
decomposition (all documented opcodes plus the common undocumented ones).

decode(mem, pc) -> Insn(addr, length, text, kind, target)
    kind:  'next'   falls through
           'jp'     unconditional jump (no fall-through)        target
           'jpc'    conditional jump (falls through)            target
           'call'   call (falls through)                        target
           'ret'    unconditional return / jp (hl) / halt-like  -
           'retc'   conditional return (falls through)          -
           'rst'    restart (falls through)                     target
           'jpind'  jp (hl)/(ix)/(iy)                           -
"""
from dataclasses import dataclass
from typing import Optional

R = ["b", "c", "d", "e", "h", "l", "(hl)", "a"]
RP = ["bc", "de", "hl", "sp"]
RP2 = ["bc", "de", "hl", "af"]
CC = ["nz", "z", "nc", "c", "po", "pe", "p", "m"]
ALU = ["add  a,", "adc  a,", "sub  ", "sbc  a,", "and  ", "xor  ", "or   ", "cp   "]
ROT = ["rlc", "rrc", "rl", "rr", "sla", "sra", "sll", "srl"]
IM = ["0", "0", "1", "2", "0", "0", "1", "2"]
BLI = {(4, 0): "ldi", (4, 1): "cpi", (4, 2): "ini", (4, 3): "outi",
       (5, 0): "ldd", (5, 1): "cpd", (5, 2): "ind", (5, 3): "outd",
       (6, 0): "ldir", (6, 1): "cpir", (6, 2): "inir", (6, 3): "otir",
       (7, 0): "lddr", (7, 1): "cpdr", (7, 2): "indr", (7, 3): "otdr"}


@dataclass
class Insn:
    addr: int
    length: int
    text: str
    kind: str = "next"
    target: Optional[int] = None
    imm16: Optional[int] = None      # 16-bit immediate/address operand (for labels)
    mem16: Optional[int] = None      # (nn) memory reference


def h8(v):
    return f"${v & 0xFF:02X}"


def h16(v):
    return f"${v & 0xFFFF:04X}"


def s8(v):
    return v - 256 if v & 0x80 else v


def decode(mem, pc):
    rd = lambda a: mem[a & 0xFFFF] if (a & 0xFFFF) < len(mem) else 0
    start = pc
    op = rd(pc)
    idx = None
    if op in (0xDD, 0xFD):
        idx = "ix" if op == 0xDD else "iy"
        pc += 1
        op = rd(pc)
        if op in (0xDD, 0xFD, 0xED):
            return Insn(start, 1, f"db   {h8(rd(start))}        ; lone prefix")
    if op == 0xCB:
        return _cb(rd, start, pc, idx)
    if op == 0xED and idx is None:
        return _ed(rd, start, pc + 1)
    pc += 1
    disp = None

    def reg(i):
        nonlocal pc, disp
        if idx is None:
            return R[i]
        if i == 6:
            if disp is None:
                disp = s8(rd(pc))
                pc += 1
            return f"({idx}{'+' if disp >= 0 else '-'}{h8(abs(disp))})"
        if i in (4, 5):
            return (idx + "h") if i == 4 else (idx + "l")
        return R[i]

    def rp(i, table=RP):
        if idx is not None and i == 2:
            return idx
        return table[i]

    x, y, z = op >> 6, (op >> 3) & 7, op & 7
    p, q = y >> 1, y & 1
    n = lambda: rd(pc)
    nn = lambda: rd(pc) | (rd(pc + 1) << 8)
    ins = Insn(start, 0, "")

    if x == 0:
        if z == 0:
            if y == 0:
                t = "nop"
            elif y == 1:
                t = "ex   af,af'"
            elif y == 2:
                tgt = (pc + 1 + s8(n())) & 0xFFFF
                pc += 1
                ins.kind, ins.target = "jpc", tgt
                t = f"djnz {h16(tgt)}"
            elif y == 3:
                tgt = (pc + 1 + s8(n())) & 0xFFFF
                pc += 1
                ins.kind, ins.target = "jp", tgt
                t = f"jr   {h16(tgt)}"
            else:
                tgt = (pc + 1 + s8(n())) & 0xFFFF
                pc += 1
                ins.kind, ins.target = "jpc", tgt
                t = f"jr   {CC[y - 4]},{h16(tgt)}"
        elif z == 1:
            if q == 0:
                v = nn(); pc += 2
                ins.imm16 = v
                t = f"ld   {rp(p)},{h16(v)}"
            else:
                t = f"add  {rp(2)},{rp(p)}"
        elif z == 2:
            if q == 0:
                if p == 0: t = "ld   (bc),a"
                elif p == 1: t = "ld   (de),a"
                elif p == 2:
                    v = nn(); pc += 2; ins.mem16 = v
                    t = f"ld   ({h16(v)}),{rp(2)}"
                else:
                    v = nn(); pc += 2; ins.mem16 = v
                    t = f"ld   ({h16(v)}),a"
            else:
                if p == 0: t = "ld   a,(bc)"
                elif p == 1: t = "ld   a,(de)"
                elif p == 2:
                    v = nn(); pc += 2; ins.mem16 = v
                    t = f"ld   {rp(2)},({h16(v)})"
                else:
                    v = nn(); pc += 2; ins.mem16 = v
                    t = f"ld   a,({h16(v)})"
        elif z == 3:
            t = f"{'inc' if q == 0 else 'dec'}  {rp(p)}"
        elif z == 4:
            t = f"inc  {reg(y)}"
        elif z == 5:
            t = f"dec  {reg(y)}"
        elif z == 6:
            r = reg(y)
            t = f"ld   {r},{h8(rd(pc))}"; pc += 1
        else:
            t = ["rlca", "rrca", "rla", "rra", "daa", "cpl", "scf", "ccf"][y]
    elif x == 1:
        if y == 6 and z == 6:
            t = "halt"
        else:
            # with index prefix, (ix+d) replaces (hl); h/l stay plain if other operand is (ix+d)
            if idx is not None and (y == 6 or z == 6):
                if y == 6:
                    t = f"ld   {reg(6)},{R[z]}"
                else:
                    t = f"ld   {R[y]},{reg(6)}"
            else:
                t = f"ld   {reg(y)},{reg(z)}"
    elif x == 2:
        t = f"{ALU[y]}{reg(z)}"
    else:
        if z == 0:
            t = f"ret  {CC[y]}"; ins.kind = "retc"
        elif z == 1:
            if q == 0:
                t = f"pop  {rp(p, RP2)}"
            else:
                if p == 0: t = "ret"; ins.kind = "ret"
                elif p == 1: t = "exx"
                elif p == 2: t = f"jp   ({rp(2)})"; ins.kind = "jpind"
                else: t = f"ld   sp,{rp(2)}"
        elif z == 2:
            v = nn(); pc += 2
            ins.kind, ins.target = "jpc", v
            t = f"jp   {CC[y]},{h16(v)}"
        elif z == 3:
            if y == 0:
                v = nn(); pc += 2
                ins.kind, ins.target = "jp", v
                t = f"jp   {h16(v)}"
            elif y == 2:
                t = f"out  ({h8(rd(pc))}),a"; pc += 1
            elif y == 3:
                t = f"in   a,({h8(rd(pc))})"; pc += 1
            elif y == 4:
                t = f"ex   (sp),{rp(2)}"
            elif y == 5:
                t = "ex   de,hl"
            elif y == 6:
                t = "di"
            else:
                t = "ei"
        elif z == 4:
            v = nn(); pc += 2
            ins.kind, ins.target = "call", v
            t = f"call {CC[y]},{h16(v)}"
        elif z == 5:
            if q == 0:
                t = f"push {rp(p, RP2)}"
            else:
                v = nn(); pc += 2
                ins.kind, ins.target = "call", v
                t = f"call {h16(v)}"
        elif z == 6:
            t = f"{ALU[y]}{h8(rd(pc))}"; pc += 1
        else:
            ins.kind, ins.target = "rst", y * 8
            t = f"rst  {h8(y * 8)}"
    ins.length = pc - start
    ins.text = t
    return ins


def _cb(rd, start, pc, idx):
    if idx is not None:
        d = s8(rd(pc + 1))
        op = rd(pc + 2)
        length = (pc + 3) - start
        m = f"({idx}{'+' if d >= 0 else '-'}{h8(abs(d))})"
    else:
        op = rd(pc + 1)
        length = (pc + 2) - start
        m = None
    x, y, z = op >> 6, (op >> 3) & 7, op & 7
    r = m if m is not None else R[z]
    extra = f",{R[z]}" if (m is not None and z != 6 and x != 1) else ""
    if x == 0:
        t = f"{ROT[y]:<5}{r}{extra}"
    elif x == 1:
        t = f"bit  {y},{r}"
    elif x == 2:
        t = f"res  {y},{r}{extra}"
    else:
        t = f"set  {y},{r}{extra}"
    return Insn(start, length, t)


def _ed(rd, start, pc):
    op = rd(pc)
    pc += 1
    x, y, z = op >> 6, (op >> 3) & 7, op & 7
    p, q = y >> 1, y & 1
    ins = Insn(start, 0, "")
    t = None
    if x == 1:
        if z == 0:
            t = "in   (c)" if y == 6 else f"in   {R[y]},(c)"
        elif z == 1:
            t = "out  (c),0" if y == 6 else f"out  (c),{R[y]}"
        elif z == 2:
            t = f"{'sbc' if q == 0 else 'adc'}  hl,{RP[p]}"
        elif z == 3:
            v = rd(pc) | (rd(pc + 1) << 8); pc += 2
            ins.mem16 = v
            t = f"ld   ({h16(v)}),{RP[p]}" if q == 0 else f"ld   {RP[p]},({h16(v)})"
        elif z == 4:
            t = "neg"
        elif z == 5:
            t = "reti" if y == 1 else "retn"
            ins.kind = "ret"
        elif z == 6:
            t = f"im   {IM[y]}"
        else:
            t = ["ld   i,a", "ld   r,a", "ld   a,i", "ld   a,r", "rrd", "rld", "nop", "nop"][y]
    elif x == 2 and z <= 3 and y >= 4:
        t = BLI[(y, z)]
    if t is None:
        t = f"db   $ED,{h8(op)}     ; undefined ED op"
    ins.length = pc - start
    ins.text = t
    return ins
