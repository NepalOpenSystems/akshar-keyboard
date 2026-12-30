"""The file the phones load must give the same answers as the model it was made from."""

from pathlib import Path

import numpy as np
import pytest
import torch
from ai_edge_litert.interpreter import Interpreter

from make import examples, export_typing, random_model
from xlit import Shape

HIDDEN = -1e4


@pytest.fixture(scope="session")
def out(tmp_path_factory: pytest.TempPathFactory) -> Path:
    out = tmp_path_factory.mktemp("model")
    export_typing(out)
    return out


@pytest.fixture(scope="session")
def inputs() -> tuple[dict, dict]:
    rng = np.random.default_rng(0)
    encoder, decoder = examples(Shape())
    encoder["letters"] = torch.from_numpy(rng.integers(4, 30, encoder["letters"].shape, np.int32))
    encoder["mask"][..., 9:] = HIDDEN
    decoder["letter"] = torch.from_numpy(rng.integers(4, 790, decoder["letter"].shape, np.int32))
    decoder["place"][0] = 3
    for name in ("past", "cross"):
        decoder[name] = torch.from_numpy(rng.standard_normal(decoder[name].shape, np.float32))
    decoder["past_mask"][..., 3:-1] = HIDDEN
    return encoder, decoder


@pytest.mark.parametrize("index", [0, 1], ids=["encoder", "decoder"])
def test_same_answers(out: Path, inputs: tuple[dict, dict], index: int) -> None:
    model, given = random_model()[index], inputs[index]
    with torch.no_grad():
        expected = model(**given)
    expected = expected if isinstance(expected, tuple) else (expected,)
    runner = Interpreter(str(out / f"{('encoder', 'decoder')[index]}.tflite")).get_signature_runner()
    got = runner(**{name: value.numpy() for name, value in given.items()})
    for want in expected:
        same = [
            np.corrcoef(want.numpy().ravel(), x.ravel())[0, 1] for x in got.values() if x.shape == want.shape
        ]
        assert max(same) > 0.99
