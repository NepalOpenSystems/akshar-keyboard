"""Writes out/encoder.tflite and out/decoder.tflite, one byte per weight, and the letters they use.

The weights are random. Memory and speed depend on the shape, not on what the model has learned, so this is
enough to measure both. The words that come out mean nothing.
"""

from pathlib import Path

import litert_torch
import torch
from litert_torch.generative.quantize import quant_recipes

from xlit import Decoder, Encoder, Shape

OUT = Path(__file__).parent / "out"


def build(shape: Shape) -> tuple[Encoder, Decoder]:
    torch.manual_seed(0)
    decoder = Decoder(shape).eval()
    return Encoder(shape, decoder).eval(), decoder


def examples(shape: Shape) -> tuple[dict[str, torch.Tensor], dict[str, torch.Tensor]]:
    side = shape.width // shape.heads
    mask = torch.zeros(1, 1, 1, shape.longest)
    return (
        {"letters": torch.zeros(1, shape.longest, dtype=torch.int32), "mask": mask},
        {
            "letter": torch.zeros(shape.guesses, 1, dtype=torch.int32),
            "place": torch.zeros(1, dtype=torch.int32),
            "past": torch.zeros(shape.layers, 2, shape.guesses, shape.heads, shape.longest, side),
            "cross": torch.zeros(shape.layers, 2, shape.heads, shape.longest, side),
            "past_mask": torch.zeros(1, 1, 1, shape.longest + 1),
            "cross_mask": mask,
        },
    )


def export(out: Path, shape: Shape) -> None:
    out.mkdir(parents=True, exist_ok=True)
    recipe = quant_recipes.full_dynamic_recipe()
    for name, model, example in zip(("encoder", "decoder"), build(shape), examples(shape), strict=True):
        converted = litert_torch.convert(model, sample_kwargs=example, quant_config=recipe)
        converted.export(str(out / f"{name}.tflite"))

    latin = "abcdefghijklmnopqrstuvwxyz"
    devanagari = [chr(code) for code in range(0x0905, 0x094E)]
    special = ["<start>", "<pad>", "<end>", "<unknown>"]
    source = special + list(latin)
    target = special + [devanagari[i % len(devanagari)] for i in range(shape.target_letters - len(special))]
    (out / "source.txt").write_text("\n".join(source) + "\n", encoding="utf-8")
    (out / "target.txt").write_text("\n".join(target) + "\n", encoding="utf-8")


if __name__ == "__main__":
    export(OUT, Shape())
    for file in sorted(OUT.iterdir()):
        print(f"{file.name}: {file.stat().st_size / 1e6:.2f} MB")
