"""The word list keeps only words that Nepali allows, and its numbers survive being made small."""

import numpy as np
import pytest

from words import NEPALI, followers, small


@pytest.mark.parametrize("word", ["नेपाल", "क्या", "अँध्यारो", "भएको", "छन्", "ॐ", "राष्ट्रिय"])
def test_words(word: str) -> None:
    assert NEPALI.fullmatch(word)


@pytest.mark.parametrize("scrap", ["अोली", "सेन्टरमैै", "ram", "१२", "ाम", ""])
def test_scraps(scrap: str) -> None:
    assert not NEPALI.fullmatch(scrap)


def test_small_shares() -> None:
    shares = np.array([0, 1e-6, 0.01, 0.5, 1])
    stored = small(shares).astype(float)
    assert stored[0] == 0
    back = np.exp((stored[1:] - 1) / 65534 * 20 - 20)
    np.testing.assert_allclose(back, shares[1:], rtol=1e-3)


def test_followers() -> None:
    after, word, count = np.array([7, 2, 2]), np.array([1, 5, 3]), np.array([4, 1, 3])
    contexts, start, left, words, share = followers(after, word, count, np.array([4, 5, 5]), 0.5)
    assert contexts.tolist() == [2, 7]
    assert start.tolist() == [0, 2, 3]
    assert words.tolist() == [3, 5, 1]
    np.testing.assert_allclose(share, [0.5, 0.1, 0.875])
    np.testing.assert_allclose(left, [0.4, 0.125])
