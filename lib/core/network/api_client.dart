// Point d'entrée réseau unique du projet. Tout nouveau code doit passer
// par `ApiClient` (ou un Repository construit dessus) — le paquet `http`
// est proscrit pour tout nouveau code (convention documentée, pas
// appliquée par un lint) : les 48+ fichiers qui l'utilisent encore
// directement migreront progressivement, à la refonte de leur écran.

import 'dart:async';
import 'dart:collection';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kDebugMode, kIsWeb, debugPrint;

import 'package:yeki/services/cache_api_service.dart';

import '../constants/api_constants.dart';
import 'api_exception.dart';
import 'connexions_http.dart';
import 'interceptors/auth_interceptor.dart';
import 'interceptors/error_interceptor.dart';
import 'interceptors/hors_ligne_interceptor.dart';
import 'interceptors/logging_interceptor.dart';
import 'interceptors/retry_interceptor.dart';

/// Singleton Dio unique de l'application — une seule base URL, un seul
/// jeu d'intercepteurs. Toute exception qui en sort est une
/// [ApiException] (jamais une `DioException` brute) : les appelants n'ont
/// besoin que d'un `catch (ApiException e)`.
class ApiClient {
  static final ApiClient _instance = ApiClient._internal();

  factory ApiClient() => _instance;

  static ApiClient get instance => _instance;

  late final Dio _dio;

  /// Timeout étendu pour les appels Yéki IA (LLM, plus lents) — à passer
  /// explicitement en `options` sur CE seul point d'appel, jamais au
  /// niveau global de `BaseOptions`.
  static const Duration iaTimeout = Duration(seconds: 60);

  ApiClient._internal() {
    _dio = Dio(
      BaseOptions(
        baseUrl: ApiConstants.baseUrl,
        connectTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 30),
        sendTimeout: const Duration(seconds: 30),
        headers: const {'Accept': 'application/json'},
      ),
    );
    configurerConnexions(_dio);

