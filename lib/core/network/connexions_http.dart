// Réglage des connexions HTTP de `ApiClient` selon la plateforme.
//
// Mobile : Dio ferme par défaut une connexion inutilisée au bout de
// 3 secondes. Presque chaque action de l'utilisateur rouvrait donc une
// connexion chiffrée vers le serveur (2 allers-retours de plus, ~1 s depuis
// l'Afrique centrale), alors que le navigateur garde les siennes plusieurs
// minutes — d'où une version web nettement plus réactive que l'APK.
//
// Web : le navigateur gère lui-même ses connexions, rien à régler.

export 'connexions_http_web.dart' if (dart.library.io) 'connexions_http_io.dart';
