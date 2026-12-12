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
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate
    @State private var store = EngineStore()

    var body: some Scene {
        Window("WeSearch", id: "main") {
            ContentView(store: store)
                .onOpenURL { url in
                    if let q = searchQuery(fromSchemeURL: url), let target = searchURL(for: q, engines: store.list.engines) {
                        NSWorkspace.shared.open(target)
                    }
                }
                // Dock icon only while the window is open; closed, the app lives in the menu bar.
                .onAppear { NSApp.setActivationPolicy(.regular) }
                .onDisappear { NSApp.setActivationPolicy(.accessory) }
        }
        .handlesExternalEvents(matching: ["*"])

        MenuBarExtra("WeSearch", systemImage: "magnifyingglass") {
            MenuBarMenu()
        }
    }
}

private struct MenuBarMenu: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("Open WeSearch") {
            openWindow(id: "main")
            NSApp.activate()
        }
        .keyboardShortcut("o")
        Divider()
        Button("Quit WeSearch") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Closing the window keeps WeSearch running in the menu bar; quit from there or with ⌘Q.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}
