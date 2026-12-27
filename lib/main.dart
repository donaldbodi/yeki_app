// lib/main.dart — point d'entrée. Démarrage réel : core/router/guards.dart
// et features/splash/presentation/splash_page.dart.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:yeki/core/network/api_client.dart';
import 'package:flutter/foundation.dart' show kIsWeb, debugPrint;
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_quill/flutter_quill.dart' show FlutterQuillLocalizations;
import 'package:intl/date_symbol_data_local.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:yeki/core/network/interceptors/auth_interceptor.dart';
import 'package:yeki/core/providers/auth_provider.dart';
import 'package:yeki/core/providers/router_provider.dart';
import 'package:yeki/core/providers/theme_provider.dart';
import 'package:yeki/core/i18n/langue.dart';
import 'package:yeki/core/router/auth_state.dart';
import 'package:yeki/core/design/theme/yeki_theme.dart';
import 'package:yeki/firebase_options.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:yeki/widgets/verrou_biometrique.dart';
import 'package:yeki/services/ads_service.dart';
import 'package:yeki/services/cache_api_service.dart';
import 'package:yeki/services/cache_manager.dart';
import 'package:yeki/services/images_hors_ligne.dart';
import 'package:yeki/services/reseau_service.dart';
import 'package:yeki/services/notification_service.dart';
import 'package:yeki/services/offline_encryption_service.dart';
import 'package:yeki/services/offline_service.dart';
import 'package:yeki/services/push_notification_service.dart';
import 'package:yeki/services/sync_service.dart';

void main() {
  // Diagnostic global (aucune exception applicative connue ne devrait
  // jamais l'atteindre — `ApiClient`/`ErrorInterceptor` garantissent déjà
  // que toute erreur réseau devient une `ApiException` proprement
  // attrapée) : plusieurs TypeError bruts ("String" casté en "Map") ont
  // été rapportés en production (passer un exercice) sans qu'aucun des
  // `debugPrint` déjà posés dans la chaîne réseau ne s'affiche — signe
  // qu'ils échappent à TOUT `try/catch` existant, probablement dans un
  // `Future` non attendu quelque part. `runZonedGuarded` +
  // `FlutterError.onError` sont le seul filet qui peut encore les
  // intercepter et en logguer le type/message/pile d'appel réels, plutôt
  // que de continuer à deviner à l'aveugle.
  runZonedGuarded(_bootstrap, (error, stack) {
    debugPrint('main() — exception non interceptée (zone racine) : $error\n$stack');
  });
}

