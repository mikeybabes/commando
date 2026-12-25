"""
YM2203 (OPN) emulation for the Commando sound player.

A direct port of the parts of Aaron Giles' ymfm (the core MAME uses) that the
Commando driver touches: 3 FM channels x 4 operators (no SSG-EG, no LFO on
the YM2203), the envelope generator, the 10.3 floating point DAC round trip,
and the SSG (3 square-wave tones, noise and the amplitude table).
ymfm is BSD-3-Clause, Copyright (c) 2021 Aaron Giles.

Two chips are modelled together. Commando clocks them at 1.5MHz and the
sound program selects prescaler /3 (writes $2D then $2E), so:
    FM sample rate  = 1.5MHz / 36 = 41,666.67 Hz
    SSG engine      = 1.5MHz / 8  = 187,500 Hz  (4.5 SSG clocks per FM sample)

numba makes this ~100x faster; without it the same code runs as plain Python.
"""
import numpy as np

try:
    from numba import njit
    HAVE_NUMBA = True
except ImportError:                       # plain-Python fallback
    HAVE_NUMBA = False

    def njit(*a, **k):
        if a and callable(a[0]):
            return a[0]
        return lambda f: f

CLOCK = 1_500_000
FM_RATE = CLOCK / 36.0
SSG_CLOCKS_X2 = 9                     # 4.5 SSG clocks per FM sample, x2

# ---------------------------------------------------------------- tables (from ymfm)
_SIN = [
    0x859, 0x6c3, 0x607, 0x58b, 0x52e, 0x4e4, 0x4a6, 0x471, 0x443, 0x41a, 0x3f5, 0x3d3, 0x3b5, 0x398, 0x37e, 0x365,
    0x34e, 0x339, 0x324, 0x311, 0x2ff, 0x2ed, 0x2dc, 0x2cd, 0x2bd, 0x2af, 0x2a0, 0x293, 0x286, 0x279, 0x26d, 0x261,
    0x256, 0x24b, 0x240, 0x236, 0x22c, 0x222, 0x218, 0x20f, 0x206, 0x1fd, 0x1f5, 0x1ec, 0x1e4, 0x1dc, 0x1d4, 0x1cd,
    0x1c5, 0x1be, 0x1b7, 0x1b0, 0x1a9, 0x1a2, 0x19b, 0x195, 0x18f, 0x188, 0x182, 0x17c, 0x177, 0x171, 0x16b, 0x166,
    0x160, 0x15b, 0x155, 0x150, 0x14b, 0x146, 0x141, 0x13c, 0x137, 0x133, 0x12e, 0x129, 0x125, 0x121, 0x11c, 0x118,
    0x114, 0x10f, 0x10b, 0x107, 0x103, 0x0ff, 0x0fb, 0x0f8, 0x0f4, 0x0f0, 0x0ec, 0x0e9, 0x0e5, 0x0e2, 0x0de, 0x0db,
    0x0d7, 0x0d4, 0x0d1, 0x0cd, 0x0ca, 0x0c7, 0x0c4, 0x0c1, 0x0be, 0x0bb, 0x0b8, 0x0b5, 0x0b2, 0x0af, 0x0ac, 0x0a9,
    0x0a7, 0x0a4, 0x0a1, 0x09f, 0x09c, 0x099, 0x097, 0x094, 0x092, 0x08f, 0x08d, 0x08a, 0x088, 0x086, 0x083, 0x081,
    0x07f, 0x07d, 0x07a, 0x078, 0x076, 0x074, 0x072, 0x070, 0x06e, 0x06c, 0x06a, 0x068, 0x066, 0x064, 0x062, 0x060,
    0x05e, 0x05c, 0x05b, 0x059, 0x057, 0x055, 0x053, 0x052, 0x050, 0x04e, 0x04d, 0x04b, 0x04a, 0x048, 0x046, 0x045,
    0x043, 0x042, 0x040, 0x03f, 0x03e, 0x03c, 0x03b, 0x039, 0x038, 0x037, 0x035, 0x034, 0x033, 0x031, 0x030, 0x02f,
    0x02e, 0x02d, 0x02b, 0x02a, 0x029, 0x028, 0x027, 0x026, 0x025, 0x024, 0x023, 0x022, 0x021, 0x020, 0x01f, 0x01e,
    0x01d, 0x01c, 0x01b, 0x01a, 0x019, 0x018, 0x017, 0x017, 0x016, 0x015, 0x014, 0x014, 0x013, 0x012, 0x011, 0x011,
    0x010, 0x00f, 0x00f, 0x00e, 0x00d, 0x00d, 0x00c, 0x00c, 0x00b, 0x00a, 0x00a, 0x009, 0x009, 0x008, 0x008, 0x007,
    0x007, 0x007, 0x006, 0x006, 0x005, 0x005, 0x005, 0x004, 0x004, 0x004, 0x003, 0x003, 0x003, 0x002, 0x002, 0x002,
    0x002, 0x001, 0x001, 0x001, 0x001, 0x001, 0x001, 0x001, 0x000, 0x000, 0x000, 0x000, 0x000, 0x000, 0x000, 0x000]
