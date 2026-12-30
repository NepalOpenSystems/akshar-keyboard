# Akshar for Android

The keyboard is built on [FlorisBoard](https://github.com/florisboard/florisboard) v0.6.0-alpha02, under the Apache
License 2.0. That release is the base because suggestions are switched off in FlorisBoard's newer code. Its settings app
and its other languages were taken out. The folders `dev/patrickgold` and `org/florisboard` hold its code, with our
changes, and `org/nepalopensystems` is ours.

FlorisBoard does not accept contributions written with AI, so nothing from here is sent to it.

## Build and test

It needs the Android SDK, [Rust](https://rustup.rs) and the files from [models](../models/README.md).

```bash
./gradlew assembleDebug testDebugUnitTest lintDebug spotlessCheck
./gradlew connectedDebugAndroidTest
```

The second line needs a phone or an emulator, and runs the [typing benchmark](../benchmark/README.md).

| Folder in `org/nepalopensystems/akshar` | |
|---|---|
| `typing` | English letters to Nepali, next words and spelling |
| `bar` | The row above the keys: languages, suggestions and the microphone |
| `voice` | Speech to text, and the download of its larger model |
| `app` | The app that turns the keyboard on |

## Known limits

- The final pass needs almost 400 MB of memory while someone speaks. It was not tried on a phone with little memory.
- Turning the phone while speaking stops the dictation, and what was said is lost.
- A word such as `ma` typed apart from its noun stays apart.
- Two libraries that FlorisBoard uses have no stable release yet: `jetpref` and `compose-tooltip`.
