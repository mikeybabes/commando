"""
Render Commando sound commands to audio by running the real sound program.

Timing follows the board:
  * video: 6MHz / 384 / 262 -> 15,625 lines/s, 59.64 frames/s
  * sound IRQ on scanlines 44, 109, 175, 240 (PROM vtb5.6l)
  * the main CPU writes the latch once a frame (vblank, scanline 240);
    $FF when its sound buffer is empty
The Z80 runs one IRQ handler at each IRQ; its YM2203 writes go straight into
the chip model, which then renders the exact number of samples up to the
next IRQ (2.667 FM samples per scanline at 41,666.67 Hz).
"""
import zipfile
import os
import numpy as np

from .z80run import Z80
from .ym2203 import YM2203Pair, FM_RATE

LINES_PER_FRAME = 262
LINE_RATE = 15625.0
IRQ_LINES = (44, 109, 175, 240)
SAMPLES_PER_LINE = FM_RATE / LINE_RATE
FRAME_RATE = LINE_RATE / LINES_PER_FRAME


def load_sound_rom(path):
    """cm02.9f from a MAME commando.zip, a folder, or the file itself."""
    if os.path.isdir(path):
        path = os.path.join(path, "cm02.9f")
    if path.lower().endswith(".zip"):
        with zipfile.ZipFile(path) as z:
            for n in z.namelist():
                if os.path.basename(n).lower() == "cm02.9f" and "/" not in n.strip("/"):
                    return z.read(n)
            for n in z.namelist():
                if os.path.basename(n).lower() == "cm02.9f":
                    return z.read(n)
        raise FileNotFoundError("cm02.9f not found in " + path)
    with open(path, "rb") as f:
        return f.read()


class SoundBoard:
    """Sound CPU + two YM2203s, stepped one video frame at a time."""

    def __init__(self, rom):
        self.cpu = Z80(rom)
        self.ym = YM2203Pair()
        self.cpu.on_ym = self.ym.write_reg
        self.cpu.boot()
        self.frac = 0.0
        self.line = 0                 # scanline of the next event, absolute

    def frame(self, latch_value):
        """Advance one video frame; the main CPU's latch write happens at line 240."""
        fm_parts, ssg_parts = [], []
        prev = 0
        # events in this frame in line order: IRQ 44, IRQ 109, IRQ 175, latch+IRQ 240
        for ln in IRQ_LINES:
            n_lines = ln - prev
            self.frac += n_lines * SAMPLES_PER_LINE
            n = int(self.frac)
            self.frac -= n
            if n:
                fm, ssg = self.ym.render(n)
                fm_parts.append(fm)
                ssg_parts.append(ssg)
            if ln == 240:
                self.cpu.latch = latch_value
            self.cpu.irq()
            prev = ln
        n_lines = LINES_PER_FRAME - prev
        self.frac += n_lines * SAMPLES_PER_LINE
        n = int(self.frac)
        self.frac -= n
        if n:
            fm, ssg = self.ym.render(n)
            fm_parts.append(fm)
            ssg_parts.append(ssg)
        return np.concatenate(fm_parts), np.concatenate(ssg_parts)


def render(rom, commands, seconds, fm_mask=0x3F, ssg_mask=0x3F, progress=None, stop=None):
    """commands: list of codes sent on consecutive frames (like the game does,
    e.g. [0x20, 0x21] for SFX_INTRO).  Returns (fm, ssg) float arrays at FM_RATE."""
    board = SoundBoard(rom)
    board.ym.fm_mask, board.ym.ssg_mask = fm_mask, ssg_mask
    for _ in range(3):                         # let the driver settle
        board.frame(0xFF)
    frames = int(seconds * FRAME_RATE)
    queue = list(commands)
    fm_all, ssg_all = [], []
    for f in range(frames):
        code = queue.pop(0) if queue else 0xFF
        fm, ssg = board.frame(code)
        fm_all.append(fm)
        ssg_all.append(ssg)
        if progress and f % 30 == 0:
            progress(f / frames)
        if stop is not None and stop():
            break
    return np.concatenate(fm_all), np.concatenate(ssg_all)


def to_output_rate(x, rate_out=44100):
    """Linear-interpolation resample from 41,666.67 Hz."""
    n_out = int(len(x) * rate_out / FM_RATE)
    t = np.arange(n_out) * (FM_RATE / rate_out)
    return np.interp(t, np.arange(len(x)), x)


def write_wav(path, x, rate=44100):
    import wave
    y = np.clip(x, -1.0, 1.0)
    pcm = (y * 32767).astype("<i2")
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(rate)
        w.writeframes(pcm.tobytes())
