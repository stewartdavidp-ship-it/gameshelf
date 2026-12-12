/**
 * Rungs PWA Service Worker
 * Version: 1.5.0
 */
const CACHE_VERSION = 'v1.5.0';
const CACHE_NAME = `rungs-pwa-${CACHE_VERSION}`;

const CACHE_FILES = ['./', './index.html', './manifest.json', './puzzles.json'];

self.addEventListener('install', (event) => {
    event.waitUntil(caches.open(CACHE_NAME).then((cache) => cache.addAll(CACHE_FILES.map((u) => new Request(u, { cache: 'reload' })))));
    self.skipWaiting();
});

self.addEventListener('activate', (event) => {
    event.waitUntil(
        caches.keys().then((cacheNames) => Promise.all(
            cacheNames.map((cacheName) => {
                if (cacheName.startsWith('rungs-pwa-') && cacheName !== CACHE_NAME) {
                    return caches.delete(cacheName);
                }
            })
        ))
    );
    self.clients.claim();
});

self.addEventListener('fetch', (event) => {
    if (event.request.method !== 'GET') return;
    const url = new URL(event.request.url);
    if (url.origin !== location.origin && !url.hostname.includes('fonts.googleapis.com')) return;
    
    // The page: network first (with a short timeout), cache as the offline fallback.
    // Serving the page stale-while-revalidate means a launch always renders the
    // PREVIOUS release, which is why an installed PWA appears never to update.
    if (event.request.mode === 'navigate') {
        event.respondWith(networkFirst(event.request, './index.html').then((r) => r || caches.match('./')));
        return;
    }

    // The puzzles: network first too, so new puzzles show up on the next visit, not the one after.
    if (url.origin === location.origin && url.pathname.endsWith('/puzzles.json')) {
        event.respondWith(networkFirst(event.request, './puzzles.json')
            .then((r) => r || new Response('Offline', { status: 503 })));
        return;
    }

    event.respondWith(
        caches.match(event.request).then((cachedResponse) => {
            if (cachedResponse) {
                event.waitUntil(fetch(event.request).then((r) => {
                    if (r && r.status === 200) caches.open(CACHE_NAME).then((c) => c.put(event.request, r.clone()));
                }).catch(() => {}));
                return cachedResponse;
            }
            return fetch(event.request).then((response) => {
                if (response && response.status === 200) {
                    caches.open(CACHE_NAME).then((c) => c.put(event.request, response.clone()));
                }
                return response;
            }).catch(() => event.request.mode === 'navigate' ? caches.match('./index.html') : new Response('Offline', { status: 503 }));
        })
    );
});

// The network's answer within 2.5 seconds, kept as `key`; otherwise the kept copy (or null if there is none).
function networkFirst(request, key) {
    return Promise.race([
        fetch(request).then((response) => {
            if (response && response.status === 200) {
                const clone = response.clone();
                caches.open(CACHE_NAME).then((c) => c.put(key, clone));
            }
            return response;
        }).catch(() => null),
        new Promise((resolve) => setTimeout(() => resolve(null), 2500))
    ]).then((response) => (response && response.ok ? response : caches.match(key).then((r) => r || response || null)));
}
