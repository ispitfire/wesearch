import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import '../engines.js';
const { validateEngineList, withKeyword, buildRules } = globalThis.wesearchEngines;

const defaults = JSON.parse(readFileSync(new URL('../default-engines.json', import.meta.url)));
const rules = buildRules(defaults.engines);

function apply(rules, url) {
  for (const r of rules) {
    const m = new RegExp(r.condition.regexFilter, 'i').exec(url);
    if (m) return r.action.redirect.regexSubstitution.replace(/\\(\d)/g, (_, n) => m[n]);
  }
  return null;
}

const GOOGLE_APPLE = 'https://www.google.com/search?q=%20apple';

test('default list validates', () => {
  const r = validateEngineList(defaults);
  assert.equal(r.ok, true);
  assert.equal(r.list.engines.length, 6);
  assert.equal(r.list.engines[0].keyword, 'g');
});

test('google search redirects', () => {
  assert.equal(apply(rules, 'https://www.google.com/search?q=ddg+apple'), 'https://duckduckgo.com/?q=%20apple');
});

test('every watched host redirects', () => {
  for (const url of [
    'https://www.bing.com/search?q=g+apple',
    'https://duckduckgo.com/?q=g+apple',
    'https://search.yahoo.com/search?p=g+apple',
    'https://www.ecosia.org/search?q=g+apple',
  ]) assert.equal(apply(rules, url), GOOGLE_APPLE, url);
});

test('%20 separator works', () => {
  assert.equal(apply(rules, 'https://www.bing.com/search?q=g%20apple'), GOOGLE_APPLE);
});

test('rule matches q that is not the first param', () => {
  assert.equal(apply(rules, 'https://www.google.com/search?client=safari&rls=en&q=ddg+apple&ie=UTF-8'), 'https://duckduckgo.com/?q=%20apple');
});

test('rule requires a space after the keyword', () => {
  assert.equal(apply(rules, 'https://www.bing.com/search?q=go+apple'), null);
  assert.equal(apply(rules, 'https://www.bing.com/search?q=gap'), null);
});

test('keyword alone does nothing', () => {
  assert.equal(apply(rules, 'https://www.bing.com/search?q=g'), null);
  assert.equal(apply(rules, 'https://www.bing.com/search?q=g+'), null);
});

test('rule is case-insensitive', () => {
  assert.equal(apply(rules, 'https://www.bing.com/search?q=G+apple'), GOOGLE_APPLE);
  for (const r of rules) assert.equal(r.condition.isUrlFilterCaseSensitive, false);
});

test('rest of query is passed through still encoded', () => {
  assert.equal(apply(rules, 'https://www.bing.com/search?q=g+caf%C3%A9+%26+bar'), 'https://www.google.com/search?q=%20caf%C3%A9+%26+bar');
});

test('unwatched host is ignored', () => {
  assert.equal(apply(rules, 'https://example.com/search?q=g+apple'), null);
});

test('special-character keyword is escaped', () => {
  const r = buildRules([{ keyword: 'c++', name: 'C', url: 'https://c.example/?q={query}' }]);
  assert.equal(apply(r, 'https://www.bing.com/search?q=c%2B%2B+x'), 'https://c.example/?q=x');
  assert.equal(apply(r, 'https://www.bing.com/search?q=cc+x'), null);
});

test('rule count and ids', () => {
  assert.equal(rules.length, 60);
  assert.deepEqual(rules.map(r => r.id).sort((a, b) => a - b), Array.from({ length: 60 }, (_, i) => i + 1));
  for (const r of rules) {
    assert.equal(r.priority, 1);
    assert.equal(r.action.type, 'redirect');
    assert.deepEqual(r.condition.resourceTypes, ['main_frame']);
  }
});

test('regexes avoid syntax Safari rejects', () => {
  // WebKit compiles DNR regexes as content-blocker rules: no alternation ("Disjunctions are not supported yet").
  for (const r of rules) assert.ok(!r.condition.regexFilter.includes('|'), r.condition.regexFilter);
});

test('validation rejects', () => {
  const e = (over) => ({ version: 1, engines: [{ keyword: 'g', name: 'G', url: 'https://g/?q={query}', ...over }] });
  const bad = [
    { version: 2, engines: defaults.engines },
    e({ keyword: '' }),
    e({ keyword: 'a b' }),
    { version: 1, engines: [{ keyword: 'g', url: 'https://g/?q={query}' }] },
    e({ url: 'https://g/' }),
    { version: 1, engines: [{ keyword: 'g', name: 'A', url: 'https://a/?q={query}' }, { keyword: 'G', name: 'B', url: 'https://b/?q={query}' }] },
    'nope',
    null,
  ];
  for (const b of bad) {
    const r = validateEngineList(b);
    assert.equal(r.ok, false, JSON.stringify(b));
    assert.equal(typeof r.error, 'string');
  }
});

test('withKeyword renames and validates', () => {
  const r = withKeyword(defaults, 0, 'gg');
  assert.equal(r.ok, true);
  assert.equal(r.list.engines[0].keyword, 'gg');
  assert.equal(defaults.engines[0].keyword, 'g');
  assert.equal(withKeyword(defaults, 0, 'ddg').ok, false);
});

test('redirect to a watched engine is not redirected again', () => {
  // "g g apple" must land on Google searching "g apple", not chain into "apple".
  for (const url of [
    'https://www.google.com/search?client=safari&rls=en&q=g+g+apple&ie=UTF-8',
    'https://www.bing.com/search?q=g+g+apple',
    'https://duckduckgo.com/?q=ddg+ddg+apple',
  ]) {
    const next = apply(rules, url);
    assert.ok(next, url);
    assert.equal(apply(rules, next), null, `${url} -> ${next} redirected again`);
  }
  assert.equal(apply(rules, 'https://www.bing.com/search?q=g+g+apple'), 'https://www.google.com/search?q=%20g+apple');
});

test('unwatched targets get the plain query', () => {
  assert.equal(apply(rules, 'https://www.bing.com/search?q=w+apple'), 'https://en.wikipedia.org/w/index.php?search=apple');
});

test('engine URL must be http(s)', () => {
  for (const url of ['smb://evil/{query}', 'file:///tmp/{query}', 'javascript:alert({query})'])
    assert.equal(validateEngineList({ version: 1, engines: [{ keyword: 'g', name: 'G', url }] }).ok, false, url);
  assert.equal(validateEngineList({ version: 1, engines: [{ keyword: 'g', name: 'G', url: 'HTTP://a/?q={query}' }] }).ok, true);
});

test("keyword with !'()* matches the percent-encoded form browsers send", () => {
  const r = buildRules([{ keyword: '!g', name: 'G', url: 'https://g.example/?q={query}' }]);
  assert.equal(apply(r, 'https://www.bing.com/search?q=%21g+apple'), 'https://g.example/?q=apple');
  assert.equal(apply(r, 'https://www.bing.com/search?q=!g+apple'), 'https://g.example/?q=apple');
});

test('every {query} in the engine URL is filled', () => {
  const r = buildRules([{ keyword: 'e', name: 'E', url: 'https://e.example/s?q={query}&alt={query}' }]);
  assert.equal(apply(r, 'https://www.bing.com/search?q=e+apple'), 'https://e.example/s?q=apple&alt=apple');
});
