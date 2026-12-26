import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import 'package:yeki/core/network/api_client.dart';
import 'package:yeki/core/network/api_endpoints.dart';
import 'package:yeki/services/cache_api_service.dart';

/// Garde défensive partagée par `secondaire()`/`principal()`/`cadre()`/
/// `admin()` — même motif déjà appliqué aux méthodes qui renvoient une
/// `List` dans ce fichier (`data is List ? ...`), jamais répliqué ici :
/// un cast `Map<String, dynamic>.from(data as Map)` sans garde lève un
/// `TypeError` brut (jamais une `ApiException`) si `data` n'est pas un
/// Map — réponse tronquée/non-JSON, timeout de plateforme — masqué par
/// le `catch` générique de l'écran appelant en message trompeur
/// ("Impossible de charger..."). `debugPrint` du type réel pour
/// diagnostiquer sans deviner si ça se reproduit.
Map<String, dynamic> _asMap(dynamic data, String origine) {
  if (data is Map) return Map<String, dynamic>.from(data);
  debugPrint('DashboardRepository.$origine() — réponse inattendue : ${data.runtimeType}');
  return <String, dynamic>{};
}

/// Tableaux de bord enseignants (P11.5) — migre les appels `http` bruts
/// des 4 dashboards (secondaire/principal/cadre/coordonnateur) vers
/// `ApiClient`. Les réponses restent des `Map`/`List` brutes (pas de
/// modèles typés) : chaque dashboard a un schéma trop différent des 3
/// autres pour justifier un modèle partagé dans le périmètre de ce
/// ticket (squelette + `YkStatCard`, pas une refonte de la couche
/// données) — cohérent avec l'usage déjà fait de ces mêmes champs bruts
/// dans les écrans avant migration.
/// Aucune réponse gardée pour cet écran : il faut attendre le réseau.
class PasEnCache implements Exception {
  const PasEnCache();
}

class DashboardRepository {
  final ApiClient _api;
  final bool _depuisCache;

  DashboardRepository({ApiClient? apiClient}) : _api = apiClient ?? ApiClient(), _depuisCache = false;

  /// Lit la dernière réponse gardée sur l'appareil, sans réseau : l'écran
  /// s'affiche aussitôt, puis se met à jour avec la réponse fraîche. Lève
  /// [PasEnCache] si rien n'est gardé (premier affichage, version web).
  DashboardRepository.depuisCache() : _api = ApiClient(), _depuisCache = true;

  Future<dynamic> _get(String chemin, {Map<String, dynamic>? query}) async {
    if (!_depuisCache) return _api.get(chemin, query: query);
    final donnees = await CacheApiService.lire(CacheApiService.cle(chemin.startsWith('/') ? chemin : '/$chemin', query ?? const {}));
    if (donnees == null) throw const PasEnCache();
    return donnees;
  }

  Future<Map<String, dynamic>> secondaire() async {
    final data = await _get(AccountsEndpoints.enseignantDashboard);
    return _asMap(data, 'secondaire');
  }

  Future<Map<String, dynamic>> principal() async {
    final data = await _get(FormationEndpoints.principalDashboardStats);
    return _asMap(data, 'principal');
  }

  Future<List<Map<String, dynamic>>> principalCours() async {
    final data = await _get(FormationEndpoints.enseignantPrincipalCours);
    final list = data is List ? data : (data['results'] as List? ?? []);
    return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  Future<void> ajouterEnseignant(int coursId, int enseignantId) =>
      _api.post(FormationEndpoints.coursAddEnseignant(coursId), data: {'enseignant_id': enseignantId});

  Future<void> retirerEnseignant(int coursId, int enseignantId) =>
      _api.post(FormationEndpoints.coursRemoveEnseignant(coursId), data: {'enseignant_id': enseignantId});

  /// [role] : `'enseignant'`/`'principal'`/`'cadre'` — filtre backend.
  Future<List<Map<String, dynamic>>> enseignantsListe(String role) async {
    final data = await _get(AccountsEndpoints.enseignantsListe, query: {'role': role});
    final list = data is List ? data : (data['results'] as List? ?? []);
    return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  Future<Map<String, dynamic>> cadre() async {
    final data = await _get(FormationEndpoints.enseignantCadreDashboard);
    return _asMap(data, 'cadre');
  }

  Future<List<Map<String, dynamic>>> mesOlympiadesCadre() async {
    final data = await _get(EvaluationEndpoints.olympiadesCadreMesOlympiades);
    final list = data is List ? data : (data['results'] as List? ?? []);
    return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  Future<void> changerEnseignantPrincipal(int coursId, int enseignantId) => _api.patch(
    FormationEndpoints.coursChangerEnseignantPrincipal(coursId),
    data: {'enseignant_principal_id': enseignantId},
  );

  Future<List<Map<String, dynamic>>> cadreDevoirs() async {
    final data = await _get(EvaluationEndpoints.devoirsCadreMesDevoirs);
    final list = data is List ? data : (data['results'] as List? ?? []);
    return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  Future<void> lierDevoirOlympiade(int olympiadeId, int devoirId) =>
      _api.post(EvaluationEndpoints.olympiadesLierDevoir(olympiadeId), data: {'devoir_id': devoirId});

  Future<Map<String, dynamic>> admin() async {
    final data = await _get(AccountsEndpoints.enseignantAdminDashboard);
    return _asMap(data, 'admin');
  }

  Future<List<Map<String, dynamic>>> tousLesCours() async {
    final data = await _get(FormationEndpoints.cours);
    final list = data is List ? data : (data['results'] as List? ?? []);
    return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  Future<void> changerCadre(int departementId, int cadreId) =>
      _api.patch(FormationEndpoints.departementsChangerCadre(departementId), data: {'cadre_id': cadreId});

  /// Renvoie le département créé (son `id` sert à déposer le modèle de
  /// certificat juste après).
  Future<Map<String, dynamic>> creerDepartement(Map<String, dynamic> donnees) async {
    final data = await _api.post(FormationEndpoints.departementsCreer, data: donnees);
    return data is Map ? Map<String, dynamic>.from(data) : const <String, dynamic>{};
  }

  /// Modèle du certificat d'une formation certifiante : image (facultative
  /// si déjà déposée) et hauteur du nom et de la ligne de détails (0 à 1).
  Future<void> envoyerModeleCertificat(
    int departementId, {
    Uint8List? octets,
    String? nomFichier,
    required double positionNom,
    required double positionDetails,
  }) =>
      _api.post(
        FormationEndpoints.departementModeleCertificat(departementId),
        data: FormData.fromMap({
          if (octets != null) 'modele': MultipartFile.fromBytes(octets, filename: nomFichier ?? 'modele.png'),
          'position_nom': positionNom.toStringAsFixed(3),
          'position_details': positionDetails.toStringAsFixed(3),
        }),
      );

  Future<void> modifierDepartement(int departementId, Map<String, dynamic> donnees) =>
      _api.patch(FormationEndpoints.adminDepartementsUpdate(departementId), data: donnees);

  /// Cours d'un département, vue gestion (`nb_apprenants`/`taux_completion`
  /// par cours) — schéma distinct de `CoursRepository.listForDepartement`
  /// (vue catalogue apprenant, `CoursItem`, sans ces champs de suivi).
  Future<List<Map<String, dynamic>>> departementCours(int departementId) async {
    final data = await _get(FormationEndpoints.departementsCours(departementId));
    final list = data is List ? data : (data['results'] as List? ?? []);
    return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }
}
