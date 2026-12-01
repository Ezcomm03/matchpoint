/* Service worker du Tournoi BBC : permet d'installer l'appli et de l'utiliser sans réseau.
   - la page de l'appli : on prend la version en ligne si possible (pour recevoir les mises à jour),
     sinon la copie gardée en mémoire ;
   - les images (logos, fond, icônes) : copie en mémoire d'abord. */
const CACHE = 'tournoi-bbc-v5';
const FILES = [
  './', './tournoi.html', './manifest.json',
  './assets/logo.webp', './assets/logo-texte.webp', './assets/fond-ecran.jpg',
  './assets/icon-192.png', './assets/icon-512.png', './assets/icon-180.png', './assets/icon-32.png'
];

self.addEventListener('install', e => {
  e.waitUntil(caches.open(CACHE).then(c => c.addAll(FILES)).then(() => self.skipWaiting()));
});

self.addEventListener('activate', e => {
  e.waitUntil(caches.keys()
    .then(keys => Promise.all(keys.filter(k => k !== CACHE).map(k => caches.delete(k))))
    .then(() => self.clients.claim()));
});

self.addEventListener('fetch', e => {
  const req = e.request;
  if (req.method !== 'GET' || new URL(req.url).origin !== location.origin) return;
  // pages et fichiers des clubs : version en ligne d'abord (mises à jour, accès retiré)
  const isPage = req.mode === 'navigate' || req.url.endsWith('.html') || req.url.endsWith('/') || req.url.includes('/clubs/');
  if (isPage) {
    e.respondWith(
      fetch(req).then(res => { const copy = res.clone(); caches.open(CACHE).then(c => c.put(req, copy)); return res; })
        .catch(() => caches.match(req, { ignoreSearch: true }).then(r => r || caches.match('./tournoi.html')))
    );
  } else {
    e.respondWith(
      caches.match(req).then(r => r || fetch(req).then(res => { const copy = res.clone(); caches.open(CACHE).then(c => c.put(req, copy)); return res; }))
    );
  }
});