_POW = [
    0x3fa, 0x3f5, 0x3ef, 0x3ea, 0x3e4, 0x3df, 0x3da, 0x3d4, 0x3cf, 0x3c9, 0x3c4, 0x3bf, 0x3b9, 0x3b4, 0x3ae, 0x3a9,
    0x3a4, 0x39f, 0x399, 0x394, 0x38f, 0x38a, 0x384, 0x37f, 0x37a, 0x375, 0x370, 0x36a, 0x365, 0x360, 0x35b, 0x356,
    0x351, 0x34c, 0x347, 0x342, 0x33d, 0x338, 0x333, 0x32e, 0x329, 0x324, 0x31f, 0x31a, 0x315, 0x310, 0x30b, 0x306,
    0x302, 0x2fd, 0x2f8, 0x2f3, 0x2ee, 0x2e9, 0x2e5, 0x2e0, 0x2db, 0x2d6, 0x2d2, 0x2cd, 0x2c8, 0x2c4, 0x2bf, 0x2ba,
    0x2b5, 0x2b1, 0x2ac, 0x2a8, 0x2a3, 0x29e, 0x29a, 0x295, 0x291, 0x28c, 0x288, 0x283, 0x27f, 0x27a, 0x276, 0x271,
    0x26d, 0x268, 0x264, 0x25f, 0x25b, 0x257, 0x252, 0x24e, 0x249, 0x245, 0x241, 0x23c, 0x238, 0x234, 0x230, 0x22b,
    0x227, 0x223, 0x21e, 0x21a, 0x216, 0x212, 0x20e, 0x209, 0x205, 0x201, 0x1fd, 0x1f9, 0x1f5, 0x1f0, 0x1ec, 0x1e8,
    0x1e4, 0x1e0, 0x1dc, 0x1d8, 0x1d4, 0x1d0, 0x1cc, 0x1c8, 0x1c4, 0x1c0, 0x1bc, 0x1b8, 0x1b4, 0x1b0, 0x1ac, 0x1a8,
    0x1a4, 0x1a0, 0x19c, 0x199, 0x195, 0x191, 0x18d, 0x189, 0x185, 0x181, 0x17e, 0x17a, 0x176, 0x172, 0x16f, 0x16b,
    0x167, 0x163, 0x160, 0x15c, 0x158, 0x154, 0x151, 0x14d, 0x149, 0x146, 0x142, 0x13e, 0x13b, 0x137, 0x134, 0x130,
    0x12c, 0x129, 0x125, 0x122, 0x11e, 0x11b, 0x117, 0x114, 0x110, 0x10c, 0x109, 0x106, 0x102, 0x0ff, 0x0fb, 0x0f8,
    0x0f4, 0x0f1, 0x0ed, 0x0ea, 0x0e7, 0x0e3, 0x0e0, 0x0dc, 0x0d9, 0x0d6, 0x0d2, 0x0cf, 0x0cc, 0x0c8, 0x0c5, 0x0c2,
    0x0be, 0x0bb, 0x0b8, 0x0b5, 0x0b1, 0x0ae, 0x0ab, 0x0a8, 0x0a4, 0x0a1, 0x09e, 0x09b, 0x098, 0x094, 0x091, 0x08e,
    0x08b, 0x088, 0x085, 0x082, 0x07e, 0x07b, 0x078, 0x075, 0x072, 0x06f, 0x06c, 0x069, 0x066, 0x063, 0x060, 0x05d,
    0x05a, 0x057, 0x054, 0x051, 0x04e, 0x04b, 0x048, 0x045, 0x042, 0x03f, 0x03c, 0x039, 0x036, 0x033, 0x030, 0x02d,
    0x02a, 0x028, 0x025, 0x022, 0x01f, 0x01c, 0x019, 0x016, 0x014, 0x011, 0x00e, 0x00b, 0x008, 0x006, 0x003, 0x000]
