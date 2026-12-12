import SwiftUI

@main
struct OpenSurfApp: App {
    @StateObject private var store = BrowserStore()

    var body: some Scene {
        WindowGroup {
            BrowserRootView(store: store)
                .onOpenURL { incomingURL in
                    store.handleExternalURL(incomingURL)
                }
        }
    }
}
