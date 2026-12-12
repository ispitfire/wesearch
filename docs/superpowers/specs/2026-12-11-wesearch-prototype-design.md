# wesearch prototype — design

Date: 2026-12-11 · Status: draft, awaiting approval

## Intent

Prove the core wesearch idea on a Mac: typing a keyword plus a query (e.g. `g apple`, `ddg apple`) wherever you already search — Spotlight, the Safari address bar, the Chrome address bar — lands you on that engine's results. This is a **prototype** to test the idea, not a shippable product.

## Source brief (verbatim, Mac only)

> Search lets you instantly switch between multiple search engines and even search directly from Spotlight, making browsing faster and more efficient. For example, type "g apple" to search for "apple" using Google, or "ddg apple" to search with DuckDuckGo. Privacy is a top priority: wesearch requests only the permissions it needs. On macOS 14 and later, it requires permission to view browsing history to function properly within Spotlight, Safari, and Google Chrome, but it only accesses the current session's URL to identify the search engine. All processing is done locally, and your personal information never leaves your Mac, ensuring your privacy is fully protected. Key features include:
> • Quickly switch between search engines using shortcuts.
> • Use URL Scheme to search within other apps, such as X (Twitter).
> • Backup and share your search engines using the export and import JSON file feature.

Excluded by the brief: iOS/iPadOS, iCloud/sync, multisearch, random mode, Last Search Token, Shortcuts integration, share extension.

## Goals

1. `g apple` / `ddg apple` typed in Spotlight, Safari, or Chrome ends on Google / DuckDuckGo results for `apple`.
2. Every engine's keyword is user-editable (user decision).
3. A `wesearch://` URL Scheme that triggers the same keyword search from other apps.
4. Export and import the search-engine list as a JSON file.
5. Privacy: only the permissions needed; all processing local; nothing leaves the Mac; the default engine never receives a keyword search (user decision — see "How it works").

## Non-goals (prototype)

- Code signing, notarization, App Store, Chrome Web Store.
- Polished UI, onboarding, app icon.
- Keeping the app's and the extensions' engine lists automatically in sync.
- Regional engine domains (e.g. `google.co.uk`) — *builder call*: main domains only, to keep permissions minimal.
- Distinguishing address-bar searches from searches typed on the engine's own page: a keyword typed in Google's search box also redirects (user decision: accepted; mitigated by editable keywords).

## Anti-goals (failure even if it works)

- Any network call other than the search the user asked for (no analytics, no remote config).
- The extension reading page content, history lists, or URLs of non-search sites.
- Any feature the brief excludes.

## Constraints

- macOS 14+. Xcode 27.2 / Swift 6.4 on the dev machine; Safari and Google Chrome installed.
- Safari extensions built locally need Safari → Develop → "Allow Unsigned Extensions", re-enabled after each Safari restart.
- Chrome extension loaded unpacked via chrome://extensions (Developer mode).

## How it works — rewrite before the request leaves the browser (user decision)

Spotlight and browsers have no custom-keyword hook, so the query is sent toward the user's **default search engine** (Spotlight's "Search the web" opens the default browser on its default engine). The extension registers **declarativeNetRequest redirect rules** that the browser applies *before* the request is sent: if the query parameter starts with a known keyword, the URL is rewritten to the target engine. The default engine never sees `g apple`; the extension's own code never sees URLs at all.

```
Spotlight / address bar: "g apple"
  → browser about to load https://www.bing.com/search?q=g+apple
  → matching DNR rule rewrites it to https://www.google.com/search?q=apple
  → only Google is contacted
```

Rules:
- Watched hosts: `www.google.com`, `www.bing.com`, `duckduckgo.com`, `search.yahoo.com`, `www.ecosia.org`. Query param `q` (Yahoo: `p`).
- One dynamic rule per (watched host × engine), regenerated whenever the engine list changes. `regexFilter` matches the query param beginning with the keyword followed by an encoded space (`+` or `%20`), case-insensitive; `regexSubstitution` builds the engine's template URL with the rest of the query (already URL-encoded) in place of `{query}`.
- Only `main_frame` requests.
- No keyword match, or keyword with nothing after it → no rule matches, nothing happens.
- Loops are impossible: the rewritten query no longer starts with the keyword (`g g apple` → Google `g apple`, one hop — DNR does not re-apply redirects to its own redirect target).
- Back/reload land on the rewritten URL, so they can't re-trigger.

