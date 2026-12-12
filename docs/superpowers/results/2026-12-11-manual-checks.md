# wesearch prototype: manual check results

Build: `build/Build/Products/Debug/WeSearch.app` (Debug, unsigned extension). Extension unit tests: 17/17 pass.

## 1. Safari setup and permission wording

Turning the extension on shows no prompt. Safari lists the permission in Settings → Extensions → WeSearch Extension:

> **Browsing History and Tracking Information**
> Can see your browsing history and send information to webpages you visit, which can be used to track you across:
> • bing.com • duckduckgo.com • ecosia.org • google.com • search.yahoo.com

This text comes from `declarativeNetRequestWithHostAccess` plus `host_permissions` for the five search sites, so the redirect design can't avoid it. The list does stay limited to those five sites.

## 2. Safari address bar

Pass (Google as Safari's engine, all five sites set to Allow):

| Typed | Landed on |
|---|---|
| `ddg apple` | DuckDuckGo "apple" |
| `G apple` | Google "apple" |
| `g g apple` | Google "g apple" |
| `go apple` | Google "go apple" (no redirect) |

Not run: Bing and DuckDuckGo as Safari's engine (covered only by the unit tests and simulation).

## 3. Spotlight

Baseline pass: with Chrome as the default browser and the extension not yet loaded in Chrome, Spotlight's web result for `ddg apple` opened a Google search in Chrome as expected. Spotlight hands off to the default browser's normal search URL, so redirection depends on the extension in that browser. Re-run after step 4: pass. Spotlight's web result for `ddg apple` landed on DuckDuckGo "apple" in Chrome.

Not run: Spotlight with Safari as the default browser.

## 4. Chrome

Pass: loaded unpacked from `extension/` with Developer mode, no errors reported. `ddg apple` in Chrome's address bar landed on DuckDuckGo "apple".

## 5. Extension settings page

Pass (Chrome options page):
- Renamed `ddg` to `duck`; `duck apple` landed on DuckDuckGo "apple".
- Export downloaded a JSON file with the renamed keyword.
- Importing a file whose keywords `dup` and `DUP` clash showed an error, and the list stayed unchanged.

## 6. WeSearch app window

- Rename `b` → `bing` in the app: saved to the app-group file (`~/Library/Group Containers/GU6BGJUJ77.com.wesearch.prototype/engines.json`).
- Sync app → Safari: pass. `bing apple` in Safari landed on Bing. It first failed because Safari had a second, temporary copy of the extension (loaded from `extension/` with no containing app, so it can't sync). After removing that copy, the app-bundled extension picked up the rename. The extension polls the app once a minute, so a rename can take up to 60 s to reach Safari.
- Export, re-import of the export, and import of a truncated JSON file: pass. The broken file showed an error and the list stayed unchanged.

Note: steps 2 and 5 first ran while both Safari copies were installed. `ddg apple` and `g g apple` were re-checked in Safari with only the app-bundled copy installed: pass.

## Summary

All six checks pass. Not run: Bing or DuckDuckGo as Safari's engine (unit tests and simulation only), and Spotlight with Safari as the default browser.

## Re-check after review fixes (30cdd79)

Pass: after rebuilding with the review fixes, `ddg apple` in Safari landed on DuckDuckGo "apple", and renaming a keyword in WeSearch.app reached Safari. This confirms that detecting Safari by its `safari-web-extension:` URLs works.
