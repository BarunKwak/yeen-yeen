import SwiftUI

@main
struct YXApp: App {
    init() {
        Theme.registerFonts()
    }

    var body: some Scene {
        WindowGroup {
            ConversationView()
                // Light mode only for v0. TODO(design): remove once dark-mode colors exist in Theme.
                .preferredColorScheme(.light)
        }
    }
}
