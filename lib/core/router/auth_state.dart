import 'dart:async';

import 'package:dio/dio.dart' show Options;
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:yeki/core/network/api_client.dart';
import 'package:yeki/repositories/auth_repository.dart';
import 'package:yeki/repositories/notification_repository.dart';
import 'package:yeki/services/comptes_appareil.dart';
import 'package:yeki/services/cache_api_service.dart';
import 'package:yeki/services/media_perso_service.dart';

/// Photographie de l'état d'authentification, lue synchroniquement par
/// `guards.dart` à chaque navigation. `bootstrapped` distingue « pas
/// encore lu SharedPreferences » (→ écran splash) de « lu, utilisateur
/// déconnecté » (→ /login) : les deux ont `token == null` mais doivent
/// mener à des écrans différents.
@immutable
class YekiAuthSnapshot {
  final bool bootstrapped;
  final String? token;
  final String? role;
  final bool onboardingDone;

  const YekiAuthSnapshot({
    this.bootstrapped = false,
    this.token,
    this.role,
    this.onboardingDone = false,
  });

  bool get isAuthenticated => token != null && token!.isNotEmpty;

  bool get estApprenant => role == 'apprenant';

  YekiAuthSnapshot copyWith({
    bool? bootstrapped,
    String? token,
    String? role,
    bool? onboardingDone,
  }) =>
      YekiAuthSnapshot(
        bootstrapped: bootstrapped ?? this.bootstrapped,
        token: token ?? this.token,
        role: role ?? this.role,
        onboardingDone: onboardingDone ?? this.onboardingDone,
      );
}

/// Source de vérité unique de l'état d'auth pour le routeur. Branché sur
/// `GoRouter(refreshListenable: authState)` : toute mise à jour de
/// `.value` déclenche automatiquement une réévaluation de `redirect`,
/// sans geste `Navigator`/`BuildContext` manuel.
class AuthStateNotifier extends ValueNotifier<YekiAuthSnapshot> {
  AuthStateNotifier() : super(const YekiAuthSnapshot());

  static const _kToken = 'token';
  static const _kRole = 'role';
  static const _kFcmToken = 'fcm_token';
  static const _kOnboarding = 'onboarding_done';
  static const _secureStorage = FlutterSecureStorage();

  /// `flutter_secure_storage` délègue à un canal de plateforme (Keychain/
  /// Keystore) : jamais garanti disponible (plateforme non supportée,
  /// trousseau corrompu, absence de mock de canal en test — voir
  /// `test/splash_page_test.dart`). Une erreur ici ne doit JAMAIS bloquer
  /// le bootstrap/la connexion : repli silencieux sur `SharedPreferences`,
  /// déjà la source de vérité avant cette migration (P5.3).
  Future<String?> _readSecureToken() async {
    try {
      return await _secureStorage.read(key: _kToken);
    } catch (_) {
      return null;
    }
  }

  Future<void> _writeSecureToken(String token) async {
    try {
      await _secureStorage.write(key: _kToken, value: token);
    } catch (_) {}
  }

  Future<void> _deleteSecureToken() async {
    try {
      await _secureStorage.delete(key: _kToken);
    } catch (_) {}
  }

