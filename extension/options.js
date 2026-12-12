const { validateEngineList, withKeyword } = globalThis.wesearchEngines;
const { askApp, hasApp } = globalThis.wesearchNative;

const api = globalThis.browser ?? chrome;
const $ = (id) => document.getElementById(id);
let list;

const showError = (msg) => { $('error').textContent = msg ?? ''; };

async function save(next) {
  const reply = await askApp({ type: 'set', engineList: next }); // Safari: the app's file is the source of truth
  // Safari: unless the app saved it, the next pull from the app would silently undo this edit.
  if (hasApp && !reply?.ok) { showError(reply?.error ?? "Couldn't reach the WeSearch app, so the change wasn't saved."); return render(); }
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
    tr.append(name, kwCell, url);
    rows.append(tr);
  });
  if (focused !== undefined) rows.querySelector(`[data-index="${focused}"]`)?.focus();
}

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
const { engineList } = await api.storage.local.get('engineList');
const r = fromApp.ok ? fromApp : validateEngineList(engineList);
list = r.ok ? r.list : await (await fetch(api.runtime.getURL('default-engines.json'))).json();
// Examples use the user's own keywords, so they work as typed.
const codes = list.engines.slice(0, 2).map((e) => Object.assign(document.createElement('code'), { textContent: `${e.keyword} apple` }));
$('examples').replaceChildren(...codes.flatMap((c, i) => (i ? [' or ', c] : [c])));
render();