_INC = [
    0x00000000, 0x00000000, 0x10101010, 0x10101010, 0x10101010, 0x10101010, 0x11101110, 0x11101110,
    0x10101010, 0x10111010, 0x11101110, 0x11111110, 0x10101010, 0x10111010, 0x11101110, 0x11111110,
    0x10101010, 0x10111010, 0x11101110, 0x11111110, 0x10101010, 0x10111010, 0x11101110, 0x11111110,
    0x10101010, 0x10111010, 0x11101110, 0x11111110, 0x10101010, 0x10111010, 0x11101110, 0x11111110,
    0x10101010, 0x10111010, 0x11101110, 0x11111110, 0x10101010, 0x10111010, 0x11101110, 0x11111110,
    0x10101010, 0x10111010, 0x11101110, 0x11111110, 0x10101010, 0x10111010, 0x11101110, 0x11111110,
    0x11111111, 0x21112111, 0x21212121, 0x22212221, 0x22222222, 0x42224222, 0x42424242, 0x44424442,
    0x44444444, 0x84448444, 0x84848484, 0x88848884, 0x88888888, 0x88888888, 0x88888888, 0x88888888]
_DT = [
    (0, 0, 1, 2), (0, 0, 1, 2), (0, 0, 1, 2), (0, 0, 1, 2), (0, 1, 2, 2), (0, 1, 2, 3), (0, 1, 2, 3), (0, 1, 2, 3),
    (0, 1, 2, 4), (0, 1, 3, 4), (0, 1, 3, 4), (0, 1, 3, 5), (0, 2, 4, 5), (0, 2, 4, 6), (0, 2, 4, 6), (0, 2, 5, 7),
    (0, 2, 5, 8), (0, 3, 6, 8), (0, 3, 6, 9), (0, 3, 7, 10), (0, 4, 8, 11), (0, 4, 8, 12), (0, 4, 9, 13), (0, 5, 10, 14),
    (0, 5, 11, 16), (0, 6, 12, 17), (0, 6, 13, 19), (0, 7, 14, 20), (0, 8, 16, 22), (0, 8, 16, 22), (0, 8, 16, 22), (0, 8, 16, 22)]
_AMP = [0, 32, 78, 141, 178, 222, 262, 306, 369, 441, 509, 585, 701, 836, 965, 1112,
        1334, 1595, 1853, 2146, 2576, 3081, 3576, 4135, 5000, 6006, 7023, 8155, 9963, 11976, 14132, 16382]

WAVE = np.zeros(1024, np.int32)
for _i in range(1024):
    _x = _i
    if _x & 0x100:
        _x = ~_x
    WAVE[_i] = _SIN[_x & 0xFF] | (((_i >> 9) & 1) << 15)
POWER = np.array([((v | 0x400) << 2) for v in _POW], np.int32)
INCT = np.array(_INC, np.int64)
DETUNE = np.array(_DT, np.int32)
AMP = np.array(_AMP, np.int32)

