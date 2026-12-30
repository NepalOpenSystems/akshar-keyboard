"""Makes out/words.bin, the Nepali words and which ones follow each other, from Shrota's language model.

The Shrota Nepali 3-gram model is by Nikit Hamal (https://github.com/NikitHamal/asr), CC BY 4.0. Changes: kept the
65,000 most used Nepali words and the pairs and triples seen at least 3 times, and stored them in another layout.

Everything is little-endian, and each table starts at a multiple of 4 bytes. engine/src/words.rs reads it.
"""

import gzip
import re
import struct
from pathlib import Path

import numpy as np

WORDS, SEEN = 65000, 3
START, STOP = "<s>", "</s>"
# Letters in an order that Nepali allows, which leaves out scraps such as अोली and सेन्टरमैै.
LETTER = "[क-ह\u0958-\u095f]\u093c?"
SYLLABLE = f"(?:(?:{LETTER}\u094d\u200d?)*{LETTER}[\u093e-\u094c]?|[अ-औ])[\u0901-\u0903]?"
NEPALI = re.compile(f"(?:{SYLLABLE})+(?:{LETTER}\u094d)?|ॐ")


class Source:
    """The published file, in its "SLM1" layout."""

    def __init__(self, data: bytes) -> None:
        assert data[:4] == b"SLM1" and struct.unpack_from("<2I", data, 4) == (1, 3)
        self.discount = struct.unpack_from("<d", data, 16)[0]
        _, size, words, pairs_after, pairs, triples_after, triples = struct.unpack_from("<7I", data, 24)
        self.data, self.at = data, 64
        self.words = bytes(self.take("u1", size)).decode().split("\0")
        self.count = self.take("<u4", words)
        self.pair_after = self.take("<u4", pairs_after)
        self.pair_start = self.take("<u4", pairs_after + 1)
        self.pair_total = self.take("<u4", pairs_after)
        self.take("<u4", pairs_after)
        self.pair_word, self.pair_count = self.take("<u4", pairs), self.take("<u4", pairs)
        self.triple_after = self.take("<f8", triples_after).astype(np.int64)
        self.triple_start = self.take("<u4", triples_after + 1)
        self.triple_total = self.take("<u4", triples_after)
        self.take("<u4", triples_after)
        self.triple_word, self.triple_count = self.take("<u4", triples), self.take("<u4", triples)

    def take(self, kind: str, count: int) -> np.ndarray:
        values = np.frombuffer(self.data, kind, count, self.at)
        self.at += (values.nbytes + 7) // 8 * 8
        return values


def small(share: np.ndarray) -> np.ndarray:
    """A share from 0 to 1 as two bytes: 0 for none, else its log, from e^-20 up to 1."""
    log = np.log(np.maximum(share, 1e-30))
    return np.where(share > 0, 1 + np.round((np.clip(log, -20, 0) + 20) / 20 * 65534), 0).astype("<u2")


def followers(
    after: np.ndarray, word: np.ndarray, count: np.ndarray, total: np.ndarray, discount: float
) -> tuple[np.ndarray, ...]:
    """Sorted contexts, where each one starts, what is left for shorter contexts, the words and their shares."""
    order = np.lexsort((word, after))
    after, word, share = after[order], word[order], ((count - discount) / total)[order]
    contexts, start = np.unique(after, return_index=True)
    left = 1 - np.add.reduceat(share, start)
    return contexts, np.append(start, len(after)), left, word, share


def export(source: Path, out: Path) -> None:
    old = Source(gzip.decompress(source.read_bytes()))
    count = dict(zip(old.words, old.count, strict=True))
    # Colons are often typed as ः, so जान्छुः is a scrap of जान्छु.
    scrap = {word for word in old.words if word.endswith("ः") and count.get(word[:-1], 0) > count[word]}
    fits = [i for i, word in enumerate(old.words) if word in (START, STOP) or NEPALI.fullmatch(word)]
    fits = [i for i in fits if old.words[i] not in scrap]
    fits = sorted(fits, key=lambda i: old.words[i] in (START, STOP) or old.count[i], reverse=True)
    kept = {i for i in fits[:WORDS]} | {old.words.index(START), old.words.index(STOP)}
    kept = sorted(kept, key=lambda i: old.words[i].encode())
    new = np.full(len(old.words), -1)
    new[kept] = np.arange(len(kept))
    words = [old.words[i] for i in kept]

    after = np.repeat(np.arange(len(old.pair_after)), np.diff(old.pair_start))
    first, second = new[old.pair_after[after]], new[old.pair_word]
    keep = (first >= 0) & (second >= 0) & (old.pair_count >= SEEN)
    pairs = followers(
        first[keep], second[keep], old.pair_count[keep], old.pair_total[after][keep], old.discount
    )

    after = np.repeat(np.arange(len(old.triple_after)), np.diff(old.triple_start))
    key = old.triple_after[after]
    zeroth, first, second = new[key // len(new)], new[key % len(new)], new[old.triple_word]
    keep = (zeroth >= 0) & (first >= 0) & (second >= 0) & (old.triple_count >= SEEN)
    key = (zeroth * 65536 + first)[keep]
    triples = followers(
        key, second[keep], old.triple_count[keep], old.triple_total[after][keep], old.discount
    )

    text = [word.encode() for word in words]
    tables = [
        np.append(0, np.cumsum([len(x) for x in text])).astype("<u4"),
        np.frombuffer(b"".join(text), "u1"),
        small(old.count[kept] / old.count.sum()),
    ]
    for contexts, start, left, word, share in (pairs, triples):
        tables += [contexts.astype("<u4"), start.astype("<u4"), small(left), word.astype("<u2"), small(share)]
    with (out / "words.bin").open("wb") as file:
        sizes = [len(words), len(tables[1]), len(pairs[0]), len(pairs[3]), len(triples[0]), len(triples[3])]
        file.write(b"AKW1" + struct.pack("<6I", *sizes))
        for table in tables:
            file.write(table.tobytes())
            file.write(b"\0" * (-table.nbytes % 4))