    // Ordre important : Dio exécute les intercepteurs dans l'ordre de la
    // liste. Auth doit injecter l'en-tête avant l'envoi (tôt) ; Retry doit
    // voir la DioException brute avant qu'Error ne la transforme (avant
    // Error) ; Error doit être en dernier puisqu'il produit l'ApiException
    // finale.
    _dio.interceptors.addAll([
      if (kDebugMode) LoggingInterceptor(),
      AuthInterceptor(),
      RetryInterceptor(_dio),
      // Avant ErrorInterceptor : sert le cache / met en file d'attente sans réseau.
      HorsLigneInterceptor(),
      ErrorInterceptor(),
    ]);
  }

  String _normalize(String path) => path.startsWith('/') ? path : '/$path';

  DateTime _dernierPrechauffage = DateTime.fromMillisecondsSinceEpoch(0);

  /// Ouvre la connexion au serveur d'avance (démarrage, retour dans l'app)
  /// pour que la première action de l'utilisateur ne paie pas l'ouverture
  /// d'une connexion chiffrée. Petite requête publique, résultat ignoré.
  void prechauffer() {
    final maintenant = DateTime.now();
    if (maintenant.difference(_dernierPrechauffage) < const Duration(seconds: 60)) return;
    _dernierPrechauffage = maintenant;
    _dio.head<void>(_normalize('/latest-version/')).then((_) {}, onError: (_) {});
  }

  Future<dynamic> _send(Future<Response> Function() call) async {
    try {
      final response = await call();
      return response.data;
    } on DioException catch (e) {
      // Diagnostic temporaire (bug en cours d'investigation, un TypeError
      // brut "String→Map" atteint l'appelant malgré une chaîne
      // d'intercepteurs qui ne devrait jamais laisser fuir autre chose
      // qu'une ApiException) — capture l'état RÉEL au tout premier point
      // d'interception, avant toute logique de conversion.
      debugPrint(
        'ApiClient._send() — DioException reçue : e.error.runtimeType=${e.error.runtimeType} '
        '| e.error=${e.error} | e.type=${e.type} | statusCode=${e.response?.statusCode} '
        '| responseDataType=${e.response?.data.runtimeType} | responseData=${e.response?.data}',
      );
      if (e.error is ApiException) throw e.error as ApiException;
      throw ApiException.network(e.message);
    }
  }

  // ── Affichage instantané (« comme WhatsApp ») ──────────────────────────
  // Une page déjà vue s'affiche tout de suite avec la dernière réponse connue
  // (mémoire, sinon téléphone), pendant qu'une requête en arrière-plan met
  // cette réponse à jour pour la visite suivante. Toute écriture (POST, PUT,
  // PATCH, DELETE) vide la mémoire : après une action de l'utilisateur, les
  // données relues sont toujours fraîches. Le geste « tirer pour actualiser »
  // et les sondages passent par [depuisReseau] et lisent toujours le serveur.

  static const _zoneReseau = #yekiDepuisReseau;
  static const _entreesMax = 400;
  static final LinkedHashMap<String, dynamic> _memoire = LinkedHashMap<String, dynamic>();
  static final Set<String> _rafraichissements = <String>{};

  /// Augmente à chaque écriture : une réponse partie avant ne doit pas
  /// remettre en mémoire des données d'avant l'écriture.
  static int _generation = 0;

  /// Réponses gardées sur le téléphone lors d'une session précédente :
  /// utilisables tant qu'aucune écriture n'a eu lieu dans cette session.
  static bool _ecritureDansLaSession = false;

  /// Toujours lus sur le serveur : jetons, argent, statut d'abonnement,
  /// épreuves chronométrées, mises à jour de l'app, validations du Service Client.
  static final _toujoursFrais = <RegExp>[
    RegExp(r'^/auth/'),
    RegExp(r'^/paiements/'),
    RegExp(r'^/abonnement'),
    RegExp(r'^/wallet/'),
    RegExp(r'^/retraits/'),
    RegExp(r'^/service-client/'),
    RegExp(r'^/(app/version|check-update|latest-version)/'),
    RegExp(r'/demarrer/'),
    RegExp(r'^/(exercices|devoirs|olympiades)/.*(questions|resultat)/'),
  ];

  /// Exécute [action] en lisant toujours le serveur (tirer pour actualiser,
  /// sondages périodiques).
  static Future<T> depuisReseau<T>(Future<T> Function() action) =>
      runZoned(action, zoneValues: {_zoneReseau: true});

  /// À la déconnexion ou au changement de compte.
  static void viderCache() {
    _memoire.clear();
    _generation++;
  }

  static bool _instantanePossible(String chemin, Options? options) =>
      Zone.current[_zoneReseau] != true &&
      options?.responseType == null &&
      !_toujoursFrais.any((r) => r.hasMatch(chemin));

  static void _memoriser(String cle, dynamic donnees) {
    if (!(donnees is Map || donnees is List)) return;
    _memoire.remove(cle);
    _memoire[cle] = donnees;
    if (_memoire.length > _entreesMax) _memoire.remove(_memoire.keys.first);
  }

  void _rafraichirEnFond(String chemin, Map<String, dynamic>? query, String cle) {
    if (!_rafraichissements.add(cle)) return;
    final generation = _generation;
    _send(() => _dio.get(chemin, queryParameters: query)).then(
      (donnees) {
        if (generation == _generation) _memoriser(cle, donnees);
      },
      onError: (_) {},
    ).whenComplete(() => _rafraichissements.remove(cle));
  }

  void _apresEcriture() {
    _ecritureDansLaSession = true;
    viderCache();
  }

  Future<dynamic> _ecrire(Future<dynamic> Function() envoi) async {
    _apresEcriture();
    try {
      return await envoi();
    } finally {
      // Une lecture partie pendant l'écriture ne doit pas être gardée.
      _apresEcriture();
    }
  }

  Future<dynamic> get(
    String path, {
    Map<String, dynamic>? query,
    Options? options,
    CancelToken? cancelToken,
  }) async {
    final chemin = _normalize(path);
    final instantane = _instantanePossible(chemin, options);
    final cle = CacheApiService.cle(chemin, query ?? const {});
    if (instantane) {
      if (_memoire.containsKey(cle)) {
        final connue = _memoire[cle];
        _memoriser(cle, connue);
        _rafraichirEnFond(chemin, query, cle);
        return connue;
      }
      if (!kIsWeb && !_ecritureDansLaSession) {
        final surTelephone = await CacheApiService.lire(cle).catchError((_) => null);
        if (surTelephone != null) {
          _memoriser(cle, surTelephone);
          _rafraichirEnFond(chemin, query, cle);
          return surTelephone;
        }
      }
    }
    final generation = _generation;
    final donnees = await _send(() => _dio.get(
          chemin,
          queryParameters: query,
          options: options,
          cancelToken: cancelToken,
        ));
    if (instantane && generation == _generation) _memoriser(cle, donnees);
    return donnees;
  }

  Future<dynamic> post(
    String path, {
    dynamic data,
    Map<String, dynamic>? query,
    Options? options,
    CancelToken? cancelToken,
  }) =>
      _ecrire(() => _send(() => _dio.post(
            _normalize(path),
            data: data,
            queryParameters: query,
            options: options,
            cancelToken: cancelToken,
          )));

  Future<dynamic> put(
    String path, {
    dynamic data,
    Map<String, dynamic>? query,
    Options? options,
    CancelToken? cancelToken,
  }) =>
      _ecrire(() => _send(() => _dio.put(
            _normalize(path),
            data: data,
            queryParameters: query,
            options: options,
            cancelToken: cancelToken,
          )));

  Future<dynamic> patch(
    String path, {
    dynamic data,
    Map<String, dynamic>? query,
    Options? options,
    CancelToken? cancelToken,
  }) =>
      _ecrire(() => _send(() => _dio.patch(
            _normalize(path),
            data: data,
            queryParameters: query,
            options: options,
            cancelToken: cancelToken,
          )));

  Future<dynamic> delete(
    String path, {
    dynamic data,
    Map<String, dynamic>? query,
    Options? options,
    CancelToken? cancelToken,
  }) =>
      _ecrire(() => _send(() => _dio.delete(
            _normalize(path),
            data: data,
            queryParameters: query,
            options: options,
            cancelToken: cancelToken,
          )));

  /// Dispatch générique par méthode HTTP (chaîne) — sert `OfflineService`/
  /// `SyncService`, qui stockent la méthode d'une action en attente comme
  /// une simple chaîne et n'ont ainsi plus besoin de leur propre `switch`.
  Future<dynamic> request(
    String method,
    String path, {
    dynamic data,
    Map<String, dynamic>? query,
    Options? options,
  }) {
    switch (method.toUpperCase()) {
      case 'GET':
        return get(path, query: query, options: options);
      case 'POST':
        return post(path, data: data, query: query, options: options);
      case 'PUT':
        return put(path, data: data, query: query, options: options);
      case 'PATCH':
        return patch(path, data: data, query: query, options: options);
      case 'DELETE':
        return delete(path, data: data, query: query, options: options);
      default:
        throw ArgumentError('Méthode HTTP inconnue : $method');
    }
  }

  /// Échappatoire pour le téléchargement de fichiers volumineux
  /// (`CacheManager`) : [url] doit être une URL ABSOLUE (média hors
  /// `baseUrl`, ex. Firebase Storage) — Dio ignore `baseUrl` dès que le
  /// chemin passé a déjà un schéma `http(s)`.
  Future<Response<ResponseBody>> downloadStream(
    String url, {
    CancelToken? cancelToken,
  }) {
    return _dio.get<ResponseBody>(
      url,
      options: Options(responseType: ResponseType.stream),
      cancelToken: cancelToken,
    );
  }
}
