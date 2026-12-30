#if DEBUG
    import SwiftUI

    /// Every kind of text field, for the UI tests. Open it with the launch argument `-fields`,
    /// or with `-password`: iOS keeps every other keyboard out of a form that asks for one.
    struct FieldsView: View {
        static var isAsked: Bool { ProcessInfo.processInfo.arguments.contains("-fields") || isPassword }
        private static let isPassword = ProcessInfo.processInfo.arguments.contains("-password")

        @State private var texts: [String: String] = [:]

        var body: some View {
            ScrollView {
                VStack(spacing: 10) {
                    if Self.isPassword { password } else { all }
                }
                .textFieldStyle(.roundedBorder).padding()
            }
            .scrollDismissesKeyboard(.never)
        }

        @ViewBuilder private var password: some View {
            field("name").textContentType(.username)
            SecureField("secret", text: text("secret")).accessibilityIdentifier("secret")
        }

        @ViewBuilder private var all: some View {
            field("words")
            field("search").submitLabel(.search)
            field("code").textContentType(.oneTimeCode)
            field("email").keyboardType(.emailAddress)
            field("web").keyboardType(.URL)
            field("number").keyboardType(.numberPad)
            field("decimal").keyboardType(.decimalPad)
            field("signs").keyboardType(.numbersAndPunctuation)
            field("phone").keyboardType(.phonePad)
        }

        private func field(_ name: String) -> some View {
            TextField(name, text: text(name)).accessibilityIdentifier(name)
        }

        private func text(_ name: String) -> Binding<String> {
            Binding {
                texts[name, default: ""]
            } set: {
                texts[name] = $0
            }
        }
    }
#endif
