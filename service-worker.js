/* Chatly service worker — network-first for the app, cache only as offline fallback.
   This version automatically replaces old caches, so a new deploy shows up on the
   next visit without the user clearing cookies or site data. */
const CACHE = 'chatly-v4';
const ASSETS = [
  './index.html',
  './manifest.webmanifest',
  './icon-72.png',
  './icon-96.png',
  './icon-128.png',
  './icon-144.png',
  './icon-152.png',
  './icon-180.png',
  './icon-192.png',
  './icon-384.png',
  './icon-512.png'
];

self.addEventListener('install', event => {
  self.skipWaiting();
  event.waitUntil(
    caches.open(CACHE).then(cache => cache.addAll(ASSETS).catch(() => {}))
  );
});

self.addEventListener('activate', event => {
  event.waitUntil(
    caches.keys()
      .then(keys => Promise.all(keys.filter(k => k !== CACHE).map(k => caches.delete(k))))
      .then(() => self.clients.claim())
  );
});

self.addEventListener('message', event => {
  if (event.data === 'SKIP_WAITING') self.skipWaiting();
});

self.addEventListener('fetch', event => {
  const req = event.request;
  if (req.method !== 'GET') return;

  let url;
  try { url = new URL(req.url); } catch (_) { return; }
  // Never touch Supabase, CDN or other cross-origin traffic.
  if (url.origin !== self.location.origin) return;

  const isDoc = req.mode === 'navigate' ||
    ((req.headers.get('accept') || '').includes('text/html'));

  if (isDoc) {
    // Always ask the network first so updates appear immediately.
    event.respondWith(
      fetch(req, { cache: 'no-store' })
        .then(res => res)
        .catch(() => caches.match(req).then(hit => hit || caches.match('./index.html')))
    );
    return;
  }

  // Static files: serve fast, refresh in background.
  event.respondWith(
    caches.match(req).then(hit => {
      const net = fetch(req).then(res => {
        if (res && res.status === 200 && res.type === 'basic') {
          const copy = res.clone();
          caches.open(CACHE).then(cache => cache.put(req, copy)).catch(() => {});
        }
        return res;
      }).catch(() => hit);
      return hit || net;
    })
  );
});

self.addEventListener('notificationclick', event => {
  event.notification.close();
  const target = (event.notification.data && event.notification.data.url) || self.registration.scope;
  event.waitUntil(
    clients.matchAll({ type: 'window', includeUncontrolled: true }).then(list => {
      for (const client of list) {
        if (client.url.startsWith(self.registration.scope)) {
          client.focus();
          if ('navigate' in client && target && client.url !== target) client.navigate(target).catch(() => {});
          return;
        }
      }
      if (clients.openWindow) return clients.openWindow(target);
    })
  );
});
