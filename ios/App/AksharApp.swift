import SwiftUI

@main
struct AksharApp: App {
    var body: some Scene {
        WindowGroup {
            home.tint(Color(Palette.accent))
        }
    }

    @ViewBuilder private var home: some View {
        #if DEBUG
            if FieldsView.isAsked { FieldsView() } else { HomeView() }
        #else
            HomeView()
        #endif
    }
}
