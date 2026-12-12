// Messages to the WeSearch app's native handler. Safari only: elsewhere (Chrome) there is no app and askApp resolves null.
(() => {
const api = globalThis.browser ?? chrome;
// Only Safari has a containing app; Chrome also exposes sendNativeMessage, so check the extension URL scheme.
const hasApp = api.runtime.getURL('').startsWith('safari-web-extension:');

async function askApp(message) {
  if (!hasApp) return null;
  try {
    return await api.runtime.sendNativeMessage('com.wesearch.prototype', message); // Safari ignores the id and asks its containing app
  } catch {
    return null;
  }
}

globalThis.wesearchNative = { askApp, hasApp };
})();
