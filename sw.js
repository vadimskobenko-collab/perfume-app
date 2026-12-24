'use strict';
const CACHE = 'store-install-offline-v1:' + self.registration.scope;
const OFFLINE = new URL('offline.html', self.registration.scope).href;
self.addEventListener('install', event => {
  event.waitUntil(caches.open(CACHE).then(cache => cache.add(new Request(OFFLINE, {cache:'reload'}))).then(() => self.skipWaiting()));
});
self.addEventListener('activate', event => event.waitUntil(self.clients.claim()));
self.addEventListener('fetch', event => {
  const request = event.request;
  if (request.method !== 'GET' || request.mode !== 'navigate') return;
  const url = new URL(request.url), scope = new URL(self.registration.scope);
  if (url.origin !== scope.origin || ![scope.pathname, scope.pathname + 'index.html', scope.pathname + 'install.html'].includes(url.pathname)) return;
  event.respondWith(fetch(request, {cache:'no-store'}).catch(async () => (await caches.match(OFFLINE, {cacheName:CACHE})) || Response.error()));
});