import Foundation
import Observation

@MainActor @Observable final class EngineStore {
    private(set) var list: EngineList
    /// One id per engine, same order as `list.engines`, so a row keeps its state through keyword edits and removals.
    private(set) var rowIDs: [UUID] = []
    var error: String?

    struct Row: Identifiable {
        let id: UUID
        let engine: Engine
    }

    var rows: [Row] { zip(rowIDs, list.engines).map(Row.init) }

    /// Where the app kept its list before it moved to the app group (app-only, Safari never saw it).
    private static let legacyFileURL = URL.applicationSupportDirectory.appending(path: "wesearch/engines.json")

    /// Set when the saved file exists but didn't decode; the first save copies it aside.
    private var unreadableFile: URL?

    init() {
        if let shared = SharedEngines.load() {
            list = shared
        } else if let url = SharedEngines.fileURL, FileManager.default.fileExists(atPath: url.path) {
            // Present but invalid: show defaults, and copy the file aside before anything overwrites it.
            list = .defaults
            unreadableFile = url
            error = "Couldn't read your saved engine list, so WeSearch is showing the default engines. Changing anything replaces it, after saving a copy as engines.unreadable.json."
        } else {
            list = (try? Data(contentsOf: Self.legacyFileURL)).flatMap { try? EngineList.decode($0) } ?? .defaults
            try? SharedEngines.save(list) // the Safari extension reads this file
        }
        rowIDs = list.engines.map { _ in UUID() }
    }

    /// Picks up edits made in Safari's extension settings.
    func reload() {
        guard let shared = SharedEngines.load() else { return }
        // The file reads fine again (an extension rewrote it): nothing left to back up, and the warning is stale.
        if unreadableFile != nil { unreadableFile = nil; error = nil }
        guard shared != list else { return }
        // Same count keeps the ids, so rows (and a keyword being edited) aren't rebuilt on every app activation.
        if shared.engines.count != list.engines.count { rowIDs = shared.engines.map { _ in UUID() } }
        list = shared
        assert(rowIDs.count == list.engines.count, "rowIDs must stay in step with the engines")
    }

    func setKeyword(_ keyword: String, at index: Int) {
        guard list.engines.indices.contains(index) else { return }
        var next = list
        next.engines[index].keyword = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        apply(next)
    }

    /// Ready-made engines from the bundled catalog.json (shared with the extension).
    static let catalog: [CatalogEntry] = {
        struct File: Decodable { let engines: [CatalogEntry] }
        guard let url = Bundle.main.url(forResource: "catalog", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode(File.self, from: data).engines) ?? []
    }()

    /// Returns nil when the engine was added, else why not. The caller shows it, so the main window's banner is left alone.
    func add(_ entry: CatalogEntry, keyword: String? = nil) -> String? {
        do {
            return commit(try list.adding(entry, keyword: keyword), ids: rowIDs + [UUID()])
        } catch let e as EngineListError {
            return Self.describe(e)
        } catch {
            return "Couldn't add \(entry.name): \(error.localizedDescription)"
        }
    }

    func remove(at index: Int) {
        guard list.engines.indices.contains(index) else { return }
        do {
            var ids = rowIDs
            ids.remove(at: index)
            apply(try list.removing(at: index), ids: ids)
        } catch let e as EngineListError {
            error = Self.describe(e)
        } catch {
            self.error = "Couldn't remove that engine: \(error.localizedDescription)"
        }
    }

    func importJSON(from url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let imported = try EngineList.decode(Data(contentsOf: url))
            apply(imported, ids: imported.engines.map { _ in UUID() })
        } catch let e as EngineListError {
            error = "Couldn't import: \(Self.describe(e))"
        } catch {
            self.error = "Couldn't import: that file isn't a WeSearch engine list."
        }
    }

    func exportData() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .withoutEscapingSlashes]
        return try encoder.encode(list)
    }

    /// Saves `next` and shows it; the main window's banner reports a failure.
    private func apply(_ next: EngineList, ids: [UUID]? = nil) {
        if let message = commit(next, ids: ids) { error = message }
    }

    /// Saves and publishes `next` (`ids` when the row set changed; nil keeps them). Returns why it failed, else nil.
    private func commit(_ next: EngineList, ids: [UUID]? = nil) -> String? {
        if let bad = unreadableFile {
            let fm = FileManager.default
            let backup = bad.deletingLastPathComponent().appendingPathComponent("engines.unreadable.json")
            let staged = backup.appendingPathExtension("tmp")
            // Stage the copy first so an older backup survives a failed copy.
            do {
                try? fm.removeItem(at: staged)
                try fm.copyItem(at: bad, to: staged)
                if fm.fileExists(atPath: backup.path) { _ = try fm.replaceItemAt(backup, withItemAt: staged) }
                else { try fm.moveItem(at: staged, to: backup) }
            } catch {
                try? fm.removeItem(at: staged)
                return "Couldn't keep a copy of your unreadable engine list, so nothing was changed."
            }
        }
        do {
            try SharedEngines.save(next)
        } catch let e as EngineListError {
            return Self.describe(e)
        } catch {
            return "Couldn't save your engines: \(error.localizedDescription)"
        }
        list = next
        if let ids { rowIDs = ids }
        assert(rowIDs.count == list.engines.count, "rowIDs must stay in step with the engines")
        unreadableFile = nil
        error = nil
        return nil
    }

    static func describe(_ e: EngineListError) -> String {
        switch e {
        case .badVersion: "This engine list is from a different version of WeSearch."
        case .emptyKeyword: "Every engine needs a keyword."
        case .keywordHasWhitespace: "Keywords can't contain spaces."
        case .emptyName: "Every engine needs a name."
        case .missingQueryPlaceholder: "Each engine URL needs {query} where the search terms go."
        case .notWebURL: "Engine URLs must start with http:// or https://."
        case .noEngines: "WeSearch needs at least one engine."
        case .tooManyEngines: "WeSearch holds up to \(EngineList.maxEngines) engines. Remove one first."
        case .duplicateKeyword(let k): "Keyword \"\(k)\" is already used by another engine."
        }
    }
}
