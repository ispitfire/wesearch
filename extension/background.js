// Chrome runs this as a service worker (load engines.js here); Safari loads engines.js first via manifest "scripts".
if (typeof importScripts === 'function' && !globalThis.wesearchEngines) importScripts('engines.js', 'native.js');
const { buildRules, validateEngineList } = globalThis.wesearchEngines;
const { askApp } = globalThis.wesearchNative;

const api = globalThis.browser ?? chrome;

async function loadList() {
  const { engineList } = await api.storage.local.get('engineList');
  const stored = validateEngineList(engineList);
  if (stored.ok) return stored.list;
  const defaults = await (await fetch(api.runtime.getURL('default-engines.json'))).json();
  await api.storage.local.set({ engineList: defaults });
  return defaults;
}

// One sync at a time: on install, init and the storage.onChanged it triggers both sync, and two overlapping
// syncs read the same (empty) rule set, then both add rule 1.
let syncing = Promise.resolve();
function syncRules(list) {
  syncing = syncing.catch(() => {}).then(async () => {
    const existing = await api.declarativeNetRequest.getDynamicRules();
    await api.declarativeNetRequest.updateDynamicRules({
      removeRuleIds: existing.map((r) => r.id),
      addRules: buildRules(list.engines),
    });
  });
  return syncing;
}

// In Safari the WeSearch app's list is the source of truth: mirror it into storage (onChanged then re-syncs rules).
async function pullFromApp() {
  const fromApp = validateEngineList((await askApp({ type: 'get' }))?.engineList);
  if (!fromApp.ok) return false;
  const { engineList } = await api.storage.local.get('engineList');
  if (JSON.stringify(engineList) !== JSON.stringify(fromApp.list)) await api.storage.local.set({ engineList: fromApp.list });
  return true;
}

async function init() {
  await syncRules(await loadList());
  // Poll even if this first pull fails (app not answering yet): later pulls pick up edits made in the app.
  // Safari and Chrome both ask the app; in Chrome without the app each pull just finds no answer.
  api.alarms.create('pull-from-app', { periodInMinutes: 1 });
  await pullFromApp();
}

api.runtime.onInstalled.addListener(init);
api.runtime.onStartup.addListener(init);
api.storage.onChanged.addListener((changes, area) => {
  if (area !== 'local' || !changes.engineList) return;
  const r = validateEngineList(changes.engineList.newValue);
  if (r.ok) syncRules(r.list);
});
api.alarms.onAlarm.addListener((alarm) => { if (alarm.name === 'pull-from-app') pullFromApp(); });
api.action.onClicked.addListener(() => api.runtime.openOptionsPage());
