// Démarrage de Yéki Web (modèle remplacé par `flutter build web`).
//
// Remplace le démarrage par défaut de Flutter pour deux raisons :
// - aucun service worker n'est enregistré. Celui de Flutter attendait 4 s au
//   premier chargement puis retéléchargeait toute l'application en parallèle
//   (deux fois 5 Mo sur une connexion lente) ;
// - l'écran d'ouverture ne tourne plus indéfiniment : il explique une
//   connexion lente et propose « Réessayer » si le chargement échoue.

{{flutter_js}}
{{flutter_build_config}}

(function () {
  var anglais = (navigator.language || '').toLowerCase().indexOf('fr') !== 0;
  var textes = anglais
    ? {
        lent: 'Slow connection: Yéki is downloading (about 5 MB, only the first time)…',
        tresLent: 'Loading is taking very long. Check your internet connection.',
        echec: 'Yéki could not start. Check your internet connection.',
        reessayer: 'Try again'
      }
    : {
        lent: 'Connexion lente : Yéki se télécharge (environ 5 Mo, la première fois seulement)…',
        tresLent: 'Le chargement est très long. Vérifiez votre connexion internet.',
        echec: 'Yéki n’a pas pu démarrer. Vérifiez votre connexion internet.',
        reessayer: 'Réessayer'
      };

  var demarre = false;
  var minuteries = [];

  function afficher(texte, avecBouton, arreterRoue) {
    if (demarre) return;
    var zone = document.getElementById('yeki-message');
    if (!zone) return;
    zone.textContent = texte;
    if (avecBouton && !document.getElementById('yeki-reessayer')) {
      var bouton = document.createElement('button');
      bouton.id = 'yeki-reessayer';
      bouton.type = 'button';
      bouton.textContent = textes.reessayer;
      bouton.onclick = function () { window.location.reload(); };
      zone.parentNode.appendChild(bouton);
    }
    if (arreterRoue) {
      var roue = document.querySelector('#yeki-ouverture .roue');
      if (roue) roue.style.display = 'none';
    }
  }

  function echec(erreur) {
    console.error('Démarrage de Yéki impossible', erreur);
    minuteries.forEach(clearTimeout);
    afficher(textes.echec, true, true);
  }

  window.addEventListener('flutter-first-frame', function () {
    demarre = true;
    minuteries.forEach(clearTimeout);
  });

  minuteries.push(setTimeout(function () { afficher(textes.lent, false, false); }, 12000));
  minuteries.push(setTimeout(function () { afficher(textes.tresLent, true, false); }, 60000));

  try {
    var chargement = _flutter.loader.load({
      onEntrypointLoaded: async function (engineInitializer) {
        try {
          var appRunner = await engineInitializer.initializeEngine();
          await appRunner.runApp();
        } catch (e) {
          echec(e);
        }
      }
    });
    if (chargement && typeof chargement.catch === 'function') chargement.catch(echec);
  } catch (e) {
    echec(e);
  }
})();
