/**
 * Service Worker — caches login page for offline use.
 * Does NOT cache tokens or scan events.
 */
const CACHE_NAME = 'inventroy-scanner-v1';
const STATIC_ASSETS = ['/', '/index.html', '/style.css', '/app.js', '/scanner.js'];

self.addEventListener('install', (e) => {
  e.waitUntil(
    caches.open(CACHE_NAME).then(c => c.addAll(STATIC_ASSETS)).then(() => self.skipWaiting())
  );
});

self.addEventListener('activate', (e) => {
  e.waitUntil(
    caches.keys().then(keys =>
      Promise.all(keys.filter(k => k !== CACHE_NAME).map(k => caches.delete(k)))
    ).then(() => self.clients.claim())
  );
});

self.addEventListener('fetch', (e) => {
  // Network first — fall back to cache for static assets only
  if (STATIC_ASSETS.some(path => e.request.url.endsWith(path))) {
    e.respondWith(
      fetch(e.request).catch(() => caches.match(e.request))
    );
  }
  // API/WS requests always go to network (never cache)
});
