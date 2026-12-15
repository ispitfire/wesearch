import SwiftUI

/// Pick a ready-made engine, or describe your own.
struct AddEngineSheet: View {
    let store: EngineStore
    @Environment(\.dismiss) private var dismiss
    @State private var filter = ""
    @FocusState private var filterFocused: Bool
    @State private var name = ""
    @State private var keyword = ""
    @State private var url = ""
    /// Local on purpose: the main window's banner (`store.error`) is not this sheet's to clear.
    @State private var error: String?

    private var matches: [CatalogEntry] {
        let q = filter.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return EngineStore.catalog }
        return EngineStore.catalog.filter { e in
            e.name.lowercased().contains(q) || e.keywords.contains { $0.lowercased().hasPrefix(q) }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Add an engine").font(.title2.weight(.semibold))
            TextField("Search engines", text: $filter)
                .textFieldStyle(.roundedBorder)
                .focused($filterFocused)
                .onAppear { filterFocused = true } // start typing straight away

            List(matches) { entry in
                CatalogRow(entry: entry, keyword: store.list.freeKeyword(for: entry),
                           added: store.list.contains(url: entry.url)) {
                    error = store.add(entry)
                }
            }
            .listStyle(.inset)
            .frame(minHeight: 260)
            .overlay { if matches.isEmpty { Text("No engine matches “\(filter)”. Add it below.").foregroundStyle(.secondary) } }

            Divider()
            Text("Your own engine").font(.headline)
            Grid(alignment: .leading, verticalSpacing: 8) {
                GridRow {
                    TextField("Name", text: $name).textFieldStyle(.roundedBorder)
                    TextField("Keyword", text: $keyword).textFieldStyle(.roundedBorder).frame(width: 110)
                        .font(.system(.body, design: .monospaced))
                }
                GridRow {
                    TextField("Search URL, e.g. https://example.com/search?q={query}", text: $url)
                        .textFieldStyle(.roundedBorder)
                        .gridCellColumns(2)
                }
            }
            Text("Put {query} (or %s) where the search terms go.").font(.callout).foregroundStyle(.secondary)

            if let error {
                Label(error, systemImage: "exclamationmark.triangle.fill").foregroundStyle(Color.danger)
            }

            HStack {
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Add Engine", action: addCustom)
                    .keyboardShortcut(.defaultAction)
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || url.isEmpty)
            }
        }
        .padding(20)
        .frame(width: 520, height: 600)
    }

    private func addCustom() {
        let entry = CatalogEntry(name: name.trimmingCharacters(in: .whitespaces), keywords: [],
                                 url: url.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "%s", with: "{query}"))
        let typed = keyword.trimmingCharacters(in: .whitespaces)
        error = store.add(entry, keyword: typed.isEmpty ? nil : typed)
        if error == nil { name = ""; keyword = ""; url = "" }
    }
}

private struct CatalogRow: View {
    let entry: CatalogEntry
    let keyword: String
    let added: Bool
    let add: () -> Void

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 1) {
                Text(entry.name)
                Text(URL(string: entry.url)?.host() ?? entry.url).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if added {
                Text("Added").foregroundStyle(.secondary)
            } else {
                Text(keyword).font(.system(.callout, design: .monospaced)).foregroundStyle(.secondary)
                    .help("Keyword it will get. You can change it after.")
                Button("Add", action: add).accessibilityLabel("Add \(entry.name) as \(keyword)")
            }
        }
        .padding(.vertical, 2)
    }
}
