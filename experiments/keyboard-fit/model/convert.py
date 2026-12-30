"""Converts words with out/, the way the keyboards do. Usage: convert.py namaste kathmandu ..."""

import sys
from pathlib import Path

import numpy as np
from ai_edge_litert.interpreter import Interpreter

OUT = Path(__file__).parent / "out"
START, PAD, END, UNKNOWN = range(4)
HIDDEN = -1e4


class Converter:
    def __init__(self, out: Path = OUT) -> None:
        self.source = {x: i for i, x in enumerate((out / "source.txt").read_text("utf-8").split("\n"))}
        self.target = (out / "target.txt").read_text("utf-8").split("\n")
        self.models = [Interpreter(str(out / f"{name}.tflite")) for name in ("encoder", "decoder")]
        self.encoder, self.decoder = (model.get_signature_runner() for model in self.models)
        self.shape = self.decoder.get_input_details()["past"]["shape"]

    def __call__(self, word: str) -> list[str]:
        width, longest = self.shape[2], self.shape[4]
        ids = [self.source.get(x, UNKNOWN) for x in word] + [END]
        letters = np.full((1, longest), PAD, np.int32)
        letters[0, : len(ids)] = ids
        mask = np.full((1, 1, 1, longest), HIDDEN, np.float32)
        mask[..., : len(ids)] = 0
        cross = self.encoder(letters=letters, mask=mask)["output_0"]
        past, past_mask = (
            np.zeros(self.shape, np.float32),
            np.full((1, 1, 1, longest + 1), HIDDEN, np.float32),
        )
        past_mask[..., -1] = 0
        guesses = [([], 0.0, False)] * width
        for step in range(longest):
            result = self.decoder(
                letter=np.array([[guess[-1] if guess else END] for guess, _, _ in guesses], np.int32),
                place=np.array([step], np.int32),
                past=past,
                cross=cross,
                past_mask=past_mask,
                cross_mask=mask,
            )
            past[:, :, :, :, step] = result["output_1"][:, :, :, :, 0]
            past_mask[..., step] = 0
            found = []
            for row, (guess, total, done) in enumerate(guesses[: 1 if step == 0 else width]):
                if done:
                    found.append((total, row, guess, True))
                    continue
                scores = result["output_0"][row]
                for i in np.argpartition(-scores, width)[:width]:
                    ended = i == END
                    found.append((total + scores[i], row, guess if ended else [*guess, i], ended))
            found = sorted(found, key=lambda x: -x[0])[:width]
            guesses = [(guess, total, done) for total, _, guess, done in found]
            past = past[:, :, [row for _, row, _, _ in found]]
            if all(done for _, _, done in guesses):
                break
        return ["".join(self.target[i] for i in guess) for guess, _, _ in guesses]


if __name__ == "__main__":
    convert = Converter()
    for word in sys.argv[1:]:
        print(word, *convert(word))
