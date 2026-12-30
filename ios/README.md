# Akshar for iPhone

A keyboard in UIKit, and an app in SwiftUI for turning it on and for voice typing. It needs Xcode 27.3, iOS 26 or later,
[Rust](https://rustup.rs) and the files from [models](../models/README.md).

```bash
xcodebuild -project Akshar.xcodeproj -scheme Akshar -destination 'platform=iOS Simulator,name=iPhone 17' test
xcrun swift-format lint --strict -r App Core Keyboard LiteRT Speech Tests UITests
```

| Folder | |
|---|---|
| `Core` | Typing, for the keyboard. No views |
| `Keyboard` | The keyboard's views |
| `Speech` | Speech to text, for the app |
| `App` | The app |
| `Tests`, `UITests` | Unit tests with the typing benchmark, and tests that touch the screen |

The speech tests need recordings: pass their folder in `TEST_RUNNER_AKSHAR_RECORDINGS`. The screen tests need Akshar to
be turned on in the simulator's settings first.

## Good to know

- **Voice is in the app.** iOS gives keyboards no microphone. The app leaves the words in a folder it shares with the
  keyboard, which offers them for ten minutes.
- **No full access.** The keyboard can read that folder without it, as far as developers report. Check it on a real
  phone, because the simulator does not enforce the rule.
- **Memory.** iOS closes keyboards that use too much. This one uses 40 MB in the simulator, where the packed weights
  live in a file. The file's name holds the model's digest, as LiteRT does not notice a changed model.
- **LiteRT in the app.** Google's framework is a static library without an `Info.plist`, and Xcode refuses to put it
  in the app. So the app links to it with `-framework TensorFlowLiteC`, and the keyboard brings the package.
- **Passwords and telephone numbers.** iOS always shows its own keyboard for these.
- **Not tried yet:** a real phone, and an archive for the App Store.
