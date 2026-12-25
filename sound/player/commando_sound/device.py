"""Feed the supplied live sound board from the player, paced by SDL audio requests."""
from zlib import crc32


from .live import LiveBoard, OUT_RATE
from .ym2203 import HAVE_NUMBA


class PlayerAudio(LiveBoard):
    def __init__(self, rom):
        if (len(rom) != 16384 or crc32(rom) != 0xF9CC4A74):
            raise ValueError("Expected World cm02.9f (CRC f9cc4a74).")
        if not HAVE_NUMBA:
            raise RuntimeError("Live audio needs Numba. Run python -m pip install -r requirements.txt")
        from pygame import _sdl2 as sdl

        super().__init__(rom, chunk_frames=1, ahead_chunks=3)
        self.paused = False
        self.failure = None
        self.underruns = 0
        self.tail = b""
        # Pre-fill before unpausing. SDL requests fixed blocks, while a board
        # frame produces a variable number of samples. Keep every excess byte.
        for _ in range(self.out.maxsize):
            self.out.put(self.render_chunk())
        sdl.init_subsystem(sdl.INIT_AUDIO)
        self.device = sdl.AudioDevice(None, False, OUT_RATE, sdl.AUDIO_S16,
                                      2, 512, 0, self._fill)
        self.start()
        self.device.pause(0)

    def _run(self):
        try:
            super()._run()
        except Exception as error:
            self.failure = error

    def _fill(self, device, stream):
        # The audio callback never waits for emulation or discards a partial frame.
        dest = memoryview(stream).cast("B")
        if self.paused:
            dest[:] = bytes(len(dest))
            return
        while len(self.tail) < len(dest):
            chunk = self.get_chunk()
            if chunk is None:
                self.underruns += 1
                break
            self.tail += chunk.tobytes()
        dest[:] = self.tail[:len(dest)].ljust(len(dest), b"\0")
        self.tail = self.tail[len(dest):]

    def send(self, commands):
        if self.failure is not None:
            raise RuntimeError(f"Sound board stopped: {self.failure}") from self.failure
        if commands:
            super().send(commands)

    def pause(self, paused):
        self.paused = paused

    def close(self):
        self.stop()
        self.device.close()
        self.thread.join()
