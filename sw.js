const CACHE_NAME = 'wdrvm-shell-v11';
const APP_SHELL = [
  './',
  './index.html',
  './manifest.webmanifest',
  './icons/icon-192.svg',
  './icons/icon-512.svg',
  './wdrvm-cloud.html',
  './enhancements/wdrvm-command-center.js',
  './enhancements/wdrvm-scenario-lab.js',
  './enhancements/wdrvm-ai-connectivity.js'
];

self.addEventListener('install', event => {
  event.waitUntil(
    caches.open(CACHE_NAME)
      .then(cache => cache.addAll(APP_SHELL))
      .then(() => self.skipWaiting())
  );
});

self.addEventListener('activate', event => {
  event.waitUntil(
    caches.keys()
      .then(keys => Promise.all(
        keys.filter(key => key.startsWith('wdrvm-shell-') && key !== CACHE_NAME)
          .map(key => caches.delete(key))
      ))
      .then(() => self.clients.claim())
  );
});

self.addEventListener('fetch', event => {
  const request = event.request;
  if (request.method !== 'GET') return;

  const url = new URL(request.url);
  if (url.origin !== self.location.origin) return;

  if (request.mode === 'navigate') {
    event.respondWith(
      fetch(request).then(response => {
        if (response && response.ok) {
          const copy = response.clone();
          event.waitUntil(caches.open(CACHE_NAME).then(cache => cache.put(request, copy)));
        }
        return response;
      }).catch(async () => {
        // The current production app is index.html. Never send the home route
        // to the older cloud prototype when the network is unavailable.
        if (url.pathname.endsWith('/wdrvm-cloud.html')) {
          return (await caches.match('./wdrvm-cloud.html')) || Response.error();
        }
        return (await caches.match('./index.html')) || Response.error();
      })
    );
    return;
  }

  event.respondWith(
    fetch(request).then(response => {
      if (response && response.ok && APP_SHELL.some(path => url.pathname.endsWith(path.replace('./', '')))) {
        const copy = response.clone();
        event.waitUntil(caches.open(CACHE_NAME).then(cache => cache.put(request, copy)));
      }
      return response;
    }).catch(() => caches.match(request))
  );
});
