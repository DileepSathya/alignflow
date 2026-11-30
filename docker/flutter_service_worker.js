// Replace legacy Flutter workers at their original URL, including ?v= URLs.
self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', (event) => {
  event.waitUntil((async () => {
    for (const name of ['flutter-app-cache', 'flutter-temp-cache', 'flutter-app-manifest']) {
      await caches.delete(name);
    }
    await self.registration.unregister();
    // Reload controlled tabs once so they fetch the current UI from the server.
    const tabs = await self.clients.matchAll({type: 'window'});
    await Promise.all(tabs.map((tab) => tab.navigate(tab.url)));
  })());
});