EG_ATTACK, EG_DECAY, EG_SUSTAIN, EG_RELEASE = 1, 2, 3, 4
EG_MAX, EG_QUIET, EG_ATTACK_FULL = 0x3FF, 0x380, 62
# operator offsets (register order S1,S3,S2,S4 -> algorithm order O1..O4 = S1,S2,S3,S4)
OPOFF = np.array([0, 8, 4, 12], np.int32)


# ---------------------------------------------------------------- core (njit)
@njit(cache=True)
def _prepare_channel(regs, c, ch, keylive, op_key, op_step, op_rate, op_sus, op_tl,
                     op_state, op_att, op_phase):
    """ymfm prepare(): cache operator data, then clock the key state."""
    bf = ((regs[c, 0xA4 + ch] & 0x3F) << 8) | regs[c, 0xA0 + ch]
    keycode = ((bf >> 10) & 15) << 1
    keycode |= (0xFE80 >> ((bf >> 7) & 15)) & 1
    fnum = (bf & 0x7FF) << 1
    block = (bf >> 11) & 7
    for i in range(4):
        o = ch + OPOFF[i]
        k = ch * 4 + i
        dtmul = regs[c, 0x30 + o]
        dt = (dtmul >> 4) & 7
        det = DETUNE[keycode, dt & 3]
        if dt & 4:
            det = -det
        mul = (dtmul & 15) * 2
        if mul == 0:
            mul = 1
        step = (((fnum << block) >> 2) + det) & 0x1FFFF
        op_step[c, k] = (step * mul) >> 1
        op_tl[c, k] = (regs[c, 0x40 + o] & 0x7F) << 3
        slrr = regs[c, 0x80 + o]
        sl = slrr >> 4
        sl |= (sl + 1) & 0x10
        op_sus[c, k] = sl << 5
        ksar = regs[c, 0x50 + o]
        ksrval = keycode >> ((ksar >> 6) ^ 3)
        ar = (ksar & 31) * 2
        dr = (regs[c, 0x60 + o] & 31) * 2
        sr = (regs[c, 0x70 + o] & 31) * 2
        rr = (slrr & 15) * 4 + 2
        op_rate[c, k, EG_ATTACK] = 0 if ar == 0 else min(ar + ksrval, 63)
        op_rate[c, k, EG_DECAY] = 0 if dr == 0 else min(dr + ksrval, 63)
        op_rate[c, k, EG_SUSTAIN] = 0 if sr == 0 else min(sr + ksrval, 63)
        op_rate[c, k, EG_RELEASE] = min(rr + ksrval, 63)
        # key state
        ks = (keylive[c, ch] >> i) & 1
        if ks != op_key[c, k]:
            op_key[c, k] = ks
            if ks:
                if op_state[c, k] != EG_ATTACK:
                    op_state[c, k] = EG_ATTACK
                    op_phase[c, k] = 0
                    if op_rate[c, k, EG_ATTACK] >= EG_ATTACK_FULL:
                        op_att[c, k] = 0
            else:
                if op_state[c, k] < EG_RELEASE:
                    op_state[c, k] = EG_RELEASE


@njit(cache=True)
def _op_out(c, k, phase_in, op_att, op_tl):
    att = op_att[c, k]
    if att > EG_QUIET:
        return 0
    s = WAVE[phase_in & 1023]
    e = att + op_tl[c, k]
    if e > EG_MAX:
        e = EG_MAX
    v = (s & 0x7FFF) + (e << 2)
    r = POWER[v & 0xFF] >> (v >> 8)
    if s & 0x8000:
        return -r
    return r


@njit(cache=True)
def _clamp(v):
    if v > 32767:
        return 32767
    if v < -32768:
        return -32768
    return v


@njit(cache=True)
def _roundtrip_fp(v):
    if v < -32768:
        return -32768
    if v > 32767:
        return 32767
    scan = v ^ (v >> 31)
    scan &= 0x7FFF
    # count leading zeros of (scan << 17) in 32 bits = 15 - bitlength(scan)... compute directly
    n = 0
    while scan:
        n += 1
        scan >>= 1
    clz = 32 - (n + 17) if n > 0 else 32
    exponent = 7 - clz
    if exponent < 1:
        exponent = 1
    exponent -= 1
    mask = (1 << exponent) - 1
    return v & ~mask


