import SwiftUI

/// Turning the keyboard on, a place to write by typing or speaking, and the few choices there are.
struct HomeView: View {
    @Environment(\.scenePhase) private var phase
    @Environment(\.openURL) private var openURL
    @State private var dictation = Dictation()
    @State private var text = ""
    @State private var isOn = Keyboards.isOn
    @State private var doubleSpace = Shared.doubleSpaceEndsSentence
    @State private var wasCopied = false
    @State private var hasSpoken = false
    @FocusState private var isWriting: Bool

    var body: some View {
        NavigationStack {
            ScrollViewReader { page in
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        title
                        steps
                        editor.id("card")
                        choices
                        Text("Everything works without the internet.")
                            .font(.subheadline).foregroundStyle(Color(Palette.faint))
                        NavigationLink("Credits and licences") { CreditsView() }
                            .fontWeight(.semibold).foregroundStyle(Color(Palette.accent))
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 24)
                }
                .onChange(of: isWriting) {
                    guard isWriting else { return }
                    Task {
                        // The keyboard has to be there first.
                        try? await Task.sleep(for: .milliseconds(350))
                        withAnimation(.spring(duration: 0.38, bounce: 0.18)) { page.scrollTo("card", anchor: .bottom) }
                    }
                }
                .scrollDismissesKeyboard(.interactively)
                .background(Color(Palette.back))
                .foregroundStyle(Color(Palette.text))
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if dictation.isBusy || isFailed {
                VoicePanel(dictation: dictation, again: speak).transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(duration: 0.38, bounce: 0.18), value: dictation.isBusy || isFailed)
        .onChange(of: phase) { _, phase in
            if phase == .active { isOn = Keyboards.isOn }
            // Nobody should be recorded by an app they have left.
            if phase == .background { dictation.stop() }
        }
    }

    private var isFailed: Bool {
        if case .failed = dictation.state { true } else { false }
    }

    private var title: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Akshar").font(.system(size: 38, weight: .bold)).foregroundStyle(Color(Palette.accent))
                .accessibilityAddTraits(.isHeader)
            Text("Type Nepali with English letters, or just speak.")
                .foregroundStyle(Color(Palette.faint))
        }
    }

    private var steps: some View {
        Card {
            Step(
                number: "1", title: "Turn on Akshar",
                why: "Open Settings, tap Keyboards and turn on Akshar. It needs no full access.", isDone: isOn
            ) {
                if let settings = URL(string: UIApplication.openSettingsURLString) { openURL(settings) }
            }
            Line()
            Step(
                number: "2", title: "Choose Akshar",
                why: "Hold the globe under any keyboard and pick Akshar.", isDone: false
            ) { isWriting = true }
        }
    }

    private var editor: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField("mero naam becomes मेरो नाम", text: $text, axis: .vertical)
                .lineLimit(3...10)
                .font(.title3)
                .focused($isWriting)
                .accessibilityIdentifier("editor")
            HStack(spacing: 12) {
                if !text.isEmpty {
                    Button(wasCopied ? "Copied" : "Copy", systemImage: wasCopied ? "checkmark" : "doc.on.doc") {
                        copy()
                    }
                    .contentTransition(.symbolEffect(.replace))
                    Button("Clear", systemImage: "xmark") { withAnimation { text = "" } }
                        .foregroundStyle(Color(Palette.faint))
                }
                Spacer()
                Button(action: speak) {
                    Image(systemName: "mic.fill").font(.title3)
                        .frame(width: 52, height: 52)
                        .background(Color(Palette.accent), in: .circle)
                        .foregroundStyle(Color(Palette.onAccent))
                }
                .buttonStyle(Springy())
                .accessibilityLabel("Voice typing")
            }
            .font(.subheadline.weight(.semibold))
            if hasSpoken {
                Text("The keyboard also offers these words, in any app, for ten minutes.")
                    .font(.footnote).foregroundStyle(Color(Palette.faint)).transition(.opacity)
            }
        }
        .padding(18)
        .background(Color(Palette.card), in: .rect(cornerRadius: 22, style: .continuous))
    }

    private var choices: some View {
        Card {
            Toggle("Two spaces end a sentence", isOn: $doubleSpace)
                .padding(.horizontal, 20).padding(.vertical, 14)
                .onChange(of: doubleSpace) { Shared.doubleSpaceEndsSentence = doubleSpace }
        }
    }

    private func speak() {
        isWriting = false
        wasCopied = false
        dictation.start { words in
            Shared.leave(words)
            withAnimation {
                let isJoined = text.isEmpty || text.last?.isWhitespace == true
                text += (isJoined ? "" : " ") + words
                hasSpoken = true
            }
        }
    }

    private func copy() {
        UIPasteboard.general.string = text
        withAnimation { wasCopied = true }
        Task {
            try? await Task.sleep(for: .seconds(2))
            withAnimation { wasCopied = false }
        }
    }
}

enum Keyboards {
    /// The phone keeps the names of all keyboards that are on.
    @MainActor static var isOn: Bool {
        let all = UserDefaults.standard.stringArray(forKey: "AppleKeyboards") ?? []
        return all.contains("org.nepalopensystems.akshar.keyboard")
    }
}

struct Card<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 0) { content }
            .background(Color(Palette.card), in: .rect(cornerRadius: 22, style: .continuous))
    }
}

private struct Line: View {
    var body: some View {
        Color(Palette.line).frame(height: 1).padding(.horizontal, 20)
    }
}

private struct Step: View {
    let number: LocalizedStringKey
    let title: LocalizedStringKey
    let why: LocalizedStringKey
    let isDone: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 16) {
                ZStack {
                    Circle().fill(Color(isDone ? Palette.accent : Palette.softAccent))
                    if isDone {
                        Image(systemName: "checkmark").foregroundStyle(Color(Palette.onAccent))
                            .transition(.scale.combined(with: .opacity))
                    } else {
                        Text(number).foregroundStyle(Color(Palette.onSoftAccent))
                    }
                }
                .fontWeight(.bold).frame(width: 36, height: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline)
                    Text(why).font(.subheadline).foregroundStyle(Color(Palette.faint))
                }
                Spacer(minLength: 0)
            }
            .padding(20).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .animation(.spring(duration: 0.4, bounce: 0.3), value: isDone)
        .accessibilityValue(isDone ? Text("Done") : Text(verbatim: ""))
    }
}

struct Springy: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.9 : 1)
            .animation(.spring(duration: 0.25, bounce: 0.4), value: configuration.isPressed)
    }
}
