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
self.addEventListener('push',event=>{
 let data={};try{data=event.data?.json()||{}}catch{}
 const scope=new URL(self.registration.scope);
 const brand=scope.pathname.includes('Perfume-by-Minina')?'Perfume by MININA':'GAGARIN PARFUM';
 const title=typeof data.title==='string'&&data.title.trim()?data.title.slice(0,80):brand;
 const body=typeof data.body==='string'?data.body.slice(0,200):'Откройте магазин, чтобы узнать подробности.';
 event.waitUntil(self.registration.showNotification(title,{body,icon:new URL('assets/pwa-icon-192.png',scope).href,data:{url:scope.href}}));
});
self.addEventListener('notificationclick',event=>{
 event.notification.close();
 const target=self.registration.scope;
 event.waitUntil((async()=>{const windows=await self.clients.matchAll({type:'window',includeUncontrolled:true});const client=windows.find(c=>c.url.startsWith(target));if(client){await client.focus();return}await self.clients.openWindow(target)})());
});
