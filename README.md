# Akshar Keyboard · अक्षर

A Nepali keyboard for Android and iPhone. Type Nepali with English letters, or just speak. _Akshar_ (अक्षर) means
"letter".

- **Typing:** `mero naam` becomes मेरो नाम, with other spellings to pick from.
- **Next words:** the keyboard suggests what may come next.
- **Spelling help:** a clear mistake gets a suggestion beside the words. Nothing is changed without a tap.
- **Voice typing:** in the keyboard on Android, and in the Akshar app on iPhone, where keyboards may not use the
  microphone.
- **English** is one tap away.

Everything runs on the phone. Nothing that is typed or said leaves it.

![Android: typing, speaking, the spoken words, and dark mode](docs/android.png)

![iPhone: typing, a spelling suggestion, speaking in the app, and dark mode](docs/iphone.png)

## Status

This is a first prototype. It has been tested in the Android emulator and the iPhone simulator, not yet on real phones,
and there is no app to install yet. It corrects spelling, not grammar. The models are other people's work and are not in
this repository: [models/README.md](models/README.md) tells how to make the files.

## What is where

| Folder | |
|---|---|
| [android](android/README.md) | The Android keyboard, built on [FlorisBoard](https://github.com/florisboard/florisboard) |
| [ios](ios/README.md) | The iPhone keyboard and app |
| [engine](engine) | The part both share, in Rust: choosing words, next words, spelling and speech text |
| [models](models/README.md) | Makes the model files for both |
| [benchmark](benchmark/README.md) | 500 sentences to measure typing with, and the results |
| [docs](docs) | What was measured along the way |

## Licence

Akshar Keyboard is under the [Apache License 2.0](LICENSE). The Android app holds code from FlorisBoard, under the same
licence. The models and the word lists have their own, listed in [models/README.md](models/README.md#licences).

Copyright 2026 the Akshar Keyboard contributors.
