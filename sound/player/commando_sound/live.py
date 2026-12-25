"""
A live Commando sound board: the real sound program running continuously in
a background thread, fed commands the way the main CPU feeds them (one per
video frame through the latch, $FF otherwise). Audio comes out as a stream
of short stereo int16 chunks at 44.1kHz.
"""
import collections
import queue
import threading

import numpy as np

from .render import SoundBoard, FRAME_RATE
from .ym2203 import FM_RATE, YM2203Pair

OUT_RATE = 44100


class StreamResampler:
    """Linear interpolation 41,666.67 Hz -> 44,100 Hz, continuous across chunks."""

    def __init__(self, rate_in=FM_RATE, rate_out=OUT_RATE):
        self.step = rate_in / rate_out
        self.pos = 0.0               # position of the next output sample, in input samples
        self.prev = 0.0              # last input sample of the previous chunk (index -1)

    def process(self, x):
        buf = np.concatenate(([self.prev], x))       # buf[0] is input index -1
        n = len(x)
        # output sample positions p (relative to x[0]) with p < n-1 so p+1 exists
        last = n - 1
        if self.pos > last:
            self.pos -= n
            self.prev = x[-1]
            return np.zeros(0)
        cnt = int(np.floor((last - self.pos) / self.step)) + 1
        p = self.pos + np.arange(cnt) * self.step
        y = np.interp(p + 1.0, np.arange(n + 1), buf)
        self.pos = p[-1] + self.step - n
        self.prev = x[-1]
        return y


class LiveBoard:
    def __init__(self, rom, chunk_frames=6, ahead_chunks=3, gain=2.2, out_rate=OUT_RATE, channels=2):
        self.rom = rom
        self.out_rate = out_rate
        self.channels = channels
        self.chunk_frames = chunk_frames
        self.gain = gain
        self.pending = collections.deque()
        self.out = queue.Queue(maxsize=ahead_chunks)
        self.fm_mask = 0x3F
        self.ssg_mask = 0x3F
        self.lock = threading.Lock()
        self.running = False
        self.last_chunk = np.zeros(1024)
        # Idle ticks compile the mixer but do not touch the FM key-on path.
        # Prime the latter on a disposable chip before SDL requests audio.
        YM2203Pair().write_reg(0, 0x28, 0)
        self._reset_board()

    def _reset_board(self):
        self.board = SoundBoard(self.rom)
        for _ in range(3):
            self.board.frame(0xFF)
        self.res = StreamResampler(rate_out=self.out_rate)

    # ------------------------------------------------------------ control
    def send(self, codes):
        """Queue command codes; they go out on consecutive frames."""
        with self.lock:
            self.pending.extend(codes)

    def reset(self):
        with self.lock:
            self.pending.clear()
            self.pending.append("RESET")

    def start(self):
        self.running = True
        self.thread = threading.Thread(target=self._run, daemon=True)
        self.thread.start()

    def stop(self):
        self.running = False

    # ------------------------------------------------------------ thread
    def render_chunk(self):
        parts = []
        for _ in range(self.chunk_frames):
            with self.lock:
                code = self.pending.popleft() if self.pending else 0xFF
            if code == "RESET":
                self._reset_board()
                code = 0xFF
            self.board.ym.fm_mask = self.fm_mask
            self.board.ym.ssg_mask = self.ssg_mask
            fm, ssg = self.board.frame(code)
            parts.append(fm + ssg)
        x = np.concatenate(parts) * self.gain
        y = self.res.process(x)
        y = np.tanh(y)                                   # gentle safety limiter
        pcm = (y * 32000).astype(np.int16)
        if self.channels == 1:
            stereo = np.ascontiguousarray(pcm)
        else:
            stereo = np.ascontiguousarray(np.repeat(pcm[:, None], self.channels, axis=1))
        self.last_chunk = y
        return stereo

    def _run(self):
        while self.running:
            stereo = self.render_chunk()
            while self.running:
                try:
                    self.out.put(stereo, timeout=0.1)
                    break
                except queue.Full:
                    continue

    def get_chunk(self):
        try:
            return self.out.get_nowait()
        except queue.Empty:
            return None

    # ------------------------------------------------------------ inspection
    def state(self):
        """Snapshot of what the hardware is doing, for display."""
        b = self.board
        m = b.cpu.m
        ym = b.ym
        layer = 0
        for L in (4, 3, 2, 1):
            if m[0x4000 + L * 0x100]:
                layer = L
                break
        fm = []
        for c in range(2):
            for ch in range(3):
                bf = ((int(ym.regs[c, 0xA4 + ch]) & 0x3F) << 8) | int(ym.regs[c, 0xA0 + ch])
                blk, fnum = bf >> 11, bf & 0x7FF
                hz = fnum * FM_RATE * (2 ** blk) / 2 ** 21
                key = int(ym.keylive[c, ch]) != 0
                # loudness of the loudest carrier-ish operator (lowest attenuation)
                att = int(min(ym.op_att[c, ch * 4 + i] + ym.op_tl[c, ch * 4 + i] for i in range(4)))
                fm.append((hz, key, max(0.0, 1.0 - att / 1023.0)))
        ssg = []
        for c in range(2):
            mixer = int(ym.regs[c, 0x107])
            for ch in range(3):
                per = int(ym.regs[c, 0x100 + 2 * ch]) | ((int(ym.regs[c, 0x101 + 2 * ch]) & 15) << 8)
                vol = int(ym.regs[c, 0x108 + ch]) & 15
                tone = not (mixer >> ch) & 1
                noise = not (mixer >> (3 + ch)) & 1
                hz = 93750.0 / per if per else 0.0
                ssg.append((hz, vol, tone, noise))
        slots = []
        for base in (0x4500, 0x4600):
            act = [i for i in range(4) if m[base + i * 0x20]]
            slots.append(max(act) if act else None)
        return {"layer": layer, "fm": fm, "ssg": ssg, "slots": slots,
                "latch": m[0x4001], "tick": m[0x4000]}
