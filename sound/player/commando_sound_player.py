#!/usr/bin/env python3
"""
COMMANDO (Capcom 1985) sound player.

Runs the original sound program (cm02.9f) on an emulated Z80 with two
emulated YM2203s (a port of ymfm, the core MAME uses), live, the way the
arcade board does. Pick a sound and it's sent to the board exactly as the
game sends it: effects play over the music, jingles pause the theme and
it resumes after, stoppers silence their slot.

    python commando_sound_player.py --roms path/to/commando.zip
    python commando_sound_player.py --roms commando.zip --wav out_dir   (export all as WAV)

Keys
    Up/Down, PgUp/PgDn   choose            Enter   send to the board
    Space                stop everything   R       reset the board
    1-6                  mute FM channel   7 / 8   mute SSG of chip 1 / chip 2
    W                    export selection as WAV               Esc  quit
"""
import argparse
import os
import sys
import threading
import time

import numpy as np

from commando_sound.catalog import CATALOG, EXPORT_SECONDS
from commando_sound.render import load_sound_rom, render, to_output_rate, write_wav


NOTE = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]


def note_name(hz):
    if hz <= 0:
        return "---"
    m = int(round(69 + 12 * np.log2(hz / 440.0)))
    return f"{NOTE[m % 12]}{m // 12 - 1}"


def safe_name(s):
    return "".join(ch if ch.isalnum() or ch in "_-" else "_" for ch in s).strip("_")


def export_wav(rom, entry, out_dir, seconds=None):
    codes, kind, label, desc, info = entry
    secs = seconds or EXPORT_SECONDS[kind]
    fm, ssg = render(rom, codes, secs)
    x = to_output_rate(fm + ssg) * 2.2
    x = np.tanh(x)
    # trim the tail once it falls below -54dB (keep 0.3s). Note: some one-shot
    # tunes leave notes hanging on purpose-free channels (the driver stops a
    # layer when its channel 0 ends), which then fade on their sustain rate.
    nz = np.nonzero(np.abs(x) > 0.002)[0]
    if len(nz):
        x = x[:min(len(x), nz[-1] + 13230)]
    os.makedirs(out_dir, exist_ok=True)
    name = f"{codes[0]:02X}_{safe_name(label)}.wav"
    path = os.path.join(out_dir, name)
    write_wav(path, x)
    return path


def export_all(rom, out_dir):
    for e in CATALOG:
        if e[1] == "stop":
            continue
        t = time.time()
        p = export_wav(rom, e, out_dir)
        print(f"{p}  ({time.time() - t:.1f}s)")


