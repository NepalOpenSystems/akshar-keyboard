"""The sound features must not hear the future, as the phones listen while someone speaks."""

import numpy as np

from listen import HOP, MELS, features, mel_filters

NORM = np.stack([np.zeros(MELS), np.ones(MELS)])


def test_every_filter_hears_something() -> None:
    assert (mel_filters().sum(1) > 0).all()


def test_a_tone_is_loudest_near_its_own_pitch() -> None:
    tone = np.sin(2 * np.pi * 1000 * np.arange(16000) / 16000)
    loudest = features(tone, NORM)[50].argmax()
    assert mel_filters()[loudest].argmax() * 40 in range(900, 1101)


def test_only_the_past_is_heard() -> None:
    sound = np.random.default_rng(0).standard_normal(HOP * 20)
    np.testing.assert_allclose(features(sound, NORM)[:10], features(sound[: HOP * 10], NORM)[:10], rtol=1e-5)
