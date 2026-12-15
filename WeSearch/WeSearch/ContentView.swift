import AppKit
import SafariServices
import SwiftUI
import UniformTypeIdentifiers

private let extensionID = "com.wesearch.prototype.Extension"

extension Color {
    /// The one accent, blue (#338DFF): default engine, focus, actions. Everything else is neutral.
    static let brand = Color(red: 0.199, green: 0.552, blue: 1.0)
    /// Errors and "off" only (#D64532), so they never read as the accent.
    static let danger = Color(red: 214 / 255, green: 69 / 255, blue: 50 / 255)

    /// Text color for this hue on its own tint: lifted in dark mode, deepened in light, to keep ≥4.5:1.
    func ink(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? mix(with: .white, by: 0.45) : mix(with: .black, by: 0.3)
    }
}

struct ContentView: View {
    let store: EngineStore
    @State private var importing = false
    @State private var exporting = false
    @State private var exportDoc: JSONDocument?
    @State private var adding = false
    @State private var extensionOn: Bool?
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Header(extensionOn: extensionOn)
                .padding(.bottom, 12)
            TryItField(engines: store.list.engines)
                .padding(.bottom, 8)
            EngineCard(store: store)

            if let error = store.error {
                HStack(alignment: .top) {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(Color.danger)
                        .accessibilityLabel("Error: \(error)")
                    Spacer()
                    // Errors from import/export have no later success to clear them.
                    Button("Dismiss", systemImage: "xmark") { store.error = nil }
                        .labelStyle(.iconOnly).buttonStyle(.borderless).foregroundStyle(.secondary)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.danger.opacity(0.12), in: .rect(cornerRadius: 8))
            }

            HStack {
                Button("Add engine…", systemImage: "plus") { adding = true }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut("n")
                    .disabled(store.list.engines.count >= EngineList.maxEngines)
                Button("Import…", systemImage: "square.and.arrow.down") { importing = true }
                Button("Export…", systemImage: "square.and.arrow.up") {
                    do {
                        exportDoc = JSONDocument(data: try store.exportData())
                        exporting = true
                    } catch {
                        store.error = "Couldn't export: \(error.localizedDescription)"
                    }
                }
                Spacer()
                Text("Safari and Chrome sync within a minute.")
                    .font(.callout).foregroundStyle(.secondary).lineLimit(1)
            }
            .padding(.top, 4)
        }
        .padding(24)
        .frame(minWidth: 600, minHeight: 540)
        .sheet(isPresented: $adding) { AddEngineSheet(store: store) }
        .tint(Color.brand.ink(scheme)) // raw brand blue is too dark for button text on dark backgrounds
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            if case .success(let url) = result { store.importJSON(from: url) }
        }
        .fileExporter(isPresented: $exporting, document: exportDoc, contentType: .json, defaultFilename: "wesearch-engines.json") { _ in }
        .task { await refreshExtensionState() }
        .task {
            for await _ in NotificationCenter.default.notifications(named: NSApplication.didBecomeActiveNotification) {
                store.reload()
                await refreshExtensionState()
            }
        }
    }

    private func refreshExtensionState() async {
        extensionOn = await withCheckedContinuation { done in
            SFSafariExtensionManager.getStateOfSafariExtension(withIdentifier: extensionID) { state, _ in
                done.resume(returning: state?.isEnabled)
            }
        }
    }
}

private struct Header: View {
    let extensionOn: Bool?

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 36, height: 36)
                .background(Color.brand, in: .rect(cornerRadius: 9))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text("WeSearch").font(.title2.weight(.semibold))
                Text("Type a keyword, then your search.").font(.callout).foregroundStyle(.secondary)
            }
            Spacer()
            if let on = extensionOn {
                Label(on ? "Safari extension on" : "Safari extension off", systemImage: "circle.fill")
                    .labelStyle(StatusLabelStyle(color: on ? .green : .danger))
            }
            Button("Settings…") {
                SFSafariApplication.showPreferencesForExtension(withIdentifier: extensionID)
            }
            .help("Open Safari's Extensions settings")
        }
    }
}

private struct StatusLabelStyle: LabelStyle {
    let color: Color
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 6) {
            configuration.icon.font(.system(size: 7)).foregroundStyle(color)
            configuration.title.font(.callout).foregroundStyle(.secondary)
        }
    }
}

/// Live preview of where a query goes; Return opens it.
private struct TryItField: View {
    let engines: [Engine]
    @State private var query = ""
    @FocusState private var focused: Bool

    /// A real keyword from the list (the second engine, so it isn't the no-keyword default).
    private var example: (index: Int, engine: Engine)? {
        engines.indices.dropFirst().first.map { ($0, engines[$0]) } ?? engines.first.map { (0, $0) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary).accessibilityHidden(true)
                TextField("Try it: \(example?.engine.keyword ?? "g") apple", text: $query)
                    .textFieldStyle(.plain)
                    .font(.title3)
                    .accessibilityLabel("Try a search")
                    .focused($focused)
                    .onAppear { focused = true } // otherwise the first keyword badge takes focus and a stray key renames it
                    .onSubmit {
                        if let url = searchURL(for: query, engines: engines) { NSWorkspace.shared.open(url) }
                    }
            }
            .padding(.horizontal, 12).padding(.vertical, 10)
            .background(.quinary, in: .rect(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(focused ? Color.brand.opacity(0.8) : Color.primary.opacity(0.08), lineWidth: focused ? 2 : 1))
            .animation(.easeOut(duration: 0.15), value: focused)

            Group {
                if let (engine, terms) = route(query, engines: engines) {
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.turn.down.right").foregroundStyle(.secondary)
                        EngineBadge(text: engine.keyword, color: EngineBadge.color(at: engines.firstIndex(of: engine) ?? 0))
                        Text(engine.name).fontWeight(.semibold)
                        Text("“\(terms)”").foregroundStyle(.secondary)
                        Text("· Return to open").foregroundStyle(.tertiary)
                    }
                } else if let example, let first = engines.first {
                    Text("“\(example.engine.keyword) apple” searches \(example.engine.name). Without a keyword, it searches \(first.name).")
                        .foregroundStyle(.secondary)
                }
            }
            .font(.callout)
            .padding(.leading, 4)
            .accessibilityElement(children: .combine)
        }
    }
}