@njit(cache=True)
def render_block(n, regs, op_phase, op_att, op_state, op_step, op_rate, op_sus, op_tl,
                 ch_fb, env_counter, ssg_cnt, ssg_state, noise_cnt, noise_state,
                 ssg_phase, fm_out, ssg_out, fm_mask, ssg_mask):
    """Render n FM samples for both chips into fm_out[n] and ssg_out[n] (raw units)."""
    for s in range(n):
        fm_total = 0
        ssg_total = 0.0
        for c in range(2):
            # ---------------- FM: clock (ymfm fm_engine::clock)
            ec = env_counter[c] + 1
            if (ec & 3) == 3:
                ec += 1
            ec &= 0xFFFFFFFF
            env_counter[c] = ec
            chip_out = 0
            for ch in range(3):
                ch_fb[c, ch, 0] = ch_fb[c, ch, 1]
                ch_fb[c, ch, 1] = ch_fb[c, ch, 2]
                for i in range(4):
                    k = ch * 4 + i
                    if (ec & 3) == 0:
                        st = op_state[c, k]
                        att = op_att[c, k]
                        if st == EG_ATTACK and att == 0:
                            st = EG_DECAY
                        if st == EG_DECAY and att >= op_sus[c, k]:
                            st = EG_SUSTAIN
                        op_state[c, k] = st
                        rate = op_rate[c, k, st]
                        shift = rate >> 2
                        cnt = ((ec >> 2) << shift) & 0xFFFFFFFF
                        if (cnt & 0x7FF) == 0:
                            pos = 11 if shift <= 11 else shift
                            idx = (cnt >> pos) & 7
                            inc = (INCT[rate] >> (4 * idx)) & 15
                            if st == EG_ATTACK:
                                if rate < EG_ATTACK_FULL:
                                    att += ((-(att + 1)) * inc) >> 4
                            else:
                                att += inc
                                if att >= 0x400:
                                    att = 0x3FF
                            op_att[c, k] = att
                    op_phase[c, k] = (op_phase[c, k] + op_step[c, k]) & 0xFFFFFFFF
                # ---------------- FM: output_4op
                b0 = regs[c, 0xB0 + ch]
                fb = (b0 >> 3) & 7
                alg = b0 & 7
                k0 = ch * 4
                opmod = 0
                if fb != 0:
                    opmod = (ch_fb[c, ch, 0] + ch_fb[c, ch, 1]) >> (10 - fb)
                o1 = _op_out(c, k0, (op_phase[c, k0] >> 10) + opmod, op_att, op_tl)
                ch_fb[c, ch, 2] = o1
                # algorithm wiring (ymfm s_algorithm_ops)
                if alg == 0:
                    o2 = _op_out(c, k0 + 1, (op_phase[c, k0 + 1] >> 10) + (o1 >> 1), op_att, op_tl)
                    o3 = _op_out(c, k0 + 2, (op_phase[c, k0 + 2] >> 10) + (o2 >> 1), op_att, op_tl)
                    res = _op_out(c, k0 + 3, (op_phase[c, k0 + 3] >> 10) + (o3 >> 1), op_att, op_tl)
                elif alg == 1:
                    o2 = _op_out(c, k0 + 1, (op_phase[c, k0 + 1] >> 10), op_att, op_tl)
                    o3 = _op_out(c, k0 + 2, (op_phase[c, k0 + 2] >> 10) + ((o1 + o2) >> 1), op_att, op_tl)
                    res = _op_out(c, k0 + 3, (op_phase[c, k0 + 3] >> 10) + (o3 >> 1), op_att, op_tl)
                elif alg == 2:
                    o2 = _op_out(c, k0 + 1, (op_phase[c, k0 + 1] >> 10), op_att, op_tl)
                    o3 = _op_out(c, k0 + 2, (op_phase[c, k0 + 2] >> 10) + (o2 >> 1), op_att, op_tl)
                    res = _op_out(c, k0 + 3, (op_phase[c, k0 + 3] >> 10) + ((o1 + o3) >> 1), op_att, op_tl)
                elif alg == 3:
                    o2 = _op_out(c, k0 + 1, (op_phase[c, k0 + 1] >> 10) + (o1 >> 1), op_att, op_tl)
                    o3 = _op_out(c, k0 + 2, (op_phase[c, k0 + 2] >> 10), op_att, op_tl)
                    res = _op_out(c, k0 + 3, (op_phase[c, k0 + 3] >> 10) + ((o2 + o3) >> 1), op_att, op_tl)
                elif alg == 4:
                    o2 = _op_out(c, k0 + 1, (op_phase[c, k0 + 1] >> 10) + (o1 >> 1), op_att, op_tl)
                    o3 = _op_out(c, k0 + 2, (op_phase[c, k0 + 2] >> 10), op_att, op_tl)
                    res = _op_out(c, k0 + 3, (op_phase[c, k0 + 3] >> 10) + (o3 >> 1), op_att, op_tl)
                    res = _clamp(res + o2)
                elif alg == 5:
                    o2 = _op_out(c, k0 + 1, (op_phase[c, k0 + 1] >> 10) + (o1 >> 1), op_att, op_tl)
                    o3 = _op_out(c, k0 + 2, (op_phase[c, k0 + 2] >> 10) + (o1 >> 1), op_att, op_tl)
                    res = _op_out(c, k0 + 3, (op_phase[c, k0 + 3] >> 10) + (o1 >> 1), op_att, op_tl)
                    res = _clamp(res + o2)
                    res = _clamp(res + o3)
                elif alg == 6:
                    o2 = _op_out(c, k0 + 1, (op_phase[c, k0 + 1] >> 10) + (o1 >> 1), op_att, op_tl)
                    o3 = _op_out(c, k0 + 2, (op_phase[c, k0 + 2] >> 10), op_att, op_tl)
                    res = _op_out(c, k0 + 3, (op_phase[c, k0 + 3] >> 10), op_att, op_tl)
                    res = _clamp(res + o2)
                    res = _clamp(res + o3)
                else:
                    o2 = _op_out(c, k0 + 1, (op_phase[c, k0 + 1] >> 10), op_att, op_tl)
                    o3 = _op_out(c, k0 + 2, (op_phase[c, k0 + 2] >> 10), op_att, op_tl)
                    res = _op_out(c, k0 + 3, (op_phase[c, k0 + 3] >> 10), op_att, op_tl)
                    res = _clamp(res + o1)
                    res = _clamp(res + o2)
                    res = _clamp(res + o3)
                if (fm_mask >> (c * 3 + ch)) & 1:
                    chip_out += res
            fm_total += _roundtrip_fp(chip_out)

            # ---------------- SSG: 4.5 clocks per FM sample, box-averaged
            nclk = 4
            ssg_phase[c] += SSG_CLOCKS_X2 - 8
            if ssg_phase[c] >= 2:
                ssg_phase[c] -= 2
                nclk = 5
            mixer = regs[c, 0x107]
            acc = 0
            for t in range(nclk):
                for ch in range(3):
                    period = regs[c, 0x100 + 2 * ch] | ((regs[c, 0x101 + 2 * ch] & 15) << 8)
                    ssg_cnt[c, ch] += 1
                    if ssg_cnt[c, ch] >= period:
                        ssg_state[c, ch] ^= 1
                        ssg_cnt[c, ch] = 0
                noise_cnt[c] += 1
                if (noise_cnt[c] >> 1) >= (regs[c, 0x106] & 31) and noise_cnt[c] != 1:
                    ns = noise_state[c]
                    ns ^= ((ns & 1) ^ ((ns >> 3) & 1)) << 17
                    noise_state[c] = ns >> 1
                    noise_cnt[c] = 0
                for ch in range(3):
                    if not (ssg_mask >> (c * 3 + ch)) & 1:
                        continue
                    noise_on = ((mixer >> (3 + ch)) & 1) | (noise_state[c] & 1)
                    tone_on = ((mixer >> ch) & 1) | ssg_state[c, ch]
                    if noise_on & tone_on:
                        vol = (regs[c, 0x108 + ch] & 15) * 2
                        if vol:
                            vol |= 1
                        acc += AMP[vol]
            ssg_total += acc / nclk
        fm_out[s] = fm_total
        ssg_out[s] = ssg_total


