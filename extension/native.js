// Messages to the WeSearch app's native handler. Safari only: elsewhere (Chrome) there is no app and askApp resolves null.
(() => {
const api = globalThis.browser ?? chrome;

async function askApp(message) {
  if (!api.runtime.sendNativeMessage) return null;
  try {
    return await api.runtime.sendNativeMessage('com.wesearch.prototype', message); // Safari ignores the id and asks its containing app
  } catch {
    return null;
  }
}

globalThis.wesearchNative = { askApp };
})();
