import AppKit
import SwiftUI

@main
struct WeSearchApp: App {
    @State private var store = EngineStore()

    var body: some Scene {
        Window("WeSearch", id: "main") {
            ContentView(store: store)
                .onOpenURL { url in
                    if let q = searchQuery(fromSchemeURL: url), let target = searchURL(for: q, engines: store.list.engines) {
                        NSWorkspace.shared.open(target)
                    }
                }
        }
        .handlesExternalEvents(matching: ["*"])
    }
}
