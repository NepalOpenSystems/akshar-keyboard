import SwiftUI

/// What is being heard, with one button to finish and one to give up.
struct VoicePanel: View {
    @Environment(\.accessibilityReduceMotion) private var isStill
    @Environment(\.openURL) private var openURL
    let dictation: Dictation
    let again: () -> Void

    var body: some View {
        VStack(spacing: 18) {
            HStack {
                Spacer()
                Button {
                    dictation.cancel()
                } label: {
                    Image(systemName: "xmark").font(.title3).frame(width: 44, height: 44).contentShape(.rect)
                }
                .foregroundStyle(Color(Palette.faint))
                .accessibilityLabel("Cancel")
            }
            words
                .font(.title3).multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: 64)
                .animation(.smooth(duration: 0.2), value: dictation.text)
            button.padding(.bottom, 12)
        }
        .padding(.horizontal, 20).padding(.top, 8)
        .background {
            UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28, style: .continuous)
                .fill(Color(Palette.card)).ignoresSafeArea()
                .shadow(color: .black.opacity(0.14), radius: 20, y: -2)
        }
    }

    @ViewBuilder private var words: some View {
        switch dictation.state {
        case .failed(.notAllowed):
            Text("Akshar needs the microphone to hear you. Your voice stays on this phone.").font(.body)
        case .failed(.noMicrophone):
            Text("The microphone is not free. Another app may be using it.").font(.body)
        case .failed(.nothingHeard):
            Text("Nothing was heard. Tap to try again.").font(.body)
        case .off, .starting:
            Text(verbatim: " ")
        case .listening, .finishing:
            if dictation.text.isEmpty {
                Text("Speak in Nepali").foregroundStyle(Color(Palette.faint))
            } else {
                Text(dictation.text).contentTransition(.opacity)
            }
        }
    }

    @ViewBuilder private var button: some View {
        if dictation.state == .failed(.notAllowed) {
            Button("Allow the microphone") {
                if let settings = URL(string: UIApplication.openSettingsURLString) { openURL(settings) }
            }
            .foregroundStyle(Color(Palette.onAccent)).buttonStyle(.borderedProminent).controlSize(.large)
        } else {
            let isListening = dictation.state == .listening
            let isWaiting = dictation.isBusy && !isListening
            Button(action: dictation.isBusy ? dictation.stop : again) {
                ZStack {
                    Circle().fill(Color(Palette.accent).opacity(0.18))
                        .scaleEffect(isStill || !isListening ? 1 : 1.05 + CGFloat(dictation.level) * 0.6)
                        .animation(.spring(duration: 0.25, bounce: 0.3), value: dictation.level)
                    Circle().fill(Color(Palette.accent)).padding(6)
                    if isWaiting {
                        ProgressView().tint(Color(Palette.onAccent))
                    } else {
                        Image(systemName: isListening ? "stop.fill" : "mic.fill").font(.title)
                            .foregroundStyle(Color(Palette.onAccent)).contentTransition(.symbolEffect(.replace))
                    }
                }
                .frame(width: 88, height: 88)
            }
            .buttonStyle(Springy())
            .disabled(isWaiting)
            .accessibilityLabel(dictation.isBusy ? "Finish" : "Speak again")
        }
    }
}