  /// Lecture initiale, une seule fois au démarrage (remplace
  /// `YekiAuth.resolveStartPage`'s `FutureBuilder`). Le token est lu en
  /// priorité depuis `flutter_secure_storage` (P5.3), avec repli sur
  /// `SharedPreferences` pour les sessions ouvertes avant cette migration
  /// — voir `docs/ecarts/login.md` §5 (double-écriture transitoire, 45+
  /// fichiers dont `AuthInterceptor` lisent encore `SharedPreferences`).
  ///
  /// Bug corrigé (splash infini en déploiement web) : `SharedPreferences.
  /// getInstance()` n'était PAS protégée par un try/catch, contrairement
  /// à la lecture `flutter_secure_storage` juste en dessous — si elle
  /// échoue (accès au stockage navigateur refusé/indisponible dans
  /// certains contextes de déploiement web), l'exception remontait à
  /// travers `Future.any(...)` dans `splash_page.dart`, non rattrapée là
  /// non plus, et `bootstrapped` ne passait jamais à `true` : le
  /// `redirect` de `guards.dart` renvoyait alors indéfiniment vers
  /// `/splash`. `bootstrap()` doit TOUJOURS finir par marquer
  /// `bootstrapped: true`, quoi qu'il arrive.
  Future<void> bootstrap() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      // Lenteur Android : le Keystore (`flutter_secure_storage`) met
      // souvent plusieurs centaines de millisecondes à répondre au premier
      // accès, pendant que l'écran de démarrage attend. Le même jeton est
      // écrit dans les deux stockages (double écriture, voir ci-dessus) : on
      // prend celui des préférences s'il existe, sinon le Keystore.
      final tokenPrefs = prefs.getString(_kToken);
      final token = (tokenPrefs != null && tokenPrefs.isNotEmpty) ? tokenPrefs : await _readSecureToken();
      // La session survit toujours à la fermeture de l'application : l'ancien
      // réglage qui la fermait (« Se souvenir de moi » décoché) est abandonné.
      unawaited(prefs.remove('session_temporaire'));
      value = YekiAuthSnapshot(
        bootstrapped: true,
        token: token,
        role: prefs.getString(_kRole),
        onboardingDone: prefs.getBool(_kOnboarding) ?? false,
      );
    } catch (e) {
      debugPrint('AuthStateNotifier.bootstrap() a échoué, session traitée comme déconnectée : $e');
      value = value.copyWith(bootstrapped: true);
    }
  }

  Future<void> login({required String token, required String role}) async {
    final prefs = await SharedPreferences.getInstance();
    await _writeSecureToken(token);
    // Legacy, encore lu directement par 45+ fichiers (dont
    // `AuthInterceptor`) — double-écriture transitoire, voir
    // docs/ecarts/login.md §5.
    await prefs.setString(_kToken, token);
    await prefs.setString(_kRole, role);
    await prefs.setBool(_kOnboarding, true);
    value = value.copyWith(
      bootstrapped: true,
      token: token,
      role: role,
      onboardingDone: true,
    );
    // Compte gardé sur l'appareil (« Mes comptes », changement en un geste).
    unawaited(ComptesAppareil.memoriserSession(token));
  }

  /// Marqueur posé sur les requêtes de révocation : un 401 sur elles ne
  /// doit PAS relancer [clearSession] (voir `AuthInterceptor.onError`).
  static const String sansDeconnexionAuto = 'sans_deconnexion_auto';

  /// Déconnexion demandée par l'utilisateur.
  ///
  /// Bug corrigé (redirection vers /login qui n'arrivait pas) : le jeton
  /// était révoqué sur le serveur AVANT la désinscription du jeton push,
  /// faite ensuite avec ce jeton déjà invalide. Le 401 obtenu relançait
  /// [clearSession] via l'intercepteur, qui retentait la même requête…
  /// sans jamais atteindre la mise à jour de [value] qui déclenche la
  /// redirection. Désormais la session locale est effacée tout de suite
  /// (redirection immédiate, même sans réseau), puis le serveur est
  /// prévenu en arrière-plan avec l'ancien jeton passé explicitement.
  Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();
    final jeton = prefs.getString(_kToken);
    final jetonPush = prefs.getString(_kFcmToken);
    _deconnexionVolontaire = true;
    await clearSession();
    if (jeton != null && jeton.isNotEmpty) {
      // Jeton révoqué : le compte quitte la liste de l'appareil.
      unawaited(ComptesAppareil.oublierJeton(jeton));
      unawaited(_revoquerAuServeur(jeton, jetonPush, fermerSession: true));
    }
  }

  /// Passage sur un autre compte lié (même personne, autre niveau) : la
  /// session courante est fermée localement (cache, jeton push) puis celle
  /// du compte choisi est ouverte — le routeur renvoie vers l'accueil.
  Future<void> changerDeSession({required String token, required String role}) async {
    final prefs = await SharedPreferences.getInstance();
    final ancien = prefs.getString(_kToken);
    final jetonPush = prefs.getString(_kFcmToken);
    _deconnexionVolontaire = true;
    await clearSession();
    if (ancien != null && ancien.isNotEmpty && jetonPush != null && jetonPush.isNotEmpty) {
      unawaited(_revoquerAuServeur(ancien, jetonPush, fermerSession: false));
    }
    await login(token: token, role: role);
  }

  /// Best-effort, jamais bloquant : désinscrit le jeton push (sinon le
  /// prochain utilisateur de l'appareil recevrait les notifications du
  /// précédent, P10.3/CDC §9.2) puis, si demandé, ferme la session serveur.
  /// L'ordre compte : la désinscription a besoin d'un jeton encore valide.
  Future<void> _revoquerAuServeur(String jeton, String? jetonPush, {required bool fermerSession}) async {
    final options = Options(
      headers: {'Authorization': 'Token $jeton'},
      extra: {sansDeconnexionAuto: true},
    );
    if (jetonPush != null && jetonPush.isNotEmpty) {
      try {
        await NotificationRepository()
            .supprimerDeviceToken(jetonPush, options: options)
            .timeout(const Duration(seconds: 6));
      } catch (_) {}
    }
    if (fermerSession) {
      try {
        await AuthRepository().logout(options: options).timeout(const Duration(seconds: 6));
      } catch (_) {}
    }
  }

  /// Vrai juste après une déconnexion demandée par l'utilisateur : la page
  /// de connexion s'ouvre alors sans « retour » vers la page quittée (qui
  /// renvoyait l'utilisateur sur Paramètres après sa reconnexion). Une
  /// session expirée (401), elle, garde ce retour.
  bool _deconnexionVolontaire = false;

  bool consommerDeconnexionVolontaire() {
    final valeur = _deconnexionVolontaire;
    _deconnexionVolontaire = false;
    return valeur;
  }

  /// Déconnexion locale uniquement (efface la session, jamais
  /// `onboarding_done`) — utilisée par [logout] ci-dessus ET par la
  /// déconnexion forcée sur 401 (`AuthInterceptor.onSessionExpired`).
  /// Aucun appel réseau ici : un appel authentifié pourrait lui-même
  /// renvoyer 401 et relancer cette méthode en boucle.
  Future<void> clearSession() async {
    // Mise à jour de l'état EN PREMIER : le routeur redirige vers /login
    // sans attendre le nettoyage du stockage.
    //
    // `copyWith` ne sait pas remettre un champ à null (`param ??
    // this.field`) : construction directe, `onboardingDone` préservé
    // (indicateur de l'appareil, pas de la session).
    value = YekiAuthSnapshot(bootstrapped: true, onboardingDone: value.onboardingDone);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_kToken);
      await prefs.remove(_kRole);
      await prefs.remove(_kFcmToken);
    } catch (_) {}
    await _deleteSecureToken();
    // Données hors ligne propres au compte : effacées à la déconnexion.
    ApiClient.viderCache();
    try {
      await CacheApiService.vider();
      await MediaPersoService.vider();
    } catch (_) {}
  }

  /// Mémorise localement le jeton FCM déjà enregistré côté backend par
  /// [PushNotificationService] — nécessaire pour pouvoir le désactiver à
  /// la déconnexion (voir [clearSession]) sans redemander le jeton au SDK
  /// Firebase à ce moment-là.
  Future<void> setFcmToken(String token) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kFcmToken, token);
  }

  Future<void> finishOnboarding() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kOnboarding, true);
    value = value.copyWith(onboardingDone: true);
  }
}

/// Instance unique, importée par `main.dart`, `app_router.dart` et
/// `AuthInterceptor`.
final AuthStateNotifier authState = AuthStateNotifier();
