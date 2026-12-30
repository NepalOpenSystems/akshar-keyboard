"""Writes the model files that the keyboards load to out/. README.md tells where their sources come from.

Usage: make.py --indicxlit ZIP --shrota FOLDER

Without --indicxlit the typing model gets random weights: right for memory and speed, but its words mean nothing.
Without --shrota no speech model and no word list are made.
"""

import hashlib
from argparse import ArgumentParser
from pathlib import Path

import litert_torch
import torch
from litert_torch.generative.quantize import quant_recipes

import indicxlit
import speech
import words
from convert import OUT, Converter
from xlit import Decoder, Encoder, Shape

SHROTA = {
    "model.stream.int8.onnx": "577a757f7f1494ff396693cb10510aa68a1e0a31bdd3f7f95388eef5cfbb23ff",
    "tokenizer.json": "7315937d74e8b56b093c341907a2280f6088a7028d364d28365430b6e58b15de",
    "cmvn.json": "3f012f6f932cdd9c3c4a259e239ae7002c4584d0352e7924656d4454c572e04c",
    "lm.bin.gz": "badd22e49f73cf29394c948e0ce9e260b278dec021d5481b0379d0da244ca19b",
}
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


def export_typing(out: Path, archive: Path | None = None) -> None:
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
    parser = ArgumentParser(description="Writes the model files that the keyboards load to out/")
    parser.add_argument("--indicxlit", type=Path, metavar="ZIP")
    parser.add_argument("--shrota", type=Path, metavar="FOLDER")
    given = parser.parse_args()
    (OUT / "expected.txt").unlink(missing_ok=True)
    export_typing(OUT, given.indicxlit)
    if given.indicxlit:
        write_expected(OUT)
    if given.shrota:
        for name, digest in SHROTA.items():
            if hashlib.sha256((given.shrota / name).read_bytes()).hexdigest() != digest:
                parser.error(f"{name} is not the file that this was written for")
        speech.export(given.shrota, OUT)
        words.export(given.shrota / "lm.bin.gz", OUT)
    for file in sorted(OUT.iterdir()):
        print(f"{file.name}: {file.stat().st_size / 1e6:.2f} MB")
