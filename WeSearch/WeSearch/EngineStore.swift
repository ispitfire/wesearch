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
            error = "Your saved engine list couldn't be read, so defaults are shown. Fix or import a list to replace it."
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
            error = "Import rejected: \(Self.describe(e))"
        } catch {
            self.error = "Import rejected: that file isn't a valid wesearch engine list."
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
            self.error = "Couldn't save engines: \(error.localizedDescription)"
        }
    }

    static func describe(_ e: EngineListError) -> String {
        switch e {
        case .badVersion: "Unsupported version (expected 1)."
        case .emptyKeyword: "A keyword is empty."
        case .keywordHasWhitespace: "Keywords can't contain spaces."
        case .emptyName: "An engine name is empty."
        case .missingQueryPlaceholder: "An engine URL is missing {query}."
        case .notWebURL: "Engine URLs must start with http:// or https://."
        case .duplicateKeyword(let k): "Keyword \"\(k)\" is already used."
        }
    }
}
