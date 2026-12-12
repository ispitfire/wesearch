// Messages to the WeSearch app. Safari asks its containing app; Chrome asks the native messaging host the app
// registers at launch. askApp resolves null when no app answers (Chrome without WeSearch installed).
(() => {
const api = globalThis.browser ?? chrome;
// Safari always has its containing app, so a missing answer there is a failure, not "no app".
const hasApp = api.runtime.getURL('').startsWith('safari-web-extension:');

async function askApp(message) {
  if (!api.runtime.sendNativeMessage) return null;
  try {
    return await api.runtime.sendNativeMessage('com.wesearch.prototype', message); // Safari ignores the id; Chrome looks up this host name
  } catch (error) {
    native.lastError = error?.message ?? String(error);
    return null;
  }
}

const native = { askApp, hasApp, lastError: null };
globalThis.wesearchNative = native;
})();
