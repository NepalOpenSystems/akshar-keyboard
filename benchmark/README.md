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

The small model in the app writes the live words. The larger one, a download, hears the whole recording once more and
writes the final text.

| 96 recordings from the FLEURS `test` set, 1660 words | Small model | Larger model |
|---|---|---|
| Wrong words | 34.2% | 21.7% |
| Wrong letters | 12.7% | 6.7% |

Both use the word list. How far the larger model trusts it was set on 134 recordings from the `dev` set. FLEURS is
sentences read aloud, mostly from encyclopedias, so everyday speech may come out differently. Recordings with digits
were left out. A different but accepted spelling counts as wrong. The makers do not say whether FLEURS was in their
training. This ran on a Mac with the apps' own engine, not on a phone.

Two models of 680 MB, IndicConformer 600M and SraVaani 1.0, did no better on the same recordings without the word list:
22.7% each, against 22.8% for the 186 MB one.

## Run it

Each app has the benchmark among its tests. See [android](../android/README.md) and [ios](../ios/README.md).
