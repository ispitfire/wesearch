import Foundation
import Observation

@MainActor @Observable final class EngineStore {
    private(set) var list: EngineList
    var error: String?

    private static let fileURL: URL = {
        let dir = URL.applicationSupportDirectory.appending(path: "wesearch", directoryHint: .isDirectory)
        return dir.appending(path: "engines.json")
    }()

    init() {
        if let data = try? Data(contentsOf: Self.fileURL), let saved = try? EngineList.decode(data) {
            list = saved
        } else {
            list = .defaults
        }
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
            try next.validate()
            try FileManager.default.createDirectory(at: Self.fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(next)
            try data.write(to: Self.fileURL, options: .atomic)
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
        case .duplicateKeyword(let k): "Keyword \"\(k)\" is already used."
        }
    }
}
