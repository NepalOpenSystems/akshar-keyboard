"""Checks that one byte per weight writes the same words as IndicXlit at full precision.

Usage: check_indicxlit.py INDICXLIT_ZIP, after make_model.py INDICXLIT_ZIP
"""

import sys
from pathlib import Path

import numpy as np
import torch

import indicxlit
from convert import Converter
from make_model import WORDS


class Exact:
    """Stands in for the converted model's runner, at full precision."""

    def __init__(self, model: torch.nn.Module) -> None:
        self.model = model

    @torch.inference_mode()
    def __call__(self, **given: np.ndarray) -> dict[str, np.ndarray]:
        result = self.model(**{name: torch.from_numpy(value) for name, value in given.items()})
        result = result if isinstance(result, tuple) else (result,)
        return {f"output_{i}": value.numpy() for i, value in enumerate(result)}


if __name__ == "__main__":
    small, exact = Converter(), Converter()
    encoder, decoder, *_ = indicxlit.read(Path(sys.argv[1]))
    exact.encoder, exact.decoder = Exact(encoder), Exact(decoder)
    pairs = [(word, small(word), exact(word)) for word in WORDS.read_text("utf-8").split()]
    first = sum(a[0] == b[0] for _, a, b in pairs)
    print(
        f"{len(pairs)} words. Same first guess: {first}. Same four guesses: {sum(a == b for _, a, b in pairs)}"
    )
    for word, a, b in pairs:
        print(word, a[0], "" if a[0] == b[0] else f"(full precision: {b[0]})")
