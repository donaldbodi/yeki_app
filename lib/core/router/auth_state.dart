import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:yeki/core/network/api_exception.dart';
import 'package:yeki/repositories/auth_repository.dart';
import 'package:yeki/repositories/notification_repository.dart';
import 'package:yeki/services/cache_api_service.dart';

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
      final secureToken = await _readSecureToken();
      value = YekiAuthSnapshot(
        bootstrapped: true,
        token: secureToken ?? prefs.getString(_kToken),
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
  }

  /// Déconnexion normale : appel best-effort à `/auth/logout/` (réutilise
  /// `AuthRepository`, P3.2 — pas de nouvel appel HTTP réécrit ici) puis
  /// nettoyage local. Les erreurs de l'appel API sont ignorées : la
  /// session locale doit être effacée même si le serveur est injoignable.
  Future<void> logout() async {
    try {
      // Bug corrigé (« la déconnexion ne fonctionne pas correctement ») :
      // sans limite, un serveur lent faisait attendre jusqu'à 40 s
      // (délais réseau du client) avant toute déconnexion visible.
      await AuthRepository().logout().timeout(const Duration(seconds: 4));
    } on ApiException {
      // Best-effort : on efface la session locale même en cas d'échec.
    } catch (_) {}
    _deconnexionVolontaire = true;
    await clearSession();
  }

  /// Passage sur un autre compte lié (même personne, autre niveau) : la
  /// session courante est fermée localement (cache, jeton push) puis celle
  /// du compte choisi est ouverte — le routeur renvoie vers l'accueil.
  Future<void> changerDeSession({required String token, required String role}) async {
    _deconnexionVolontaire = true;
    await clearSession();
    await login(token: token, role: role);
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
  /// déconnexion forcée sur 401 (`AuthInterceptor.onSessionExpired`,
  /// P3.2), qui ne doit PAS retenter un appel API déjà voué à échouer
  /// (le serveur vient de dire que le token est invalide).
  Future<void> clearSession() async {
    final prefs = await SharedPreferences.getInstance();
    // Désactivation OBLIGATOIRE du jeton push côté backend (P10.3/CDC §9.2)
    // — sinon le prochain utilisateur de cet appareil reçoit les
    // notifications du précédent. Best-effort : ne doit jamais bloquer la
    // déconnexion si le réseau est indisponible.
    final fcmToken = prefs.getString(_kFcmToken);
    if (fcmToken != null && fcmToken.isNotEmpty) {
      try {
        await NotificationRepository().supprimerDeviceToken(fcmToken);
      } catch (_) {}
    }
    await _deleteSecureToken();
    // Données hors ligne propres au compte : effacées à la déconnexion.
    await CacheApiService.vider();
    await prefs.remove(_kToken);
    await prefs.remove(_kRole);
    await prefs.remove(_kFcmToken);
    // Bug corrigé (déconnexion ne redirigeait jamais vers /login) :
    // `copyWith` utilise le motif `param ?? this.field`, qui ne peut pas
    // distinguer « non fourni » de « remise à null volontaire » —
    // `copyWith(token: null)` renvoyait donc l'ANCIEN token, jamais
    // effacé de `authState.value` malgré le stockage bien vidé
    // ci-dessus. `snapshot.isAuthenticated` restait `true` pour
    // toujours, empêchant `guards.dart` de détecter la déconnexion.
    // Construction directe plutôt que `copyWith` : `token`/`role`
    // prennent leurs valeurs par défaut (`null`), `onboardingDone` est
    // explicitement préservé (indicateur au niveau de l'appareil, pas
    // de la session — la préférence `_kOnboarding` n'est pas supprimée
    // ci-dessus non plus).
    value = YekiAuthSnapshot(bootstrapped: true, onboardingDone: value.onboardingDone);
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
