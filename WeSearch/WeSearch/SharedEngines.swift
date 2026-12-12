import Foundation

/// The engine list file in the app group, shared by the app and the Safari extension's native handler.
/// Compiled into both targets; the extension targets macOS 12, so no newer URL APIs here.
enum SharedEngines {
    static let fileURL: URL? = {
        guard let group = Bundle.main.object(forInfoDictionaryKey: "WeSearchAppGroup") as? String else { return nil }
        return FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)?
            .appendingPathComponent("engines.json")
    }()

    /// nil when the file is missing or invalid.
    static func load() -> EngineList? {
        guard let url = fileURL, let data = try? Data(contentsOf: url) else { return nil }
        return try? EngineList.decode(data)
    }

    static func save(_ list: EngineList) throws {
        try list.validate()
        guard let url = fileURL else { throw CocoaError(.fileNoSuchFile) } // app-group entitlement missing
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(list).write(to: url, options: .atomic)
    }
}
