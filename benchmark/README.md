# Typing benchmark

`sentences.tsv` holds 500 everyday sentences, each in English letters and in Nepali. 200 are marked `tune` and were used
to find and fix mistakes. 300 are marked `test` and were only used to measure.

**The sentences were written by AI models, and no Nepali speaker has checked them yet.** Treat the numbers as a way to
compare versions, not as proof of how good the keyboard is for real people. Some words have two accepted spellings, such
as ठुलो and ठूलो. Only the one in the file counts as right, so some misses are not mistakes.

## Results, 31 December 2026

Both apps type every sentence word by word, with the words before it as context.

| 300 `test` sentences, 1450 words | Android emulator | iPhone simulator |
|---|---|---|
| Right word first | 92.2% | 92.3% |
| Right word in the first three | 96.7% | 96.8% |
| Whole sentence right without a pick | 70.7% | 71.0% |
| Time for a word, median | 12 ms | 15 to 17 ms |

With the word list alone and no model, 82.3% come first. The `tune` sentences score 91.7% on both.

The times are a Mac's, not a phone's. The iPhone numbers are from a debug build.

## Speech

Nine recordings with 66 words, from the samples of the speech model's maker: 28 words were wrong on Android. The
maker's own result for the same recordings, made with the whole recording at hand, has 18 wrong. This is too little to
say how good it is in general.

## Run it

Each app has the benchmark among its tests. See [android](../android/README.md) and [ios](../ios/README.md).
