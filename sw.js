/* Scoped to this repository; never cache auth, API responses or family data. */
const CACHE='nguyen-ngoc-shell-v1.0.1';
const ASSETS=['./icon.svg','./icon-maskable.svg','./manifest.json','./offline.html'];
self.addEventListener('install',e=>e.waitUntil(caches.open(CACHE).then(c=>c.addAll(ASSETS)).then(()=>self.skipWaiting())));
self.addEventListener('activate',e=>e.waitUntil(caches.keys().then(keys=>Promise.all(keys.filter(k=>k.startsWith('nguyen-ngoc-shell-')&&k!==CACHE).map(k=>caches.delete(k)))).then(()=>self.clients.claim())));
self.addEventListener('fetch',e=>{const u=new URL(e.request.url),scope=new URL(self.registration.scope);if(e.request.method!=='GET'||u.origin!==scope.origin||!u.pathname.startsWith(scope.pathname))return;
if(e.request.mode==='navigate'){e.respondWith(fetch(e.request,{cache:'no-store'}).catch(()=>caches.match(new URL('./offline.html',scope).href)));return}
if(ASSETS.some(a=>u.href===new URL(a,scope).href))e.respondWith(caches.match(e.request).then(r=>r||fetch(e.request)));
});