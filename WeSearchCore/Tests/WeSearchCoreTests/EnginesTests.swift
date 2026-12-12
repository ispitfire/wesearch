import Foundation
import Testing
@testable import WeSearchCore

private let engines = EngineList.defaults.engines
private func url(_ q: String) -> String? { searchURL(for: q, engines: engines)?.absoluteString }
private func list(_ engines: [Engine], version: Int = 1) -> EngineList { EngineList(version: version, engines: engines) }
private func engine(_ keyword: String, _ name: String = "N", _ url: String = "https://n/?q={query}") -> Engine {
    Engine(keyword: keyword, name: name, url: url)
}

@Test func defaultsLoad() {
    #expect(engines.count == 6)
    #expect(engines.first?.keyword == "g")
}

@Test func keywordRoutesToEngine() { #expect(url("ddg apple") == "https://duckduckgo.com/?q=apple") }
@Test func keywordIsCaseInsensitive() { #expect(url("G apple") == "https://www.google.com/search?q=apple") }
@Test func prefixWordIsNotKeyword() { #expect(url("go apple") == "https://www.google.com/search?q=go%20apple") }
@Test func noKeywordUsesFirstEngine() { #expect(url("apple pie") == "https://www.google.com/search?q=apple%20pie") }
@Test func keywordAloneUsesFirstEngine() { #expect(url("ddg") == "https://www.google.com/search?q=ddg") }
@Test func specialCharsEncoded() { #expect(url("g a&b=c") == "https://www.google.com/search?q=a%26b%3Dc") }
@Test func blankQueryIsNil() {
    #expect(url("  ") == nil)
    #expect(searchURL(for: "g apple", engines: []) == nil)
}

@Test func schemeURLParsed() {
    #expect(searchQuery(fromSchemeURL: URL(string: "wesearch://search?q=ddg%20apple")!) == "ddg apple")
    #expect(searchQuery(fromSchemeURL: URL(string: "wesearch://other?q=x")!) == nil)
    #expect(searchQuery(fromSchemeURL: URL(string: "https://search?q=x")!) == nil)
}

@Test func validationRejects() {
    let cases: [(EngineList, EngineListError)] = [
        (list([engine("g")], version: 2), .badVersion),
        (list([engine("")]), .emptyKeyword),
        (list([engine("a b")]), .keywordHasWhitespace),
        (list([engine("g", "")]), .emptyName),
        (list([engine("g", "N", "https://n/")]), .missingQueryPlaceholder),
        (list([engine("g", "N", "smb://evil/{query}")]), .notWebURL),
        (list([engine("g", "N", "file:///tmp/{query}")]), .notWebURL),
        (list([engine("g"), engine("G")]), .duplicateKeyword("G")),
    ]
    for (bad, expected) in cases {
        #expect(throws: expected) { try bad.validate() }
    }
}

@Test func roundTrip() throws {
    let data = try JSONEncoder().encode(EngineList.defaults)
    #expect(try EngineList.decode(data) == EngineList.defaults)
}

@Test func decodeRejectsInvalidList() {
    let data = Data(#"{"version":1,"engines":[{"keyword":"g","name":"A","url":"https://a/?q={query}"},{"keyword":"g","name":"B","url":"https://b/?q={query}"}]}"#.utf8)
    #expect(throws: EngineListError.duplicateKeyword("g")) { try EngineList.decode(data) }
}

@Test func routeNamesTheEngineAndTerms() {
    let engines = EngineList.defaults.engines
    #expect(route("DDG  apple pie", engines: engines)?.engine.name == "DuckDuckGo")
    #expect(route("DDG  apple pie", engines: engines)?.terms == "apple pie")
    #expect(route("go apple", engines: engines)?.engine.name == engines[0].name)
    #expect(route("go apple", engines: engines)?.terms == "go apple")
    #expect(route("   ", engines: engines) == nil)
}

@Test func addingTakesFirstFreeKeywordThenName() throws {
    let brave = CatalogEntry(name: "Brave", keywords: ["b"], url: "https://search.brave.com/search?q={query}")
    #expect(EngineList.defaults.freeKeyword(for: brave) == "brave") // Bing has b
    let added = try EngineList.defaults.adding(brave)
    #expect(added.engines.last == Engine(keyword: "brave", name: "Brave", url: brave.url))
    #expect(added.freeKeyword(for: brave) == "brave2")
    #expect(throws: EngineListError.notWebURL) {
        try EngineList.defaults.adding(CatalogEntry(name: "E", keywords: ["e"], url: "file:///{query}"))
    }
}

@Test func addedEnginesRecognisedByURL() {
    #expect(EngineList.defaults.contains(url: "https://youtube.com/results?search_query={query}"))
    #expect(!EngineList.defaults.contains(url: "https://kagi.com/search?q={query}"))
}

@Test func removingKeepsOneEngine() throws {
    #expect(try EngineList.defaults.removing(at: 1).engines.count == engines.count - 1)
    #expect(throws: EngineListError.noEngines) { try list([engine("g")]).removing(at: 0) }
}

@Test func engineCountCapped() {
    let many = (0..<61).map { engine("k\($0)") }
    #expect(throws: EngineListError.tooManyEngines) { try list(many).validate() }
    #expect(throws: Never.self) { try list(Array(many.prefix(60))).validate() }
}
