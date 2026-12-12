import Foundation
import Observation

@MainActor @Observable final class EngineStore {
    private(set) var list: EngineList
    var error: String?

    /// Where the app kept its list before it moved to the app group (app-only, Safari never saw it).
    private static let legacyFileURL = URL.applicationSupportDirectory.appending(path: "wesearch/engines.json")

    init() {
        if let shared = SharedEngines.load() {
            list = shared
        } else if let url = SharedEngines.fileURL, FileManager.default.fileExists(atPath: url.path) {
            // Present but invalid: keep the user's file untouched rather than overwrite it with defaults.
            list = .defaults
            error = "Couldn't read your saved engine list, so WeSearch is showing the default engines. Import a list to replace it."
        } else {
            list = (try? Data(contentsOf: Self.legacyFileURL)).flatMap { try? EngineList.decode($0) } ?? .defaults
            try? SharedEngines.save(list) // the Safari extension reads this file
        }
    }

    /// Picks up edits made in Safari's extension settings.
    func reload() {
        if let shared = SharedEngines.load() { list = shared }
    }

    func setKeyword(_ keyword: String, at index: Int) {
        guard list.engines.indices.contains(index) else { return }
        var next = list
        next.engines[index].keyword = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        apply(next)
    }

    func importJSON(from url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            apply(try EngineList.decode(Data(contentsOf: url)))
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

    private func apply(_ next: EngineList) {
        do {
            try SharedEngines.save(next)
            list = next
            error = nil
        } catch let e as EngineListError {
            error = Self.describe(e)
        } catch {
            self.error = "Couldn't save your engines: \(error.localizedDescription)"
        }
    }

    static func describe(_ e: EngineListError) -> String {
        switch e {
        case .badVersion: "This engine list is from a different version of WeSearch."
        case .emptyKeyword: "Every engine needs a keyword."
        case .keywordHasWhitespace: "Keywords can't contain spaces."
        case .emptyName: "Every engine needs a name."
        case .missingQueryPlaceholder: "Each engine URL needs {query} where the search terms go."
        case .notWebURL: "Engine URLs must start with http:// or https://."
        case .duplicateKeyword(let k): "Keyword \"\(k)\" is already used by another engine."
        }
    }
}
