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
                // Dock icon only while the window is open; closed, the app lives in the menu bar.
                .onAppear { NSApp.setActivationPolicy(.regular) }
                .onDisappear { NSApp.setActivationPolicy(.accessory) }
        }
        // Default is to open this window for every external event, including wesearch:// URLs; AppDelegate handles those.
        .handlesExternalEvents(matching: [])

        MenuBarExtra {
            MenuBarMenu()
        } label: {
            Image(nsImage: menuBarIcon()).accessibilityLabel("WeSearch")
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

    /// wesearch://search?q=... runs the search without opening the window. Handled here, not with `onOpenURL`,
    /// which lives in the window and would bring it (and the Dock icon) back for every search.
    func application(_ application: NSApplication, open urls: [URL]) {
        let engines = (SharedEngines.load() ?? .defaults).engines
        for url in urls {
            if let q = searchQuery(fromSchemeURL: url), let target = searchURL(for: q, engines: engines) {
                NSWorkspace.shared.open(target)
            }
        }
    }
}

/// Menu bar icon: a keycap with "ws" (the keyword) and an arrow leaving it (sent to the engine).
/// A template image, so macOS tints it for light and dark menu bars.
private func menuBarIcon() -> NSImage {
    let image = NSImage(size: NSSize(width: 24, height: 18), flipped: false) { _ in
        NSColor.black.setStroke()
        let cap = NSBezierPath(roundedRect: NSRect(x: 1, y: 2, width: 15, height: 14), xRadius: 3, yRadius: 3)
        cap.lineWidth = 1.4
        cap.stroke()
        // The typed keyword: "ws" for WeSearch on the keycap.
        let g = NSAttributedString(string: "ws", attributes: [
            .font: NSFont.monospacedSystemFont(ofSize: 8.5, weight: .bold), .foregroundColor: NSColor.black])
        let gs = g.size()
        g.draw(at: NSPoint(x: 1 + (15 - gs.width) / 2, y: 2 + (14 - gs.height) / 2 + 0.5))
        let arrow = NSBezierPath() // out to the engine
        arrow.move(to: NSPoint(x: 18, y: 9)); arrow.line(to: NSPoint(x: 23, y: 9))
        arrow.move(to: NSPoint(x: 20.5, y: 11.5)); arrow.line(to: NSPoint(x: 23, y: 9)); arrow.line(to: NSPoint(x: 20.5, y: 6.5))
        arrow.lineWidth = 1.4; arrow.lineCapStyle = .round; arrow.lineJoinStyle = .round; arrow.stroke()
        return true
    }
    image.isTemplate = true
    return image
}