void _bootstrap() async {
  WidgetsFlutterBinding.ensureInitialized();
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    debugPrint('main() — FlutterError.onError : ${details.exceptionAsString()}\n${details.stack}');
  };
  // Aucune étape ci-dessous ne doit empêcher le premier écran : chacune a un
  // délai maximal et son échec est seulement journalisé. Avant, une erreur
  // (Firebase injoignable sur une connexion lente, par exemple) arrêtait
  // `_bootstrap` avant `runApp` : le logo tournait indéfiniment.
  //
  // Aucune init de locale n'existait auparavant (dates formatées en
  // anglais par défaut) — requis par YkDateTimePicker, voir P4.7.
  // Mobile : la clé du contenu hors ligne vient du Keystore Android, lent au
  // premier accès. Sa lecture démarre tout de suite, en parallèle des
  // étapes suivantes (gardée en mémoire ensuite, voir OfflineEncryptionService).
  if (!kIsWeb) unawaited(OfflineEncryptionService.getOrCreateKey().then((_) {}, onError: (_) {}));
  await _sansBloquer('dates', () => initializeDateFormatting('fr_FR'));
  // Langue de l'application (Paramètres), par défaut celle du téléphone.
  await _sansBloquer('langue', LangueApp.init);
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent, statusBarIconBrightness: Brightness.dark));
  await _sansBloquer('orientation', () => SystemChrome.setPreferredOrientations(
      [DeviceOrientation.portraitUp, DeviceOrientation.portraitDown]));
  final firebasePret = await _sansBloquer(
    'firebase',
    () => Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform),
    delai: const Duration(seconds: 15),
  );
  // Doit être enregistré tôt, une seule fois — SDK firebase_messaging.
  if (firebasePret) FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
  // Bug corrigé (chargement trop long) : ces initialisations étaient
  // attendues AVANT le premier écran — jusqu'à 5 s pour UpdateService
  // (interrogation de Firebase Storage avec délai de 5 s) à chaque
  // lancement. Aucune n'est nécessaire pour afficher l'app : elles partent
  // en arrière-plan.
  unawaited(NotificationService().initialize());
  // Init SDK au démarrage (pratique standard) — ne DISPLAY jamais rien
  // ici, seulement l'initialisation ; l'interdit CDC « jamais de pub au
  // démarrage » porte sur l'AFFICHAGE, pas sur ce préchargement.
  // `dateNaissanceIso` absente tant qu'aucun profil n'est chargé — un 2ᵉ
  // appel avec la vraie date a lieu dans apprenant_shell.dart une fois
  // `currentUserProvider` résolu (idempotent, voir AdsService.init).
  unawaited(AdsService.instance.init());
  // 401 → refreshListenable (GoRouter ↔ authState) redirige seul vers
  // /login, sans BuildContext — guards.dart.
  AuthInterceptor.onSessionExpired = authState.clearSession;
  // Yéki Web : une visite comptée par ouverture (statistiques de
  // l'administrateur général, robots exclus côté serveur).
  if (kIsWeb) unawaited(ApiClient().post('/frequentation/web/').then((_) {}, onError: (_) {}));
  if (!kIsWeb) {
    // Connexion au serveur ouverte pendant que l'app démarre, puis rouverte
    // à chaque retour dans l'app (voir ApiClient.prechauffer).
    ApiClient().prechauffer();
    _ecouteurCycleDeVie = AppLifecycleListener(onResume: ApiClient().prechauffer);
    await OfflineService.init();
    await CacheManager().init();
    // Hors ligne « comme WhatsApp » : réponses du serveur et photos gardées
    // sur le téléphone, envois en attente renvoyés au retour du réseau.
    await CacheApiService.init();
    await ImagesHorsLigne.init();
    unawaited(ReseauService.demarrer());
    SyncService().startAutoSync();
  } else {
    // Web : pas d'écran de démarrage dans l'app (le chargement du site
    // affiche déjà le logo, voir web/index.html). La session est restaurée
    // ici, avant le premier écran — une simple lecture locale — et le
    // routeur passe directement à la bonne page, sans afficher /splash.
    try {
      await authState.bootstrap().timeout(const Duration(seconds: 2));
    } catch (_) {
      if (!authState.value.bootstrapped) {
        authState.value = authState.value.copyWith(bootstrapped: true);
      }
    }
    if (firebasePret && authState.value.isAuthenticated) unawaited(PushNotificationService().initialiser());
  }
  runApp(const ProviderScope(child: YekiApp()));
}

// Gardé en vie pendant toute l'exécution de l'app (mobile).
// ignore: unused_element
AppLifecycleListener? _ecouteurCycleDeVie;

/// Exécute une étape du démarrage sans jamais bloquer le premier écran :
/// `false` si elle a échoué ou dépassé [delai].
Future<bool> _sansBloquer(String nom, Future<void> Function() etape,
    {Duration delai = const Duration(seconds: 5)}) async {
  try {
    await etape().timeout(delai);
    return true;
  } catch (e) {
    debugPrint('main() — étape « $nom » ignorée : $e');
    return false;
  }
}
class YekiApp extends ConsumerWidget {
  const YekiApp({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Bug corrigé : `authProvider` (auth_provider.dart) contient déjà
    // l'invalidation de `currentUserProvider`/`notificationsProvider` à
    // chaque bascule de compte — mais un `AsyncNotifierProvider` est lazy,
    // son `build()` (qui attache le listener sur `authState`) ne
    // s'exécutait jamais faute d'être observé nulle part. `ref.listen`
    // (pas `ref.watch`, pour ne pas reconstruire toute l'app à chaque
    // connexion/déconnexion) le maintient vivant dès le démarrage.
    ref.listen(authProvider, (_, _) {});
    final modeTheme = ref.watch(themeProvider).valueOrNull ?? ThemeMode.system;
    final routeur = ref.watch(routerProvider);
    // Changer de langue (Paramètres) reconstruit l'application.
    return ValueListenableBuilder<String>(
      valueListenable: LangueApp.courante,
      builder: (context, langue, _) => MaterialApp.router(
      debugShowCheckedModeBanner: false,
      title: 'Yéki',
      // Bornage textScaler ×0,85–×1,60 (CDC_DESIGN §3.4) — voir P4.1.
      builder: (context, child) => VerrouBiometrique(child: YekiTheme.clampedBuilder(context, child)),
      theme: YekiTheme.light(),
      darkTheme: YekiTheme.dark(),
      themeMode: modeTheme,
      locale: Locale(langue),
      supportedLocales: const [Locale('fr'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        // Requis par YkRichEditor (flutter_quill) — voir P4.5.
        FlutterQuillLocalizations.delegate,
      ],
      routerConfig: routeur,
      ),
    );
  }
}