private struct EngineCard: View {
    let store: EngineStore

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Text("Keyword").frame(width: badgeWidth, alignment: .leading)
                Text("Engine")
                Spacer()
            }
            .font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
            .padding(.horizontal, 16).padding(.vertical, 8)

            Divider()
            ViewThatFits(in: .vertical) {
                rows
                ScrollView { rows }
            }
        }
        .background(.quinary, in: .rect(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.separator))
        .frame(maxHeight: .infinity, alignment: .top)
    }

    /// One width for every badge so engine names line up; grows to fit the longest keyword.
    private var badgeWidth: CGFloat {
        let longest = store.list.engines.map(\.keyword.count).max() ?? 0
        return min(150, max(76, CGFloat(longest) * 8.5 + 24))
    }

    private var rows: some View {
        VStack(spacing: 0) {
            // The row id comes from the store, not the position, so removing a row doesn't hand its state to the next one.
            ForEach(Array(store.rows.enumerated()), id: \.element.id) { index, row in
                if index > 0 { Divider().padding(.leading, badgeWidth + 28) } // aligns with the engine name
                EngineRow(engine: row.engine, color: EngineBadge.color(at: index), badgeWidth: badgeWidth,
                          canRemove: store.list.engines.count > 1,
                          remove: { store.remove(id: row.id) }) { store.setKeyword($0, id: row.id) }
            }
        }
    }
}

private struct EngineRow: View {
    let engine: Engine
    let color: Color
    let badgeWidth: CGFloat
    let canRemove: Bool
    let remove: () -> Void
    let commit: (String) -> Void
    @State private var hovering = false
    @FocusState private var removeFocused: Bool

    var body: some View {
        HStack(spacing: 12) {
            KeywordField(engine: engine, color: color, width: badgeWidth, commit: commit)
            VStack(alignment: .leading, spacing: 1) {
                Text(engine.name).font(.body.weight(.medium))
                Text(URL(string: engine.url)?.host() ?? engine.url)
                    .font(.caption).foregroundStyle(.secondary)
                    .help(engine.url)
            }
            Spacer()
            if canRemove {
                Button("Remove \(engine.name)", systemImage: "minus.circle", action: remove)
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .foregroundStyle(.secondary)
                    .help("Remove \(engine.name)")
                    .focused($removeFocused)
                    .opacity(hovering || removeFocused ? 1 : 0) // on hover or keyboard focus; VoiceOver always reaches it
                    .animation(.easeOut(duration: 0.12), value: hovering || removeFocused)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 9)
        .contentShape(.rect)
        .onHover { hovering = $0 }
        .contextMenu { if canRemove { Button("Remove \(engine.name)", action: remove) } }
    }
}

/// Small keyword badge for the try-it preview.
private struct EngineBadge: View {
    let text: String
    let color: Color
    @Environment(\.colorScheme) private var scheme
    /// The first engine is the no-keyword default, so it alone carries the accent.
    static func color(at index: Int) -> Color { index == 0 ? .brand : .primary }

    var body: some View {
        Text(text)
            .font(.system(.caption, design: .monospaced).weight(.semibold))
            .foregroundStyle(color.ink(scheme))
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(color.opacity(0.16), in: .rect(cornerRadius: 5))
            .accessibilityHidden(true)
    }
}

/// The engine's badge, and the place to edit its keyword.
private struct KeywordField: View {
    let engine: Engine
    let color: Color
    let width: CGFloat
    let commit: (String) -> Void
    @State private var draft = ""
    @State private var hovering = false
    @FocusState private var focused: Bool
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        TextField("Keyword", text: $draft)
            .textFieldStyle(.plain)
            .font(.system(.body, design: .monospaced).weight(.semibold))
            .foregroundStyle(color.ink(scheme))
            .multilineTextAlignment(.center)
            .frame(width: width, height: 28)
            .background(color.opacity(focused ? 0.26 : hovering ? 0.22 : 0.15), in: .rect(cornerRadius: 7))
            .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(color.opacity(focused ? 0.9 : hovering ? 0.35 : 0), lineWidth: focused ? 2 : 1))
            .animation(.easeOut(duration: 0.15), value: focused)
            .animation(.easeOut(duration: 0.12), value: hovering)
            .onHover { hovering = $0 }
            .help("Click to change the keyword")
            .focused($focused)
            .accessibilityLabel("Keyword for \(engine.name)")
            .onSubmit(save)
            .onChange(of: focused) { if !focused { save() } } // clicking away must not leave an unsaved value on screen
            .onAppear { draft = engine.keyword }
            .onChange(of: engine.keyword) { draft = engine.keyword }
    }

    private func save() {
        guard draft != engine.keyword else { return }
        commit(draft)
        draft = engine.keyword // shows the saved value, or reverts if the store rejected it
    }
}

struct JSONDocument: FileDocument {
    static let readableContentTypes: [UTType] = [.json]
    var data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}
