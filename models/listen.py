"""Writes down Nepali speech with out/speech.tflite, the way the apps do. Usage: listen.py RECORDING.wav ..."""

import sys
import wave
from pathlib import Path

import numpy as np
from ai_edge_litert.interpreter import Interpreter

OUT = Path(__file__).parent / "out"
RATE, WINDOW, HOP, MELS, FRAMES = 16000, 400, 160, 80, 32


def mel_filters() -> np.ndarray:
    """Triangles from 20 to 7600 Hz, (mels, frequencies)."""
    low, high = (2595 * np.log10(1 + f / 700) for f in (20, 7600))
    edges = 700 * 10 ** (np.linspace(low, high, MELS + 2) / 2595) - 700
    bins = np.linspace(0, RATE / 2, WINDOW // 2 + 1)
    left, middle, right = (edges[i : i + MELS, None] for i in range(3))
    rise, fall = (bins - left) / (middle - left), (right - bins) / (right - middle)
    return np.maximum(0, np.minimum(rise, fall)) * 2 / (right - left)


def features(samples: np.ndarray, norm: np.ndarray) -> np.ndarray:
    """Each frame hears only what came before it, so 240 zeros stand in for the past."""
    padded = np.concatenate([np.zeros(WINDOW - HOP), samples])
    frames = np.lib.stride_tricks.sliding_window_view(padded, WINDOW)[::HOP]
    hann = 0.5 - 0.5 * np.cos(2 * np.pi * np.arange(WINDOW) / WINDOW)
    power = np.abs(np.fft.rfft(frames * hann)) ** 2
    mean, deviation = norm
    return ((np.log(np.maximum(power @ mel_filters().T, 1e-10)) - mean) / deviation).astype(np.float32)


class Listener:
    def __init__(self, out: Path = OUT) -> None:
        self.model = Interpreter(str(out / "speech.tflite"))
        self.run = self.model.get_signature_runner()
        self.given = self.run.get_input_details()
        self.norm = np.fromfile(out / "speech_norm.bin", "<f4").reshape(2, MELS)
        self.pieces = (out / "speech_pieces.txt").read_text("utf-8").splitlines()

    def scores(self, samples: np.ndarray) -> np.ndarray:
        """Log scores, (steps, pieces). One step is 40 ms."""
        heard = features(samples, self.norm)
        short = -len(heard) % FRAMES
        heard = np.concatenate([heard, np.repeat(self.silence()[None], short, 0)])
        kept = {
            name: np.zeros(x["shape"], np.float32)
            for name, x in self.given.items()
            if name.startswith("cache")
        }
        result = []
        for i in range(0, len(heard), FRAMES):
            offset = np.array([i // 4], np.int32)
            outputs = self.run(feats=heard[None, i : i + FRAMES], offset=offset, **kept)
            values = [outputs[f"output_{n}"] for n in range(6)]
            result.append(values[0][0])
            kept = dict(
                zip(["cache_k", "cache_v", "cache_conv", "cache_sub1", "cache_sub2"], values[1:], strict=True)
            )
        return np.concatenate(result)

    def silence(self) -> np.ndarray:
        return ((np.log(1e-10) - self.norm[0]) / self.norm[1]).astype(np.float32)

    def __call__(self, samples: np.ndarray) -> str:
        best = self.scores(samples).argmax(-1)
        kept = [x for i, x in enumerate(best) if x != 0 and (i == 0 or x != best[i - 1])]
        return "".join(self.pieces[x] for x in kept).replace("▁", " ").strip()


def read(path: Path) -> np.ndarray:
    with wave.open(str(path)) as file:
        assert (file.getframerate(), file.getnchannels(), file.getsampwidth()) == (RATE, 1, 2)
        return np.frombuffer(file.readframes(file.getnframes()), "<i2") / 32768


if __name__ == "__main__":
    listen = Listener()
    for path in sys.argv[1:]:
        print(Path(path).name, listen(read(Path(path))))
