import SwiftUI

/// The people whose work Akshar stands on, and their licences.
struct CreditsView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("credits.speech")
                Text("credits.letters")
                Text("credits.spelling")
                Text("credits.runtime")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
        }
        .background(Color(Palette.back))
        .navigationTitle("Credits and licences")
        .navigationBarTitleDisplayMode(.inline)
    }
}
