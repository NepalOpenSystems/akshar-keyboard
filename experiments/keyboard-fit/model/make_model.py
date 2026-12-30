"""Writes out/encoder.tflite and out/decoder.tflite, one byte per weight, and the letters they use.

Usage: make_model.py                  random weights: right for memory and speed, but the words mean nothing
       make_model.py INDICXLIT_ZIP    IndicXlit's weights, which write real Nepali
"""

import sys
from pathlib import Path

import litert_torch
import torch
from litert_torch.generative.quantize import quant_recipes

import indicxlit
from convert import OUT, Converter
from xlit import Decoder, Encoder, Shape

WORDS = Path(__file__).parent / "words.txt"


def random_model() -> tuple[Encoder, Decoder, list[str], list[str], Shape]:
    torch.manual_seed(0)
    shape = Shape()
    decoder = Decoder(shape)
    source = indicxlit.SPECIAL + list("abcdefghijklmnopqrstuvwxyz")
    count = shape.target_letters - len(indicxlit.SPECIAL)
    target = indicxlit.SPECIAL + [chr(0x0905 + i % 73) for i in range(count)]
    return Encoder(shape, decoder).eval(), decoder.eval(), source, target, shape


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


def export(out: Path, archive: Path | None = None) -> None:
    out.mkdir(parents=True, exist_ok=True)
    encoder, decoder, source, target, shape = indicxlit.read(archive) if archive else random_model()
    recipe = quant_recipes.full_dynamic_recipe()
    for name, model, example in zip(("encoder", "decoder"), (encoder, decoder), examples(shape), strict=True):
        converted = litert_torch.convert(model, sample_kwargs=example, quant_config=recipe)
        converted.export(str(out / f"{name}.tflite"))
    (out / "source.txt").write_text("\n".join(source) + "\n", encoding="utf-8")
    (out / "target.txt").write_text("\n".join(target) + "\n", encoding="utf-8")


def write_expected(out: Path) -> None:
    """Real guesses, a word and then its guesses on each line, for the keyboards' tests to compare with."""
    convert = Converter(out)
    lines = ["\t".join([word, *convert(word)]) for word in WORDS.read_text("utf-8").split()]
    (out / "expected.txt").write_text("\n".join(lines) + "\n", encoding="utf-8")


if __name__ == "__main__":
    archive = Path(sys.argv[1]) if len(sys.argv) > 1 else None
    (OUT / "expected.txt").unlink(missing_ok=True)
    export(OUT, archive)
    if archive:
        write_expected(OUT)
    for file in sorted(OUT.iterdir()):
        print(f"{file.name}: {file.stat().st_size / 1e6:.2f} MB")