class YM2203Pair:
    """Both YM2203s of the Commando board. write(chip, reg, value), render(n)."""

    def __init__(self):
        # regs[c, 0x00-0xFF] = FM, regs[c, 0x100-0x10F] = SSG
        self.regs = np.zeros((2, 0x110), np.int64)
        self.latch = np.zeros(2, np.int64)
        self.addr = [0, 0]
        self.keylive = np.zeros((2, 3), np.int64)
        self.op_key = np.zeros((2, 12), np.int64)
        self.op_phase = np.zeros((2, 12), np.int64)
        self.op_att = np.full((2, 12), EG_MAX, np.int64)
        self.op_state = np.full((2, 12), EG_RELEASE, np.int64)
        self.op_step = np.zeros((2, 12), np.int64)
        self.op_rate = np.zeros((2, 12, 5), np.int64)
        self.op_sus = np.zeros((2, 12), np.int64)
        self.op_tl = np.zeros((2, 12), np.int64)
        self.ch_fb = np.zeros((2, 3, 3), np.int64)       # [0],[1] = history, [2] = feedback_in
        self.env_counter = np.zeros(2, np.int64)
        self.ssg_cnt = np.zeros((2, 3), np.int64)
        self.ssg_state = np.zeros((2, 3), np.int64)
        self.noise_cnt = np.zeros(2, np.int64)
        self.noise_state = np.ones(2, np.int64)
        self.ssg_phase = np.zeros(2, np.int64)
        self.fm_mask = 0x3F
        self.ssg_mask = 0x3F
        self.dirty = set()

    def write_reg(self, c, reg, v):
        v &= 0xFF
        if reg < 0x10:                       # SSG
            self.regs[c, 0x100 + reg] = v
            return
        if reg in (0x2D, 0x2E, 0x2F):
            return
        if (reg & 0xF0) == 0xA0:             # latched frequency pair
            if (reg & 3) == 3:
                return
            if reg & 4:
                self.latch[c] = v & 0x3F
            else:
                self.regs[c, reg] = v
                self.regs[c, reg | 4] = self.latch[c]
            self.dirty.add((c, reg & 3))
            return
        self.regs[c, reg] = v
        if reg == 0x28:
            ch = v & 3
            if ch == 3:
                return
            self.keylive[c, ch] = (v >> 4) & 15
            self._prepare(c, ch)
            return
        if 0x30 <= reg < 0xA0:
            self.dirty.add((c, reg & 3)) if (reg & 3) != 3 else None
        elif 0xB0 <= reg <= 0xB2:
            self.dirty.add((c, reg & 3))

    def _prepare(self, c, ch):
        self.dirty.discard((c, ch))
        _prepare_channel(self.regs, c, ch, self.keylive, self.op_key, self.op_step, self.op_rate,
                         self.op_sus, self.op_tl, self.op_state, self.op_att, self.op_phase)

    def render(self, n):
        for (c, ch) in list(self.dirty):
            self._prepare(c, ch)
        fm = np.zeros(n, np.float64)
        ssg = np.zeros(n, np.float64)
        render_block(n, self.regs, self.op_phase, self.op_att, self.op_state, self.op_step,
                     self.op_rate, self.op_sus, self.op_tl, self.ch_fb, self.env_counter,
                     self.ssg_cnt, self.ssg_state, self.noise_cnt, self.noise_state,
                     self.ssg_phase, fm, ssg, self.fm_mask, self.ssg_mask)
        # MAME: each output routed at 0.15, full scale 32768
        return 0.15 * fm / 32768.0, 0.15 * ssg / 32768.0
