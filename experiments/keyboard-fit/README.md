# Does a conversion model fit inside a keyboard?

A throwaway test, not the start of the app. It puts a model that turns English letters into Nepali inside a bare
keyboard on Android and iPhone, and measures memory and speed there.

The model has the shape of [IndicXlit](https://github.com/AI4Bharat/IndicXlit) (6 layers each way, 256 wide, 11 million
weights, one byte each). It can be made with random weights, which is enough for memory and speed, or with IndicXlit's
own, which write real Nepali. IndicXlit is here only to compare against.

## Make the model first

```bash
cd model && uv run make_model.py && uv run pytest
```

This writes `model/out/`, which both keyboards copy in when they build. It is not committed. The words that come out
mean nothing, as the weights are random.

For real words, download `indicxlit-en-indic-v1.0.zip` (127 MB, MIT licence) from IndicXlit's releases on GitHub:

```bash
cd model && uv run make_model.py path/to/indicxlit-en-indic-v1.0.zip
uv run convert.py namaste kathmandu
uv run check_indicxlit.py path/to/indicxlit-en-indic-v1.0.zip
```

The last line compares one byte per weight with full precision, on the 125 words in `words.txt`. The first guess was the
same for all 125, and all four guesses for 117. That shows what shrinking costs, not how often IndicXlit is right.

## How a word is converted

Both keyboards follow the same steps, with [LiteRT](https://developers.google.com/edge/litert) on the processor.

1. `source.txt` and `target.txt` list the letters, one a line. The line number, from 0, is the letter's id. Ids 0 to 3
   are start, padding, end and unknown. The model adds the mark for Nepali itself.
2. The encoder runs once. It takes `letters` (1, 64), the typed ids then the end id then padding, and `mask`
   (1, 1, 1, 64), which is 0 on what was typed, the end included, and -10000 after it. It returns `cross`.
3. The decoder runs once for each letter written, for 4 guesses at a time. It takes:
   - `letter` (4, 1), the last letter of each guess, starting from the end id
   - `place` (1), the step, from 0
   - `past` (6, 2, 4, 4, 64, 64), what the earlier steps kept
   - `cross`, from the encoder, and `cross_mask`, the encoder's `mask`
   - `past_mask` (1, 1, 1, 65), which is 0 on the steps already written and on the last entry, and -10000 elsewhere
4. It returns the scores for each guess's next letter (4, 806), and what to keep (6, 2, 4, 4, 1, 64), which goes into
   `past` at `place` on the fifth axis.
5. The 4 best totals over all guesses and letters become the next guesses, and `past` follows them. On the first step
   only guess 0 counts, as all 4 are the same. A guess that writes the end id is finished.

## What is measured

Inside the keyboard's own process, with the keyboard on screen:

- **Memory** before the model loads, after it loads, and after every conversion below. On iPhone this is
  `phys_footprint`, which iOS counts against the keyboard. On Android it is the total PSS.
- **Load**: opening both models and the first conversion.
- **Word**: 8 letters in, exactly 8 steps, ignoring the end id. The median and 95th percentile of 50 runs.
- **Sentence**: 40 letters in, exactly 40 steps. The same, over 20 runs.

## Results, 30 December 2026

On an M2 Pro Mac, with the iPhone 17 simulator (iOS 27.3) and an Android 17 emulator. Release builds, a fresh process
for each run, one thread. Ranges are over 3 runs.

| | iPhone, packed weights in memory | iPhone, packed weights in a file | Android |
|---|---|---|---|
| Keyboard alone | 26 MB | 23 to 26 MB | 21 MB |
| After every run | 54 to 55 MB | 38 to 42 MB | 72 MB |
| **What the model adds** | **28 to 29 MB** | **15 to 16 MB** | **51 MB** |
| Open and first conversion | 80 to 90 ms | 21 to 75 ms | 67 to 211 ms |
| Word, median | 13 to 14 ms | 12 to 13 ms | 14 ms |
| Sentence, median | 52 to 59 ms | 52 ms | 56 to 67 ms |

The second iPhone column reuses a file that an earlier run wrote. Android counts the mapped model file (12 MB) and
LiteRT's code, which can be dropped at any time. The iPhone number leaves such memory out, so the two cannot be compared.

These are with random weights. With IndicXlit's, a word took 13 to 14 ms and 40 letters 52 to 59 ms on both, and the
keyboard used 42 MB on iPhone (one run, writing the file) and 75 MB on Android (3 runs).

What this says:

- The model fits under the 50 to 90 MB at which developers report iPhone keyboards being closed, **if** LiteRT's
  XNNPACK keeps its packed weights in a file (`weight_cache_file_path`). Held in memory, it lands inside that range.
- About 11 MB of what is left is large working buffers. `past` takes 3 MB for each copy, and there are at least two. Fewer
  guesses, shorter words or one shared buffer should cut it.
- A second thread did not help on either.
- The download grows by about 17 MB on iPhone and 19 MB on Android, of which 12 MB is the model.

What this does not say:

- **Nothing here ran on a real phone.** The simulator does not enforce the iPhone's limit, and both ran at a Mac's speed.
- On Android, asking for 2 threads started no extra thread, so its numbers are for one thread only.
- Nothing handles a damaged packed-weights file yet.
- How good the words are. That needs a scored test set.

Two mistakes to avoid in the app, as both gave wrong words without any error:

- **Starting the decoder from the start id.** It starts from the end id. The iPhone test now compares its words with
  `convert.py`'s.
- **Reusing packed weights after the model changes.** XNNPACK does not notice, so the file's name holds the model's digest.

## Run it

Android, with the emulator or a phone connected:

```bash
cd android && ./gradlew spotlessCheck testDebugUnitTest lintRelease assembleRelease
adb install -r app/build/outputs/apk/release/app-release.apk
```

iPhone, with Xcode 27.3:

```bash
cd ios && xcodebuild -project AksharFit.xcodeproj -scheme AksharFit -configuration Release \
  -derivedDataPath build/dd -destination 'generic/platform=iOS Simulator' build
```

Turn the keyboard on in the phone's settings, open the Akshar Fit app and press **Measure**. On iPhone, the bottom left
key picks the setup first. Close the keyboard's process between runs for clean numbers.
