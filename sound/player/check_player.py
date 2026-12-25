"""Check driver state and audio buffering without opening an audio device."""
import sys
from queue import Queue
from commando_sound.device import PlayerAudio
from commando_sound.render import load_sound_rom
from commando_sound.z80run import Z80
from commando_sound.catalog import CATALOG


def check(rom):
    cpu = Z80(rom)
    cpu.boot()

    def send(code):
        cpu.latch = code
        for _ in range(4):
            cpu.irq()

    send(0xff)
    send(0x15)
    send(3)
    send(4)
    assert all(cpu.m[a] for a in (0x4540, 0x4520, 0x4600))
    waiting = cpu.m[0x4520:0x4540]
    for _ in range(10):
        send(0xff)
    assert cpu.m[0x4540] and cpu.m[0x4520:0x4540] == waiting
    send(0x16)
    assert cpu.m[0x4520:0x4540] != waiting
    send(0x10)
    send(0x0e)
    assert cpu.m[0x4560]
    send(0x19)
    assert not cpu.m[0x4560]
    send(0x20)
    send(0x21)
    assert cpu.m[0x4300] and cpu.m[0x4100]
    for code in next(entry[0] for entry in CATALOG if entry[2] == "Player death"):
        send(code)
    assert cpu.m[0x4300] and not cpu.m[0x4100]
    singles = {codes[0] for codes, *_ in CATALOG if len(codes) == 1}
    assert singles == set(range(0x1c)) | set(range(0x20, 0x2e))
    for code in sorted(singles):
        send(0xff)
        send(code)
    print(len(singles), "command IDs checked")

    audio = PlayerAudio.__new__(PlayerAudio)
    audio.paused = False
    audio.tail = b""
    audio.underruns = 0
    audio.out = Queue()
    data = bytes(range(256)) * 32
    for start in range(0, len(data), 2956):
        audio.out.put(memoryview(data[start:start+2956]))
    result = bytearray()
    for _ in range(4):
        buf = bytearray(2048)
        audio._fill(None, buf)
        result.extend(buf)
    assert result == data and not audio.tail and audio.underruns == 0
    print("Audio buffer boundaries checked")


if __name__ == "__main__":
    check(load_sound_rom(sys.argv[1] if len(sys.argv) > 1 else "commando.zip"))
