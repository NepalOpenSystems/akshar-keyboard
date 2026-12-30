"""Rebuilds Shrota Tiny v9, a small Nepali speech model, as out/speech.tflite.

Shrota is by Nikit Hamal (https://github.com/NikitHamal/asr), CC BY 4.0. Changes: converted from ONNX to LiteRT.

The published file is ONNX, which has no trustworthy runtime for iPhone. Its shapes are fixed and its constants
folded, and then each step is replayed in PyTorch, which LiteRT can convert. One run hears 320 ms.
"""

import json
from pathlib import Path

import litert_torch
import numpy as np
import onnx
import onnxsim
import torch
from litert_torch.generative.quantize import quant_recipes
from onnx import numpy_helper

FRAMES = 32
MELS = 80
CACHES = ["cache_k", "cache_v", "cache_conv", "cache_sub1", "cache_sub2"]


def simplified(model: Path) -> onnx.ModelProto:
    fixed, ok = onnxsim.simplify(onnx.load(model), overwrite_input_shapes={"feats": [1, FRAMES, MELS]})
    assert ok
    return fixed


def attributes(node: onnx.NodeProto) -> dict:
    return {a.name: onnx.helper.get_attribute_value(a) for a in node.attribute}


class Replay(torch.nn.Module):
    """Runs a simplified ONNX graph, with its one-byte products done in full precision."""

    def __init__(self, graph: onnx.GraphProto) -> None:
        super().__init__()
        self.nodes, self.fixed, weights = [], {}, {}
        for tensor in graph.initializer:
            weights[tensor.name] = numpy_helper.to_array(tensor)
        for node in graph.node:
            if node.op_type == "Constant":
                weights[node.output[0]] = numpy_helper.to_array(node.attribute[0].t)

        made_by = {name: node for node in graph.node for name in node.output}
        used_by = {}
        for node in graph.node:
            for name in node.input:
                used_by.setdefault(name, []).append(node)
        skipped = {"Constant", "DynamicQuantizeLinear", "MatMulInteger"}
        products = {}
        for node in graph.node:
            if node.op_type != "MatMulInteger":
                continue
            # x -> quantize -> product -> cast -> times (the scale of x times the weight's scale)
            source = made_by[node.input[0]].input[0]
            cast = used_by[node.output[0]][0]
            last = used_by[cast.output[0]][0]
            scales = made_by[next(x for x in last.input if x != cast.output[0])]
            scale = weights[next(x for x in scales.input if x in weights)]
            zero = weights[node.input[3]].astype(np.float32)
            name = f"{node.input[1]}_exact"
            weights[name] = (weights[node.input[1]].astype(np.float32) - zero) * scale
            products[last.output[0]] = (source, name)
            for old in (cast, scales):
                products[old.output[0]] = None

        for node in graph.node:
            if node.op_type in skipped or products.get(node.output[0], 0) is None:
                continue
            if node.output[0] in products:
                self.nodes.append(("MatMul", list(products[node.output[0]]), node.output[0], {}))
            else:
                self.nodes.append((node.op_type, list(node.input), node.output[0], attributes(node)))

        used = {name for _, inputs, _, _ in self.nodes for name in inputs}
        for i, name in enumerate(sorted(used & weights.keys())):
            value = weights[name]
            if value.dtype == np.float32 and value.size > 8:
                self.register_parameter(f"w{i}", torch.nn.Parameter(torch.tensor(value), requires_grad=False))
                self.fixed[name] = f"w{i}"
            else:
                self.fixed[name] = value
        self.outputs = [output.name for output in graph.output]

    def forward(
        self, feats: torch.Tensor, offset: torch.Tensor, **caches: torch.Tensor
    ) -> tuple[torch.Tensor, ...]:
        have = {"feats": feats, "offset": offset, **caches}

        def raw(name: str) -> np.ndarray | None:
            return self.fixed[name] if name else None

        def get(name: str) -> torch.Tensor:
            if name in have:
                return have[name]
            value = self.fixed[name]
            return getattr(self, value) if isinstance(value, str) else torch.tensor(value)

        for kind, names, out, at in self.nodes:
            have[out] = self.run_one(kind, names, at, get, raw)
        return tuple(have[name] for name in self.outputs if name != "new_offset")

    @staticmethod
    def run_one(kind, names, at, get, raw) -> torch.Tensor:
        x = get(names[0])
        match kind:
            case "Add":
                return x + get(names[1])
            case "Sub":
                return x - get(names[1])
            case "Mul":
                return x * get(names[1])
            case "Div":
                return x / get(names[1])
            case "MatMul":
                return torch.matmul(x, get(names[1]))
            case "Gemm":
                assert at.get("alpha", 1) == at.get("beta", 1) == 1 and not at.get("transA")
                weight = get(names[1])
                return torch.matmul(x, weight.T if at.get("transB") else weight) + get(names[2])
            case "Transpose":
                return x.permute(at["perm"])
            case "Reshape":
                return x.reshape([int(n) for n in raw(names[1])])
            case "Unsqueeze":
                for axis in sorted(int(n) for n in raw(names[1])):
                    x = x.unsqueeze(axis)
                return x
            case "Concat":
                return torch.cat([get(name) for name in names], at["axis"])
            case "Gather":
                index = raw(names[1])
                assert index.ndim == 0
                return x.select(at["axis"], int(index))
            case "Slice":
                starts, ends, axes = (raw(name).tolist() for name in names[1:4])
                assert len(names) < 5 or set(raw(names[4]).tolist()) == {1}
                for start, end, axis in zip(starts, ends, axes, strict=True):
                    size = x.shape[axis]
                    start = max(start + size, 0) if start < 0 else min(start, size)
                    end = end + size if end < 0 else min(end, size)
                    x = x.narrow(axis, start, end - start)
                return x
            case "LayerNormalization":
                return torch.nn.functional.layer_norm(
                    x, x.shape[-1:], get(names[1]), get(names[2]), at["epsilon"]
                )
            case "Conv":
                pads = at["pads"]
                assert pads[0] == pads[1] and len(at["kernel_shape"]) == 1
                bias = get(names[2]) if len(names) > 2 else None
                return torch.nn.functional.conv1d(
                    x, get(names[1]), bias, at["strides"], pads[0], at["dilations"], at["group"]
                )
            case "Softmax":
                return torch.softmax(x, at["axis"])
            case "LogSoftmax":
                return torch.log_softmax(x, at["axis"])
            case "Sigmoid":
                return torch.sigmoid(x)
            case "Cos":
                return torch.cos(x)
            case "Sin":
                return torch.sin(x)
            case "Einsum":
                assert at["equation"] == b"i,j->ij"
                return x[:, None] * get(names[1])[None]
            case "Clip":
                return torch.clamp(x, max=int(raw(names[2])))
            case "GreaterOrEqual":
                return x >= get(names[1])
            case "Not":
                return ~x
            case "Where":
                return torch.where(x, get(names[1]), get(names[2]))
            case "Cast":
                return x.to({1: torch.float32, 6: torch.int32, 7: torch.int64, 9: torch.bool}[at["to"]])
            case "Identity":
                return x
        raise NotImplementedError(kind)


def example(graph: onnx.GraphProto) -> dict[str, torch.Tensor]:
    shapes = {v.name: [d.dim_value for d in v.type.tensor_type.shape.dim] for v in graph.input}
    given = {name: torch.zeros(shapes[name]) for name in ["feats", *CACHES]}
    return {**given, "offset": torch.zeros(1, dtype=torch.int32)}


def export(folder: Path, out: Path) -> None:
    graph = simplified(folder / "model.stream.int8.onnx").graph
    model = Replay(graph).eval()
    converted = litert_torch.convert(
        model, sample_kwargs=example(graph), quant_config=quant_recipes.full_dynamic_recipe()
    )
    converted.export(str(out / "speech.tflite"))
    pieces = json.loads((folder / "tokenizer.json").read_text("utf-8"))["pieces"]
    (out / "speech_pieces.txt").write_text("\n".join(pieces) + "\n", encoding="utf-8")
    cmvn = json.loads((folder / "cmvn.json").read_text("utf-8"))
    np.array([cmvn["mean"], cmvn["std"]], dtype="<f4").tofile(out / "speech_norm.bin")
