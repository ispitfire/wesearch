import AppKit
import SafariServices
import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    let store: EngineStore
    @State private var importing = false
    @State private var exporting = false
    @State private var exportDoc: JSONDocument?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Enable wesearch in Safari → Settings → Extensions.")
                Spacer()
                Button("Open Safari Settings…") {
                    SFSafariApplication.showPreferencesForExtension(withIdentifier: "com.wesearch.prototype.Extension")
                }
            }
            Text("Type a keyword before your search, for example “g apple” or “ddg apple”.")
                .foregroundStyle(.secondary)

            List {
                ForEach(Array(store.list.engines.enumerated()), id: \.offset) { index, engine in
                    EngineRow(engine: engine) { store.setKeyword($0, at: index) }
                }
            }

            if let error = store.error {
                Text(error).foregroundStyle(.red).accessibilityLabel("Error: \(error)")
            }

            HStack {
                Button("Import JSON…") { importing = true }
                Button("Export JSON…") {
                    do {
                        exportDoc = JSONDocument(data: try store.exportData())
                        exporting = true
                    } catch {
                        store.error = "Couldn't export: \(error.localizedDescription)"
                    }
                }
            }
        }
        .padding()
        .frame(minWidth: 560, minHeight: 420)
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            if case .success(let url) = result { store.importJSON(from: url) }
        }
        .fileExporter(isPresented: $exporting, document: exportDoc, contentType: .json, defaultFilename: "wesearch-engines.json") { _ in }
        .task {
            for await _ in NotificationCenter.default.notifications(named: NSApplication.didBecomeActiveNotification) { store.reload() }
        }
    }
}

private struct EngineRow: View {
    let engine: Engine
    let commit: (String) -> Void
    @State private var draft = ""

    var body: some View {
        HStack {
            Text(engine.name).frame(width: 110, alignment: .leading)
            TextField("Keyword", text: $draft)
                .frame(width: 80)
                .accessibilityLabel("Keyword for \(engine.name)")
                .onSubmit {
                    commit(draft)
                    draft = engine.keyword
                }
            Text(engine.url).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
        }
        .onAppear { draft = engine.keyword }
        .onChange(of: engine.keyword) { draft = engine.keyword }
    }
}

struct JSONDocument: FileDocument {
    static let readableContentTypes: [UTType] = [.json]
    var data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}
