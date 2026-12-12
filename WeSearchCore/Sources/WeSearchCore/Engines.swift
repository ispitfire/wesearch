import Foundation

public struct Engine: Codable, Hashable, Sendable {
    public var keyword: String
    public var name: String
    public var url: String

    public init(keyword: String, name: String, url: String) {
        self.keyword = keyword
        self.name = name
        self.url = url
    }
}

public struct EngineList: Codable, Equatable, Sendable {
    public var version: Int
    public var engines: [Engine]

    public init(version: Int = 1, engines: [Engine]) {
        self.version = version
        self.engines = engines
    }
}

public enum EngineListError: Error, Equatable {
    case badVersion, emptyKeyword, keywordHasWhitespace, emptyName, missingQueryPlaceholder, notWebURL
    case duplicateKeyword(String)
}

extension EngineList {
    /// Decodes and validates; throws DecodingError or EngineListError.
    public static func decode(_ data: Data) throws -> EngineList {
        let list = try JSONDecoder().decode(EngineList.self, from: data)
        try list.validate()
        return list
    }

    public func validate() throws {
        guard version == 1 else { throw EngineListError.badVersion }
        var seen = Set<String>()
        for engine in engines {
            guard !engine.keyword.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw EngineListError.emptyKeyword }
            guard engine.keyword.rangeOfCharacter(from: .whitespacesAndNewlines) == nil else { throw EngineListError.keywordHasWhitespace }
            guard !engine.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw EngineListError.emptyName }
            guard engine.url.contains("{query}") else { throw EngineListError.missingQueryPlaceholder }
            // The app opens these with NSWorkspace, so anything but http(s) could launch apps, files or mounts.
            let scheme = engine.url.lowercased()
            guard scheme.hasPrefix("http://") || scheme.hasPrefix("https://") else { throw EngineListError.notWebURL }
            guard seen.insert(engine.keyword.lowercased()).inserted else { throw EngineListError.duplicateKeyword(engine.keyword) }
        }
    }

    public static let defaults: EngineList = {
        // The bundled defaults are part of the build; failing to load them is a programmer error.
        #if SWIFT_PACKAGE
        let bundle = Bundle.module
        #else
        let bundle = Bundle.main // compiled straight into the app target, which bundles the JSON
        #endif
        let url = bundle.url(forResource: "default-engines", withExtension: "json")!
        return try! decode(Data(contentsOf: url))
    }()
}

private let queryAllowed: CharacterSet = {
    var set = CharacterSet.urlQueryAllowed
    set.remove(charactersIn: "&+=#")
    return set
}()

/// "ddg apple" → (DuckDuckGo, "apple"); no keyword match → (first engine, whole query).
public func route(_ query: String, engines: [Engine]) -> (engine: Engine, terms: String)? {
    let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
    guard let first = engines.first, !trimmed.isEmpty else { return nil }
    let parts = trimmed.split(maxSplits: 1, whereSeparator: \.isWhitespace)
    if parts.count == 2,
       let match = engines.first(where: { $0.keyword.lowercased() == parts[0].lowercased() }) {
        return (match, parts[1].trimmingCharacters(in: .whitespacesAndNewlines))
    }
    return (first, trimmed)
}

/// "ddg apple" → DuckDuckGo search for "apple"; no keyword match → first engine with the whole query.
public func searchURL(for query: String, engines: [Engine]) -> URL? {
    guard let (engine, terms) = route(query, engines: engines),
          let encoded = terms.addingPercentEncoding(withAllowedCharacters: queryAllowed) else { return nil }
    return URL(string: engine.url.replacingOccurrences(of: "{query}", with: encoded))
}

/// wesearch://search?q=... → the decoded query; anything else → nil.
public func searchQuery(fromSchemeURL url: URL) -> String? {
    guard url.scheme?.lowercased() == "wesearch", url.host?.lowercased() == "search",
          let q = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "q" })?.value
    else { return nil }
    return q
}
