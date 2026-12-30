# Models

These scripts turn published models into the files that both keyboards load. The files go to `out/`, which is not
committed.

## Make the files

1. Download [indicxlit-en-indic-v1.0.zip](https://github.com/AI4Bharat/IndicXlit/releases/download/v1.0/indicxlit-en-indic-v1.0.zip)
   (127 MB).
2. Download `model.stream.int8.onnx`, `tokenizer.json`, `cmvn.json` and `lm.bin.gz` from
   [Shrota Tiny v9](https://huggingface.co/NikitHamal/shrota-tiny-v9) into one folder.
3. Download `model.onnx`, `model.onnx_data` and `vocab.txt` from
   [ai4bharat-indicconformer-ne-onnx](https://huggingface.co/OpenVoiceOS-Model-Exports/ai4bharat-indicconformer-ne-onnx)
   (482 MB) into another folder.
4. With [uv](https://docs.astral.sh/uv/):

```bash
cd models && uv run make.py --indicxlit path/to/indicxlit-en-indic-v1.0.zip --shrota path/to/shrota \
  --indicconformer path/to/indicconformer
```

It checks that the downloads are the expected ones. The same downloads always give the same files.

| File | Size | |
|---|---|---|
| `encoder.tflite`, `decoder.tflite` | 12 MB | English letters to Nepali |
| `words.bin` | 18 MB | 65,000 Nepali words, and which ones follow each other |
| `speech.tflite` | 30 MB | Nepali speech to text, 320 ms at a time |
| `recording.onnx` | 186 MB | Nepali speech to text, a whole recording at once. Not in the app, which downloads it |
| `source.txt`, `target.txt`, `speech_pieces.txt`, `speech_norm.bin`, `recording_pieces.txt` | small | The letters the models use |
| `expected.txt` | small | Correct answers, for the apps' tests |

## Change the model that the app downloads

The app gets `recording.onnx` as `recording-1.onnx` from the release
[voice-1](https://github.com/NepalOpenSystems/akshar-keyboard/releases/tag/voice-1). For a new one, make a new release
with a new file name, and change the name, size and SHA-256 in `VoiceDownload.kt`. Older apps still need the old file.

## Try them

```bash
uv run convert.py namaste kathmandu
uv run listen.py recording.wav
uv run pytest && uv run ruff check && uv run ruff format --check
```

A recording must be 16 kHz, 16 bit and mono.

## Licences

| What | By | Licence | Before a release |
|---|---|---|---|
| [IndicXlit](https://github.com/AI4Bharat/IndicXlit) | AI4Bharat | MIT | |
| [Shrota Tiny v9 and its Nepali 3-gram model](https://github.com/NikitHamal/asr) | Nikit Hamal | CC BY 4.0 | Keep the credit and the list of changes in both apps |
| [IndicConformer for Nepali](https://huggingface.co/ai4bharat/indicconformer_stt_ne_hybrid_ctc_rnnt_large) | AI4Bharat | MIT | |
| [Varnavinyas](https://github.com/nepalibhasha/varnavinyas), the spelling checker in `engine` | Nepali Bhasha | MIT or Apache 2.0 | Ask where its word list comes from, as it does not say |
