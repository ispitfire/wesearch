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

const GOOGLE_APPLE = 'https://www.google.com/search?q=apple';

test('default list validates', () => {
  const r = validateEngineList(defaults);
  assert.equal(r.ok, true);
  assert.equal(r.list.engines.length, 6);
  assert.equal(r.list.engines[0].keyword, 'g');
});

test('google search redirects', () => {
  assert.equal(apply(rules, 'https://www.google.com/search?q=ddg+apple'), 'https://duckduckgo.com/?q=apple');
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
  assert.equal(apply(rules, 'https://www.google.com/search?client=safari&rls=en&q=ddg+apple&ie=UTF-8'), 'https://duckduckgo.com/?q=apple');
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
  assert.equal(apply(rules, 'https://www.bing.com/search?q=g+caf%C3%A9+%26+bar'), 'https://www.google.com/search?q=caf%C3%A9+%26+bar');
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
  assert.equal(rules.length, 30);
  assert.deepEqual(rules.map(r => r.id).sort((a, b) => a - b), Array.from({ length: 30 }, (_, i) => i + 1));
  for (const r of rules) {
    assert.equal(r.priority, 1);
    assert.equal(r.action.type, 'redirect');
    assert.deepEqual(r.condition.resourceTypes, ['main_frame']);
  }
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
