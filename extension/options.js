const { validateEngineList, withKeyword, addEngine, removeEngine, freeKeyword, isAdded } = globalThis.wesearchEngines;
const { askApp, hasApp } = globalThis.wesearchNative;

const api = globalThis.browser ?? chrome;
const $ = (id) => document.getElementById(id);
let list;
let catalog = [];

const showError = (msg) => { $('error').textContent = msg ?? ''; };

async function save(next) {
  const reply = await askApp({ type: 'set', engineList: next }); // Safari: the app's file is the source of truth
  // Unless the app saved it, the next pull from the app would silently undo this edit.
  // Chrome without the app (null reply) keeps the list in the extension alone.
  if (reply?.error || (hasApp && !reply?.ok)) { showError(reply?.error ?? "Couldn't reach the WeSearch app, so the change wasn't saved."); return render(); }
  list = next;
  await api.storage.local.set({ engineList: list });
  render();
}

function render() {
  const rows = $('rows');
  const focused = document.activeElement?.dataset?.index; // rebuilding the rows would otherwise drop keyboard focus
  rows.replaceChildren();
  list.engines.forEach((engine, index) => {
    const tr = document.createElement('tr');
    const name = document.createElement('td');
    name.textContent = engine.name;
    const kwCell = document.createElement('td');
    const input = document.createElement('input');
    input.className = 'kw';
    input.value = engine.keyword;
    input.dataset.index = index;
    input.setAttribute('aria-label', `Keyword for ${engine.name}`);
    input.setAttribute('aria-describedby', 'error');
    input.addEventListener('change', () => {
      const r = withKeyword(list, index, input.value.trim());
      input.setAttribute('aria-invalid', String(!r.ok));
      if (r.ok) { showError(); save(r.list); } else { showError(r.error); input.value = engine.keyword; }
    });
    kwCell.append(input);
    const url = document.createElement('td');
    url.className = 'url';
    url.textContent = engine.url;
    const rm = document.createElement('td');
    if (list.engines.length > 1) {
      const b = Object.assign(document.createElement('button'), { type: 'button', className: 'remove', textContent: 'Remove' });
      b.setAttribute('aria-label', `Remove ${engine.name}`);
      b.addEventListener('click', () => apply(removeEngine(list, index)));
      rm.append(b);
    }
    tr.append(name, kwCell, url, rm);
    rows.append(tr);
  });
  if (focused !== undefined) rows.querySelector(`[data-index="${focused}"]`)?.focus();
  renderCatalog();
}

function renderCatalog() {
  const options = catalog.map((entry, i) => {
    const added = isAdded(list, entry.url);
    return Object.assign(document.createElement('option'), {
      value: String(i), disabled: added,
      textContent: added ? `${entry.name} (added)` : `${entry.name}, keyword ${freeKeyword(list, entry)}`,
    });
  });
  $('catalog').replaceChildren(...options);
  $('catalog').value = options.find((o) => !o.disabled)?.value ?? '';
  $('add-catalog').disabled = !$('catalog').value;
}

function apply(r) {
  if (!r.ok) return showError(r.error), false;
  showError();
  save(r.list);
  return true;
}

$('add-catalog').addEventListener('click', () => {
  const entry = catalog[Number($('catalog').value)];
  if (entry) apply(addEngine(list, entry));
});

$('custom').addEventListener('submit', (event) => {
  event.preventDefault();
  const entry = { name: $('c-name').value.trim(), keywords: [], url: $('c-url').value.trim().replaceAll('%s', '{query}') };
  const keyword = $('c-keyword').value.trim();
  if (apply(addEngine(list, entry, keyword || undefined))) $('custom').reset();
});

$('export').addEventListener('click', () => {
  const blob = new Blob([JSON.stringify(list, null, 2)], { type: 'application/json' });
  const a = document.createElement('a');
  a.href = URL.createObjectURL(blob);
  a.download = 'wesearch-engines.json';
  a.click();
  setTimeout(() => URL.revokeObjectURL(a.href), 1000); // Safari cancels the download if revoked synchronously
});

$('import').addEventListener('click', () => $('file').click());
$('file').addEventListener('change', async () => {
  const file = $('file').files[0];
  $('file').value = '';
  if (!file) return;
  let data;
  try { data = JSON.parse(await file.text()); } catch { return showError("Couldn't import: that file isn't valid JSON."); }
  const r = validateEngineList(data);
  if (!r.ok) return showError(`Couldn't import: ${r.error}`);
  showError();
  save(r.list);
});

const fromApp = validateEngineList((await askApp({ type: 'get' }))?.engineList);
// Say whether edits reach the WeSearch app, and why not.
$('sync').textContent = fromApp.ok ? 'Synced with the WeSearch app.'
  : `Not synced with the WeSearch app${globalThis.wesearchNative.lastError ? `: ${globalThis.wesearchNative.lastError}` : '.'}`;
const { engineList } = await api.storage.local.get('engineList');
const r = fromApp.ok ? fromApp : validateEngineList(engineList);
list = r.ok ? r.list : await (await fetch(api.runtime.getURL('default-engines.json'))).json();
catalog = (await (await fetch(api.runtime.getURL('catalog.json'))).json()).engines;
// Examples use the user's own keywords, so they work as typed.
const codes = list.engines.slice(0, 2).map((e) => Object.assign(document.createElement('code'), { textContent: `${e.keyword} apple` }));
$('examples').replaceChildren(...codes.flatMap((c, i) => (i ? [' or ', c] : [c])));
render();
