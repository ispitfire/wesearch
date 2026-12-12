// Engine-list validation and declarativeNetRequest rule generation, shared by background, options and tests.
// Classic script (no `export`): Safari does not support module background scripts.
(() => {

const WATCHED_HOSTS = [
  { host: 'www.google.com', path: '/search', param: 'q' },
  { host: 'www.bing.com', path: '/search', param: 'q' },
  { host: 'duckduckgo.com', path: '/', param: 'q' },
  { host: 'search.yahoo.com', path: '/search', param: 'p' },
  { host: 'www.ecosia.org', path: '/search', param: 'q' },
];

const escapeRegex = (s) => s.replace(/[.*+?^${}()|[\]\\\/]/g, '\\$&');
const isNonEmptyString = (v) => typeof v === 'string' && v.trim() !== '';

function validateEngineList(data) {
  if (data === null || typeof data !== 'object' || Array.isArray(data)) return { ok: false, error: "That file isn't a WeSearch engine list." };
  if (data.version !== 1) return { ok: false, error: 'This engine list is from a different version of WeSearch.' };
  if (!Array.isArray(data.engines) || data.engines.length === 0) return { ok: false, error: "That file has no engines in it." };
  if (data.engines.length > MAX_ENGINES) return { ok: false, error: `WeSearch holds up to ${MAX_ENGINES} engines. Remove one first.` };
  const seen = new Set();
  for (const [i, e] of data.engines.entries()) {
    const at = `Engine ${i + 1}`;
    if (e === null || typeof e !== 'object') return { ok: false, error: `${at} can't be read.` };
    if (!isNonEmptyString(e.keyword)) return { ok: false, error: `${at} has no keyword.` };
    if (/\s/.test(e.keyword)) return { ok: false, error: `Keyword "${e.keyword}" has a space. Keywords can't contain spaces.` };
    if (!isNonEmptyString(e.name)) return { ok: false, error: `${at} has no name.` };
    if (typeof e.url !== 'string' || !e.url.includes('{query}')) return { ok: false, error: `${at}'s URL needs {query} where the search terms go.` };
    if (!/^https?:\/\//i.test(e.url)) return { ok: false, error: `${at}'s URL must start with http:// or https://.` };
    const k = e.keyword.toLowerCase();
    if (seen.has(k)) return { ok: false, error: `Keyword "${e.keyword}" is already used by another engine.` };
    seen.add(k);
  }
  return {
    ok: true,
    list: { version: 1, engines: data.engines.map(({ keyword, name, url }) => ({ keyword, name, url })) },
  };
}

// Each engine needs ~10 regex redirect rules; Chrome allows 1000 regex rules per extension.
const MAX_ENGINES = 60;

/** The entry's first keyword nobody uses, else its name squashed to letters (then name2, name3…). */
function freeKeyword(list, entry) {
  const used = new Set(list.engines.map((e) => e.keyword.toLowerCase()));
  const pick = entry.keywords.find((k) => !used.has(k.toLowerCase()));
  if (pick) return pick;
  const base = entry.name.toLowerCase().replace(/[^a-z0-9]/g, '') || 'engine';
  let k = base;
  for (let n = 2; used.has(k); n++) k = `${base}${n}`;
  return k;
}

function addEngine(list, entry, keyword = freeKeyword(list, entry)) {
  return validateEngineList({ ...list, engines: [...list.engines, { keyword, name: entry.name, url: entry.url }] });
}

function removeEngine(list, index) {
  return validateEngineList({ ...list, engines: list.engines.filter((_, i) => i !== index) });
}

// Same engine whether or not the URL has "www.".
const sameURL = (u) => u.toLowerCase().replace(/^https?:\/\/(www\.)?/, '');
const isAdded = (list, url) => list.engines.some((e) => sameURL(e.url) === sameURL(url));

function withKeyword(list, index, keyword) {
  const engines = list.engines.map((e, i) => (i === index ? { ...e, keyword } : { ...e }));
  return validateEngineList({ ...list, engines });
}

function buildRules(engines) {
  const rules = [];
  for (const { host, path, param } of WATCHED_HOSTS) {
    for (const engine of engines) {
      const loose = encodeURIComponent(engine.keyword);
      // Browsers may send !'()* percent-encoded; encodeURIComponent leaves them bare, so match both forms.
      const strict = loose.replace(/[!'()*]/g, (c) => `%${c.charCodeAt(0).toString(16).toUpperCase()}`);
      // DNR re-checks redirected requests: a leading %20 (trimmed by the engine) stops "g g apple" chaining into "apple".
      const query = WATCHED_HOSTS.some((w) => engine.url.startsWith(`https://${w.host}${w.path}`)) ? '%20\\1' : '\\1';
      // One rule per space encoding: Safari's regex engine rejects alternation ("+|%20") and drops the whole rule.
      for (const keyword of new Set([loose, strict].map(escapeRegex))) for (const space of ['\\+', '%20']) {
        rules.push({
          id: rules.length + 1,
          priority: 1,
          action: {
            type: 'redirect',
            redirect: { regexSubstitution: engine.url.replace(/\\/g, '\\\\').replaceAll('{query}', query) },
          },
          condition: {
            regexFilter: `^https://${escapeRegex(host)}${escapeRegex(path)}\\?(?:[^#]*&)?${param}=${keyword}${space}([^&#]+)`,
            isUrlFilterCaseSensitive: false,
            resourceTypes: ['main_frame'],
          },
        });
      }
    }
  }
  return rules;
}

globalThis.wesearchEngines = { WATCHED_HOSTS, validateEngineList, withKeyword, buildRules, addEngine, removeEngine, freeKeyword, isAdded };
})();