# ---------------------------------------------------------------------------- UI
def run_ui(rom):
    import pygame
    from commando_sound.device import PlayerAudio

    pygame.display.init()
    pygame.font.init()
    pygame.display.set_caption("COMMANDO sound board")
    W, H = 1000, 680
    screen = pygame.display.set_mode((W, H))
    clock = pygame.time.Clock()
    mono = pygame.font.SysFont("consolas,menlo,dejavusansmono,couriernew,monospace", 16)
    small = pygame.font.SysFont("consolas,menlo,dejavusansmono,couriernew,monospace", 13)
    big = pygame.font.SysFont("consolas,menlo,dejavusansmono,couriernew,monospace", 22, bold=True)

    board = PlayerAudio(rom)
    export_thread = None

    sel = 0
    top = 0
    rows = 30
    status = "Enter = send to the board.  Sounds layer exactly as in the game."
    last_sent = None
    COL = {"game": (255, 210, 90), "music": (120, 200, 255), "sfx": (140, 240, 140), "stop": (240, 120, 120)}

    def text(s, x, y, col=(220, 220, 220), f=None):
        screen.blit((f or mono).render(s, True, col), (x, y))

    def export_bg(entry):
        nonlocal status
        try:
            p = export_wav(rom, entry, "wav")
            status = f"saved {p}"
        except Exception as ex:          # keep the UI alive
            status = f"export failed: {ex}"

    try:
        running = True
        while running:
            for ev in pygame.event.get():
                if ev.type == pygame.QUIT:
                    running = False
                elif ev.type == pygame.KEYDOWN:
                    k = ev.key
                    if k == pygame.K_ESCAPE:
                        running = False
                    elif k == pygame.K_DOWN:
                        sel = min(len(CATALOG) - 1, sel + 1)
                    elif k == pygame.K_UP:
                        sel = max(0, sel - 1)
                    elif k == pygame.K_PAGEDOWN:
                        sel = min(len(CATALOG) - 1, sel + 10)
                    elif k == pygame.K_PAGEUP:
                        sel = max(0, sel - 10)
                    elif k in (pygame.K_RETURN, pygame.K_KP_ENTER):
                        codes = CATALOG[sel][0]
                        board.send(codes)
                        last_sent = CATALOG[sel]
                        status = "sent " + " then ".join(f"${c:02X}" for c in codes)
                    elif k == pygame.K_SPACE:
                        board.send([0x00, 0x2D])
                        status = "sent $00 (stop SFX) and $2D (stop music)"
                    elif k == pygame.K_r:
                        board.reset()
                        status = "board reset"
                    elif pygame.K_1 <= k <= pygame.K_6:
                        board.fm_mask ^= 1 << (k - pygame.K_1)
                    elif k == pygame.K_7:
                        board.ssg_mask ^= 0x07
                    elif k == pygame.K_8:
                        board.ssg_mask ^= 0x38
                    elif k == pygame.K_w:
                        if export_thread and export_thread.is_alive():
                            status = "WAV export still in progress"
                            continue
                        status = "exporting WAV..."
                        export_thread = threading.Thread(target=export_bg, args=(CATALOG[sel],), daemon=False)
                        export_thread.start()
            if sel < top:
                top = sel
            if sel >= top + rows:
                top = sel - rows + 1

            if board.failure:
                raise RuntimeError("Sound board stopped") from board.failure

            # ------------------------------------------------------------ draw
            screen.fill((14, 16, 22))
            text("COMMANDO  sound board", 16, 10, (255, 255, 255), big)
            text("cm02.9f on an emulated Z80 + 2 x YM2203 (ymfm port)", 330, 16, (150, 150, 160), small)
            y = 50
            for i in range(top, min(len(CATALOG), top + rows)):
                codes, kind, label, desc, info = CATALOG[i]
                if i == sel:
                    pygame.draw.rect(screen, (45, 55, 80), (10, y - 2, 430, 20))
                code_s = "+".join(f"{c:02X}" for c in codes)
                text(f"${code_s:<5} {label[:28]}", 16, y, COL[kind])
                y += 20
            # detail
            codes, kind, label, desc, info = CATALOG[sel]
            x0 = 460
            text(label, x0, 50, COL[kind], big)
            text(desc, x0, 80, (220, 220, 220), small)
            text(f"{kind}  -  {info}", x0, 98, (160, 160, 170), small)

            st = board.state()
            text(f"music layer playing: {st['layer'] or '-'}    latch ${st['latch']:02X}", x0, 130, (200, 200, 200))
            text("FM (music)", x0, 158, (120, 200, 255))
            for i, (hz, key, lvl) in enumerate(st["fm"]):
                yy = 180 + i * 22
                muted = not (board.fm_mask >> i) & 1
                col = (90, 90, 90) if muted else ((255, 255, 255) if key else (140, 140, 150))
                text(f"{i + 1} chip{i // 3 + 1}.{i % 3}  {note_name(hz) if key else '   ':4} {hz:7.1f}Hz", x0, yy, col)
                pygame.draw.rect(screen, (40, 40, 50), (x0 + 290, yy + 3, 200, 12))
                pygame.draw.rect(screen, (90, 170, 255) if not muted else (60, 60, 60),
                                 (x0 + 290, yy + 3, int(200 * lvl), 12))
            text("SSG (effects)", x0, 318, (140, 240, 140))
            for i, (hz, vol, tone, noise) in enumerate(st["ssg"]):
                yy = 340 + i * 22
                c = i // 3
                muted = not (board.ssg_mask >> i) & 1
                slot = st["slots"][c]
                on = vol > 0 and (tone or noise) and slot is not None
                col = (90, 90, 90) if muted else ((255, 255, 255) if on else (140, 140, 150))
                mode = ("T" if tone else "-") + ("N" if noise else "-")
                text(f"{'78'[c]} chip{c + 1}.{'ABC'[i % 3]}  {mode} vol {vol:2d} {hz:7.1f}Hz", x0, yy, col)
                pygame.draw.rect(screen, (40, 40, 50), (x0 + 290, yy + 3, 200, 12))
                if on and not muted:
                    pygame.draw.rect(screen, (120, 230, 120), (x0 + 290, yy + 3, int(200 * vol / 15), 12))
            text(f"active SFX slot  chip1: {st['slots'][0] if st['slots'][0] is not None else '-'}"
                 f"   chip2: {st['slots'][1] if st['slots'][1] is not None else '-'}", x0, 478, (170, 170, 170), small)

            # scope
            sx, sy, sw, sh = x0, 505, 520, 110
            pygame.draw.rect(screen, (24, 28, 36), (sx, sy, sw, sh))
            lc = board.last_chunk
            if len(lc) > 2:
                idx = np.linspace(0, len(lc) - 1, sw).astype(int)
                pts = [(sx + i, sy + sh // 2 - int(lc[j] * sh * 0.48)) for i, j in enumerate(idx)]
                pygame.draw.lines(screen, (120, 255, 160), False, pts, 1)

            text("Enter send   Space stop all   R reset   1-6 mute FM   7/8 mute SSG chip   W export WAV   Esc quit",
                 16, H - 46, (150, 150, 160), small)
            text(status, 16, H - 26, (255, 220, 140), small)
            pygame.display.flip()
            clock.tick(60)

    finally:
        board.close()
        pygame.quit()
        if export_thread:
            export_thread.join()


def main():
    ap = argparse.ArgumentParser(description="Commando sound player")
    ap.add_argument("--roms", default="commando.zip", help="MAME commando.zip, a folder, or cm02.9f")
    ap.add_argument("--wav", metavar="DIR", help="export every sound to WAV files in DIR and exit")
    a = ap.parse_args()
    if not os.path.exists(a.roms):
        sys.exit(f"ROM not found: {a.roms}  (use --roms path/to/commando.zip)")
    rom = load_sound_rom(a.roms)
    if a.wav:
        export_all(rom, a.wav)
        return
    try:
        import pygame  # noqa: F401
    except ImportError:
        sys.exit("pygame is needed for the player:  pip install -r requirements.txt")
    run_ui(rom)


if __name__ == "__main__":
    main()
