// Chrome runs this as a service worker (load engines.js here); Safari loads engines.js first via manifest "scripts".
if (typeof importScripts === 'function' && !globalThis.wesearchEngines) importScripts('engines.js');
const { buildRules, validateEngineList } = globalThis.wesearchEngines;

const api = globalThis.browser ?? chrome;

async function loadList() {
  const { engineList } = await api.storage.local.get('engineList');
  const stored = validateEngineList(engineList);
  if (stored.ok) return stored.list;
  const defaults = await (await fetch(api.runtime.getURL('default-engines.json'))).json();
  await api.storage.local.set({ engineList: defaults });
  return defaults;
}

async function syncRules(list) {
  const existing = await api.declarativeNetRequest.getDynamicRules();
  await api.declarativeNetRequest.updateDynamicRules({
    removeRuleIds: existing.map((r) => r.id),
    addRules: buildRules(list.engines),
  });
}

async function init() {
  await syncRules(await loadList());
}

api.runtime.onInstalled.addListener(init);
api.runtime.onStartup.addListener(init);
api.storage.onChanged.addListener((changes, area) => {
  if (area !== 'local' || !changes.engineList) return;
  const r = validateEngineList(changes.engineList.newValue);
  if (r.ok) syncRules(r.list);
});
api.action.onClicked.addListener(() => api.runtime.openOptionsPage());
