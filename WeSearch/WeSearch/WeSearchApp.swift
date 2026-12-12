import AppKit
import SwiftUI

/// Chrome starts this binary as its native messaging host with the extension's origin as the
/// first argument; then it answers on stdin/stdout and exits instead of opening a window.
@main
enum Launcher {
    static func main() {
        if CommandLine.arguments.dropFirst().first?.hasPrefix("chrome-extension://") == true {
            ChromeHost.run()
        } else {
            ChromeHost.register()
            WeSearchApp.main()
        }
    }
}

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
