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

/// A ready-made engine the user can add; `keywords` are suggestions, best first.
public struct CatalogEntry: Codable, Equatable, Sendable, Identifiable {
    public let name: String
    public let keywords: [String]
    public let url: String
    public var id: String { url }
    public init(name: String, keywords: [String], url: String) {
        self.name = name
        self.keywords = keywords
        self.url = url
    }
}

public enum EngineListError: Error, Equatable {
    case badVersion, emptyKeyword, keywordHasWhitespace, emptyName, missingQueryPlaceholder, notWebURL
    case noEngines, tooManyEngines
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
        guard !engines.isEmpty else { throw EngineListError.noEngines }
        guard engines.count <= Self.maxEngines else { throw EngineListError.tooManyEngines }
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

    /// Each engine needs ~10 regex redirect rules in the extension; Chrome allows 1000.
    public static let maxEngines = 60

    /// The entry's first unused keyword, else its name squashed to letters (then name2, name3…).
    public func freeKeyword(for entry: CatalogEntry) -> String {
        let used = Set(engines.map { $0.keyword.lowercased() })
        if let pick = entry.keywords.first(where: { !used.contains($0.lowercased()) }) { return pick }
        let squashed = String(entry.name.lowercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber) })
        let base = squashed.isEmpty ? "engine" : squashed
        var keyword = base
        var n = 2
        while used.contains(keyword) { keyword = "\(base)\(n)"; n += 1 }
        return keyword
    }

    public func adding(_ entry: CatalogEntry, keyword: String? = nil) throws -> EngineList {
        let next = EngineList(version: version, engines: engines + [Engine(keyword: keyword ?? freeKeyword(for: entry), name: entry.name, url: entry.url)])
        try next.validate()
        return next
    }

    public func removing(at index: Int) throws -> EngineList {
        var rest = engines
        rest.remove(at: index)
        let next = EngineList(version: version, engines: rest)
        try next.validate()
        return next
    }

    /// Same engine whether or not the URL has "www.".
    public func contains(url: String) -> Bool {
        func key(_ u: String) -> Substring {
            var s = Substring(u.lowercased())
            for prefix in ["https://", "http://", "www."] where s.hasPrefix(prefix) { s = s.dropFirst(prefix.count) }
            return s
        }
        return engines.contains { key($0.url) == key(url) }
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
