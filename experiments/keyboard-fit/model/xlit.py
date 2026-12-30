"""A small transformer with IndicXlit's published shape, split the way a keyboard needs it.

The encoder reads the typed letters once and returns the attention keys and values for every decoder layer.
The decoder then writes one letter at a time and keeps its own keys and values between steps.
"""

import math
from dataclasses import dataclass

import torch
from torch import Tensor, nn
from torch.nn import functional as F


@dataclass(frozen=True)
class Shape:
    source_letters: int = 54
    target_letters: int = 806
    width: int = 256
    heads: int = 4
    feed_forward: int = 1024
    layers: int = 6
    longest: int = 64
    language: int = 43  # the letter id that asks for Nepali
    guesses: int = 4


class Attention(nn.Module):
    def __init__(self, shape: Shape) -> None:
        super().__init__()
        self.heads = shape.heads
        self.query = nn.Linear(shape.width, shape.width)
        self.key = nn.Linear(shape.width, shape.width)
        self.value = nn.Linear(shape.width, shape.width)
        self.out = nn.Linear(shape.width, shape.width)

    def split(self, x: Tensor) -> Tensor:
        return x.unflatten(-1, (self.heads, -1)).transpose(1, 2)

    def keys_and_values(self, x: Tensor) -> tuple[Tensor, Tensor]:
        return self.split(self.key(x)), self.split(self.value(x))

    def forward(self, x: Tensor, key: Tensor, value: Tensor, mask: Tensor) -> Tensor:
        query = self.split(self.query(x))
        scores = query @ key.transpose(-1, -2) / (query.shape[-1] ** 0.5) + mask
        return self.out((scores.softmax(-1) @ value).transpose(1, 2).flatten(2))


class FeedForward(nn.Module):
    def __init__(self, shape: Shape) -> None:
        super().__init__()
        self.up = nn.Linear(shape.width, shape.feed_forward)
        self.down = nn.Linear(shape.feed_forward, shape.width)

    def forward(self, x: Tensor) -> Tensor:
        return self.down(F.gelu(self.up(x)))


class EncoderLayer(nn.Module):
    def __init__(self, shape: Shape) -> None:
        super().__init__()
        self.attention = Attention(shape)
        self.feed_forward = FeedForward(shape)
        self.attention_norm = nn.LayerNorm(shape.width)
        self.feed_forward_norm = nn.LayerNorm(shape.width)

    def forward(self, x: Tensor, mask: Tensor) -> Tensor:
        y = self.attention_norm(x)
        x = x + self.attention(y, *self.attention.keys_and_values(y), mask)
        return x + self.feed_forward(self.feed_forward_norm(x))


class DecoderLayer(nn.Module):
    def __init__(self, shape: Shape) -> None:
        super().__init__()
        self.attention = Attention(shape)
        self.cross = Attention(shape)
        self.feed_forward = FeedForward(shape)
        self.attention_norm = nn.LayerNorm(shape.width)
        self.cross_norm = nn.LayerNorm(shape.width)
        self.feed_forward_norm = nn.LayerNorm(shape.width)

    def forward(
        self, x: Tensor, past: Tensor, cross: Tensor, past_mask: Tensor, cross_mask: Tensor
    ) -> tuple[Tensor, Tensor]:
        y = self.attention_norm(x)
        key, value = self.attention.keys_and_values(y)
        keys, values = torch.cat([past[0], key], dim=2), torch.cat([past[1], value], dim=2)
        x = x + self.attention(y, keys, values, past_mask)
        x = x + self.cross(self.cross_norm(x), cross[0:1], cross[1:2], cross_mask)
        return x + self.feed_forward(self.feed_forward_norm(x)), torch.stack([key, value])


def waves(shape: Shape) -> Tensor:
    """The fixed pattern that marks each place, (S, width), as fairseq makes it: its first place is number 2."""
    half = shape.width // 2
    rates = torch.exp(torch.arange(half) * -(math.log(10000) / (half - 1)))
    angles = torch.arange(2, shape.longest + 2)[:, None] * rates
    return torch.cat([angles.sin(), angles.cos()], dim=1)


def after_language(mask: Tensor) -> Tensor:
    """Makes room for the language, which comes before the typed letters, and drops the last place."""
    return torch.cat([torch.zeros(1, 1, 1, 1), mask[..., :-1]], dim=-1)


class Encoder(nn.Module):
    """Reads the typed letters, once.

    letters (1, S) and mask (1, 1, 1, S), which is 0 on a letter and very negative past the end.
    Returns cross (layers, 2, heads, S, side).
    """

    def __init__(self, shape: Shape, decoder: Decoder) -> None:
        super().__init__()
        self.scale = shape.width**0.5
        self.letters = nn.Embedding(shape.source_letters, shape.width)
        self.register_buffer("places", waves(shape)[None], persistent=False)
        self.register_buffer(
            "language", torch.tensor([[shape.language]], dtype=torch.int32), persistent=False
        )
        self.start_norm = nn.LayerNorm(shape.width)
        self.layers = nn.ModuleList(EncoderLayer(shape) for _ in range(shape.layers))
        self.norm = nn.LayerNorm(shape.width)
        self.cross = nn.ModuleList(layer.cross for layer in decoder.layers)

    def forward(self, letters: Tensor, mask: Tensor) -> Tensor:
        letters, mask = torch.cat([self.language, letters[:, :-1]], dim=1), after_language(mask)
        x = self.start_norm(self.scale * self.letters(letters) + self.places)
        for layer in self.layers:
            x = layer(x, mask)
        x = self.norm(x)
        return torch.stack([torch.cat(cross.keys_and_values(x)) for cross in self.cross])


class Decoder(nn.Module):
    """Scores the next letter for each of B guesses.

    letter (B, 1), place (1), past (layers, 2, B, heads, S, side), cross from the encoder,
    past_mask (1, 1, 1, S + 1), whose last entry is the letter itself, and cross_mask (1, 1, 1, S).
    Returns scores (B, V) and what to write into past at this place, (layers, 2, B, heads, 1, side).
    """

    def __init__(self, shape: Shape) -> None:
        super().__init__()
        self.scale = shape.width**0.5
        self.letters = nn.Embedding(shape.target_letters, shape.width)
        self.places = nn.Embedding.from_pretrained(waves(shape))
        self.start_norm = nn.LayerNorm(shape.width)
        self.layers = nn.ModuleList(DecoderLayer(shape) for _ in range(shape.layers))
        self.norm = nn.LayerNorm(shape.width)
        self.scores = nn.Linear(shape.width, shape.target_letters, bias=False)

    def forward(
        self,
        letter: Tensor,
        place: Tensor,
        past: Tensor,
        cross: Tensor,
        past_mask: Tensor,
        cross_mask: Tensor,
    ) -> tuple[Tensor, Tensor]:
        x = self.start_norm(self.scale * self.letters(letter) + self.places(place))
        cross_mask = after_language(cross_mask)
        kept = []
        for i, layer in enumerate(self.layers):
            x, new = layer(x, past[i], cross[i], past_mask, cross_mask)
            kept.append(new)
        return self.scores(self.norm(x))[:, 0].log_softmax(-1), torch.stack(kept)