**Fallback (Safari only, if DNR regex redirects prove unreliable there):** a `webNavigation.onBeforeNavigate` watcher + `tabs.update` redirect using the same `engines.js` logic. This reintroduces the default-engine leak in Safari, so it is used only if DNR fails, and the builder reports it.

## Approaches considered

| | Approach | Trade-off |
|---|---|---|
| **A (chosen)** | One shared WebExtension used by Chrome (unpacked) and Safari (wrapped by Xcode's Safari Web Extension target), plus a small SwiftUI Mac app for the URL Scheme and JSON | Tests the real mechanism in all three places. Most setup. |
| B | Chrome extension first, Safari later | Fastest, but skips Safari — the hardest part. |
| — | URL-Scheme-only native app | Dropped: can't catch Spotlight or address-bar searches. |

Redirect mechanism: **rewrite before request (DNR), chosen** — more private, less permission, no Back/reload trap; risk is Safari support. Rejected as primary: watch-then-redirect — matches the brief's wording but leaks the query to the default engine.

## Structure

```
wesearch/
  extension/                    shared WebExtension, Manifest V3
    manifest.json
    background.js               seeds storage, regenerates DNR rules on list change
    engines.js                  pure logic: validate list, build DNR rules, parse keyword query
    default-engines.json
    options.html / options.js   list engines, edit keywords, export JSON, import JSON
    test/engines.test.mjs       node tests for engines.js
  WeSearch.xcodeproj            macOS app + Safari Web Extension target (resources reference ../extension)
  WeSearch/                     SwiftUI app: status/instructions, engine list with editable keywords,
                                URL Scheme handler, JSON export/import
```

## Data: engine list JSON

```json
{
  "version": 1,
  "engines": [
    { "keyword": "g",   "name": "Google",     "url": "https://www.google.com/search?q={query}" },
    { "keyword": "ddg", "name": "DuckDuckGo", "url": "https://duckduckgo.com/?q={query}" }
  ]
}
```

Validation (on import and on keyword edit): `version` is 1; each engine has a non-empty `keyword` with no whitespace, a `name`, and a `url` containing `{query}`; keywords unique (case-insensitive). Invalid → reject the change with a message, keep the current list.

Default list (builder's call): Google `g`, DuckDuckGo `ddg`, Bing `b`, Wikipedia `w`, YouTube `yt`, X `x` (`https://x.com/search?q={query}`).

## Editable keywords

- Extension options page: each engine row has an editable keyword field; save validates and regenerates DNR rules.
- Mac app: same, for its own list.

## Where the engine list lives (prototype call)

Extension: `storage.local`, seeded from `default-engines.json`. Mac app: Application Support `engines.json`, seeded from the same defaults, used for URL Scheme searches. Same file format, so one exported file imports into both. Not auto-synced — accepted for a prototype.

## URL Scheme

`wesearch://search?q=<url-encoded query>` → the app parses the keyword with the same rules and opens the result in the default browser (`NSWorkspace.open`). No keyword match → search the whole query with the first engine in the list.

## Permissions

- Extension: `declarativeNetRequestWithHostAccess`, `storage`, host permissions for the five watched hosts only. No `tabs`, no `webNavigation`, no `<all_urls>` (unless the Safari fallback is needed, which adds `webNavigation` for the watched hosts only). Safari on macOS 14+ will show its website/browsing-history access prompt for the watched hosts — consistent with the brief.
- App: sandbox defaults plus user-selected file read/write for JSON.

## Verification

- `node --test extension/test` — rule generation (per host, `+` and `%20`, case-insensitivity), keyword parse for the URL Scheme, no-match, keyword-only, validation rejects (duplicate, whitespace, missing `{query}`).
- Manual: Chrome `g apple` in omnibox → Google `apple` and Bing (as default) never loaded (DevTools Network); Safari same; Spotlight "Search the web" with each browser as default; edit a keyword and confirm the new one works and the old one doesn't; `open "wesearch://search?q=ddg%20apple"`; export → edit → import round trip in both.

## Left to the builder

MV3 background form per browser, exact regex shapes, app UI layout, Xcode project generation method.
