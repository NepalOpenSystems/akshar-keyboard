"""Reads IndicXlit's published English to Indic model into ours. It is MIT licensed, by AI4Bharat.

https://github.com/AI4Bharat/IndicXlit/releases/download/v1.0/indicxlit-en-indic-v1.0.zip
"""

import hashlib
import io
import zipfile
from argparse import Namespace
from pathlib import Path

import torch

from xlit import Decoder, Encoder, Shape

SHA256 = "31dabc448c14dfac03015763d35cc4c895d8ee2b831fe23c64a5c5aea4f169ca"
SPECIAL = ["<start>", "<pad>", "<end>", "<unknown>"]
# In the order of IndicXlit's lang_list.txt, which fairseq adds after the letters.
LANGUAGES = [
    "en",
    "as",
    "bn",
    "brx",
    "gom",
    "gu",
    "hi",
    "kn",
    "ks",
    "mai",
    "ml",
    "mni",
    "mr",
    "ne",
    "or",
    "pa",
    "sa",
    "sd",
    "si",
    "ta",
    "te",
    "ur",
]

NAMES = {
    "self_attn.": "attention.",
    "encoder_attn.": "cross.",
    "k_proj": "key",
    "v_proj": "value",
    "q_proj": "query",
    "out_proj": "out",
    "self_attn_layer_norm": "attention_norm",
    "encoder_attn_layer_norm": "cross_norm",
    "final_layer_norm": "feed_forward_norm",
    "fc1": "feed_forward.up",
    "fc2": "feed_forward.down",
    "embed_tokens": "letters",
    "layernorm_embedding": "start_norm",
    "layer_norm": "norm",
    "output_projection": "scores",
}


def renamed(name: str) -> str:
    for old, new in NAMES.items():
        if old in name:
            name = name.replace(old, new)
            if new.endswith("_norm") or new == "start_norm":
                break
    return name


def letters(text: str) -> list[str]:
    return SPECIAL + [line.split(" ")[0] for line in text.splitlines()] + [f"__{x}__" for x in LANGUAGES]


def read(path: Path) -> tuple[Encoder, Decoder, list[str], list[str], Shape]:
    if hashlib.sha256(path.read_bytes()).hexdigest() != SHA256:
        raise ValueError(f"{path} is not IndicXlit v1.0")
    with zipfile.ZipFile(path) as file:
        source = letters(file.read("corpus-bin/dict.en.txt").decode())
        target = letters(file.read("corpus-bin/dict.ne.txt").decode())
        # The training settings are a plain Namespace. Nothing else in the file may run code.
        with torch.serialization.safe_globals([Namespace]):
            weights = torch.load(io.BytesIO(file.read("transformer/indicxlit.pt")), weights_only=True)[
                "model"
            ]

    shape = Shape(source_letters=len(source), target_letters=len(target), language=source.index("__ne__"))
    decoder = Decoder(shape)
    encoder = Encoder(shape, decoder)
    for prefix, model in (("encoder.", encoder), ("decoder.", decoder)):
        ours = {
            renamed(name.removeprefix(prefix)): value
            for name, value in weights.items()
            if name.startswith(prefix) and not name.endswith(("version", "_float_tensor"))
        }
        missing, extra = model.load_state_dict(ours, strict=False)
        # The encoder borrows the decoder's cross attention, and the places are worked out, not learned.
        missing = [name for name in missing if not name.startswith(("cross.", "places."))]
        if missing or extra:
            raise ValueError(f"weights do not match: missing {missing}, extra {extra}")
    return encoder.eval(), decoder.eval(), source, target, shape
