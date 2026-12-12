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

    /// The browser extensions' protocol, for Safari's handler and Chrome's native host:
    /// {type: "get"} → {engineList: list | null}; {type: "set", engineList} → {ok: true} | {error}.
    static func reply(to message: [String: Any]?) -> [String: Any] {
        switch message?["type"] as? String {
        case "get":
            guard let list = SharedEngines.load(),
                  let json = try? JSONSerialization.jsonObject(with: JSONEncoder().encode(list))
            else { return ["engineList": NSNull()] }
            return ["engineList": json]
        case "set":
            // isValidJSONObject first: data(withJSONObject:) raises an uncatchable exception on anything else.
            guard let raw = message?["engineList"], JSONSerialization.isValidJSONObject(raw),
                  let data = try? JSONSerialization.data(withJSONObject: raw),
                  let list = try? EngineList.decode(data)
            else { return ["error": "That isn't a valid WeSearch engine list."] }
            do {
                try SharedEngines.save(list)
                return ["ok": true]
            } catch {
                return ["error": "The WeSearch app couldn't save the engine list."]
            }
        default:
            return ["error": "Unknown message."]
        }
    }
}
