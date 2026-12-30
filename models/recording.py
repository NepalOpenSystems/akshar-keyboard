"""Makes the larger speech model, which writes the final text, as out/recording.onnx. The app downloads it.

It is AI4Bharat's Nepali IndicConformer (MIT), from the ONNX files that OpenVoiceOS made. Changes: the weights of its
products take one byte each. Making the other weights smaller too gives more wrong words.
"""

from pathlib import Path

from onnxruntime.quantization import QuantType, quantize_dynamic


def export(folder: Path, out: Path) -> None:
    quantize_dynamic(
        folder / "model.onnx",
        out / "recording.onnx",
        op_types_to_quantize=["MatMul"],
        weight_type=QuantType.QInt8,
    )
    pieces = [
        line.rsplit(" ", 1)[0] for line in (folder / "vocab.txt").read_text("utf-8").split("\n") if line
    ]
    assert pieces.pop() == "<blk>"
    (out / "recording_pieces.txt").write_text("\n".join(pieces) + "\n", encoding="utf-8")
