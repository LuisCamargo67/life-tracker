const CACHE_NAME = 'life-tracker-v5';
const ASSETS = [
  '/life-tracker/',
  '/life-tracker/index.html',
  '/life-tracker/manifest.json',
  '/life-tracker/icon-192.png',
  '/life-tracker/icon-512.png',
  '/life-tracker/corpo2.json'
];

self.addEventListener('install', e => {
  e.waitUntil(caches.open(CACHE_NAME).then(c => c.addAll(ASSETS)));
  self.skipWaiting();
});

self.addEventListener('activate', e => {
  e.waitUntil(
    caches.keys().then(keys =>
      Promise.all(keys.filter(k => k !== CACHE_NAME).map(k => caches.delete(k)))
    )
  );
  self.clients.claim();
});

self.addEventListener('fetch', e => {
  if (e.request.method !== 'GET') return;
  // Cotações e taxas são de agora: um preço guardado passaria por preço novo
  if (/(^|\.)(binance\.vision|awesomeapi\.com\.br|brapi\.dev|brasilapi\.com\.br|bcb\.gov\.br)$/.test(new URL(e.request.url).hostname)) return;
  // Dados da pulseira não ficam guardados aqui, e o atalho baixa direto do site
  if (/\/rest\/v1\/health_|\.shortcut$/.test(new URL(e.request.url).pathname)) return;
  // Corpo 3D: usa a cópia guardada para não gastar internet. Se o arquivo mudar, troque o CACHE_NAME
  if (new URL(e.request.url).pathname === '/life-tracker/corpo2.json') {
    e.respondWith(caches.match(e.request).then(hit => hit || fetch(e.request)));
    return;
  }
  e.respondWith(
    fetch(e.request)
      .then(res => {
        const clone = res.clone();
        caches.open(CACHE_NAME).then(c => c.put(e.request, clone));
        return res;
      })
      .catch(() => caches.match(e.request))
  );
});
