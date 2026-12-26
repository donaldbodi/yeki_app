// Remplace le service worker de Flutter dans build/web (étape de la CI).
// Les navigateurs qui avaient installé l'ancien le mettent à jour avec
// celui-ci, qui vide ses caches, se désinstalle et recharge les onglets :
// Yéki Web se charge ensuite directement depuis le réseau.
self.addEventListener('install', function () { self.skipWaiting(); });
self.addEventListener('activate', function (evenement) {
  evenement.waitUntil((async function () {
    var cles = await caches.keys();
    await Promise.all(cles.filter(function (c) { return c.indexOf('flutter-') === 0; }).map(function (c) { return caches.delete(c); }));
    await self.registration.unregister();
    var onglets = await self.clients.matchAll({ type: 'window' });
    onglets.forEach(function (onglet) { onglet.navigate(onglet.url); });
  })());
});
