import 'package:yeki/core/network/api_client.dart';
import 'package:yeki/core/network/api_endpoints.dart';
import 'package:yeki/models/compte_lie.dart' show MonCursus;
import 'package:yeki/views/pages/apprenants/formations_models.dart' show CoursItem, DepartementItem;
import 'package:yeki/views/pages/enseignants/departement_models.dart' show DepartementCadreDetail;

/// Un parcours (Cursus, Prépa Concours, Formations, etc.) — uniquement les
/// champs utiles à un menu déroulant, pas le modèle complet (voir
/// `ParcoursSerializer` côté backend, beaucoup plus riche).
class ParcoursOption {
  const ParcoursOption({required this.id, required this.nom, required this.typeParcours});

  final int id;
  final String nom;
  final String typeParcours;

  factory ParcoursOption.fromJson(Map<String, dynamic> json) => ParcoursOption(
        id: json['id'] as int,
        nom: json['nom'] as String? ?? '',
        typeParcours: json['type_parcours'] as String? ?? '',
      );
}

/// Un département — uniquement les champs utiles à un menu déroulant, pas
/// le modèle complet (voir `DepartementSerializer` côté backend).
class DepartementOption {
  const DepartementOption({required this.id, required this.nom, required this.parcoursId});

  final int id;
  final String nom;
  final int? parcoursId;

  factory DepartementOption.fromJson(Map<String, dynamic> json) => DepartementOption(
        id: json['id'] as int,
        nom: json['nom'] as String? ?? '',
        parcoursId: json['parcours'] as int?,
      );
}


/// Une page de `GET /cours/` (recherche, filtres, tri) et, si demandés, les
/// choix proposés dans les filtres.
class PageCours {
  const PageCours({required this.total, required this.cours, this.niveaux, this.departements, this.parcours});

  /// Nombre total de cours correspondant à la recherche (toutes pages).
  final int total;
  final List<Map<String, dynamic>> cours;
  final List<String>? niveaux;
  final List<DepartementOption>? departements;
  final List<ParcoursOption>? parcours;

  factory PageCours.fromJson(dynamic data) {
    final map = data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{'results': data};
    final resultats = (map['results'] as List? ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final filtres = map['filtres'] is Map ? Map<String, dynamic>.from(map['filtres'] as Map) : null;
    return PageCours(
      total: (map['count'] as num?)?.toInt() ?? resultats.length,
      cours: resultats,
      niveaux: filtres == null ? null : [for (final n in (filtres['niveaux'] as List? ?? const [])) n.toString()],
      departements: filtres == null
          ? null
          : [
              for (final d in (filtres['departements'] as List? ?? const []))
                DepartementOption(
                  id: (d as Map)['id'] as int,
                  nom: d['nom']?.toString() ?? '',
                  parcoursId: d['parcours_id'] as int?,
                ),
            ],
      parcours: filtres == null
          ? null
          : [
              for (final p in (filtres['parcours'] as List? ?? const []))
                ParcoursOption(id: (p as Map)['id'] as int, nom: p['nom']?.toString() ?? '', typeParcours: ''),
            ],
    );
  }
}

/// Un cours — uniquement les champs utiles à un menu déroulant (cascade
/// Parcours → Département → Niveau → Cours, ex. affectation d'un
/// répétiteur par le Service Client), pas le modèle complet.
class CoursOption {
  const CoursOption({required this.id, required this.titre, required this.niveau, required this.matiere});

  final int id;
  final String titre;
  final String niveau;
  final String matiere;

  factory CoursOption.fromJson(Map<String, dynamic> json) => CoursOption(
    id: json['id'] as int,
    titre: json['titre'] as String? ?? '',
    niveau: json['niveau'] as String? ?? '',
    matiere: json['matiere'] as String? ?? '',
  );
}

/// Une reprise de lecture récente (`GET /apprenant/lectures-recentes/`) —
/// carte "Continuer la lecture" (Accueil, Cursus).
class LectureRecente {
  const LectureRecente({
    required this.coursId,
    required this.coursTitre,
    required this.leconTitre,
    required this.coursColorHex,
    required this.pourcentage,
  });

  final int? coursId;
  final String coursTitre;
  final String leconTitre;
  final String? coursColorHex;
  final int pourcentage;

  factory LectureRecente.fromJson(Map<String, dynamic> json) => LectureRecente(
    coursId: json['cours_id'] as int?,
    coursTitre: json['cours_titre']?.toString() ?? '',
    leconTitre: json['lecon_titre']?.toString() ?? '',
    coursColorHex: json['cours_color'] as String?,
    pourcentage: (json['pourcentage'] as num? ?? 0).toInt(),
  );
}

/// Un niveau de formation professionnelle (`GET /niveaux-formation/`) —
/// liste fermée mais administrable, jamais figée en dur côté Flutter
/// (P11.6).
class NiveauFormation {
  const NiveauFormation({required this.code, required this.label});

  final String code;
  final String label;

  factory NiveauFormation.fromJson(Map<String, dynamic> json) =>
      NiveauFormation(code: json['code']?.toString() ?? '', label: json['label']?.toString() ?? '');
}

/// Parcours/départements/niveaux — CDC_DESIGN P5.4. Fonction canonique
/// unique consommée par tous les écrans qui ont besoin de ces listes
/// (inscription, filtres devoirs, création d'olympiade, tableau de bord
/// admin) — remplace 4 implémentations ad hoc qui dupliquaient chacune
/// leur propre appel réseau (voir docs/ecarts/register.md).
class FormationRepository {
  final ApiClient _api;

  FormationRepository({ApiClient? apiClient}) : _api = apiClient ?? ApiClient();

  List<T> _asList<T>(dynamic data, T Function(Map<String, dynamic>) fromJson) {
    final list = data is List ? data : (data['results'] as List? ?? []);
    return list.map((e) => fromJson(Map<String, dynamic>.from(e as Map))).toList();
  }

  /// [typeParcours] optionnel (ex. `'cursus'`) — l'inscription apprenant
  /// ne doit proposer que les parcours de type Cursus, Formations/Prépa
  /// Concours étant des contenus « haut de gamme » accessibles séparément
  /// après coup via une demande d'accès (bug corrigé : le menu déroulant
  /// d'inscription mélangeait jusqu'ici les 4 types sans distinction).
  Future<List<ParcoursOption>> parcours({String? typeParcours}) async {
    final data = await _api.get(
      FormationEndpoints.parcours,
      query: typeParcours != null ? {'type_parcours': typeParcours} : null,
    );
    return _asList(data, ParcoursOption.fromJson);
  }

  Future<List<DepartementOption>> departementsForParcours(int parcoursId) async {
    final data = await _api.get(FormationEndpoints.parcoursDepartements(parcoursId));
    return _asList(data, DepartementOption.fromJson);
  }

  /// Cours filtrés par département/niveau (`GET /cours/`, déjà utilisé par
  /// `pageCours`) — cascade de
  /// sélection de cours (ex. affectation d'un répétiteur par le Service
  /// Client). Tous les paramètres sont optionnels.
  Future<List<CoursOption>> coursFiltres({int? departementId, String? niveau}) async {
    final data = await _api.get(
      FormationEndpoints.cours,
      query: {
        'page_size': '100',
        if (departementId != null) 'departement_id': departementId.toString(),
        if (niveau != null && niveau.isNotEmpty) 'niveau': niveau,
      },
    );
    return _asList(data, CoursOption.fromJson);
  }

  /// Une page de la liste des cours visibles (administration générale,
  /// coordonnateur) : [page] commence à 1, 20 cours par page.
  Future<PageCours> pageCours({
    int page = 1,
    int parPage = 20,
    String? recherche,
    String? niveau,
    int? departementId,
    int? parcoursId,
    bool parTitre = false,
    bool avecFiltres = false,
  }) async {
    final data = await _api.get(
      FormationEndpoints.cours,
      query: {
        'page': page.toString(),
        'page_size': parPage.toString(),
        if (recherche != null && recherche.trim().isNotEmpty) 'q': recherche.trim(),
        if (niveau != null && niveau.isNotEmpty) 'niveau': niveau,
        if (departementId != null) 'departement_id': departementId.toString(),
        if (parcoursId != null) 'parcours_id': parcoursId.toString(),
        if (parTitre) 'tri': 'titre',
        if (avecFiltres) 'filtres': '1',
      },
    );
    return PageCours.fromJson(data);
  }

  /// Catalogue "Cursus" de l'apprenant connecté (`cursus_page.dart`, P11.2)
  /// — migre l'appel `http` brut vers `FormationEndpoints.apprenantCursus`
  /// (même endpoint qu'`ApiConstants.cursus`, deux systèmes de constantes
  /// pour la même route).
  Future<List<CoursItem>> cursus() async {
    final data = await _api.get(FormationEndpoints.apprenantCursus, query: {'page_size': '100'});
    return _asList(data, CoursItem.fromJson);
  }

  /// Catalogue "Prépa Concours" de l'apprenant connecté
  /// (`concours_pages.dart`, P11.2) — migre l'appel `http` brut.
  Future<List<DepartementItem>> prepaConcours() async {
    final data = await _api.get(FormationEndpoints.apprenantPrepaConcours, query: {'page_size': '100'});
    return _asList(data, DepartementItem.fromJson);
  }

  /// Catalogue "Formations" de l'apprenant connecté
  /// (`formations_pages.dart`, P11.2) — migre l'appel `http` brut.
  Future<List<DepartementItem>> formations() async {
    final data = await _api.get(FormationEndpoints.apprenantFormations, query: {'page_size': '100'});
    return _asList(data, DepartementItem.fromJson);
  }

  /// « Mes formations » (`type` = `formation`) ou « Mes prépas concours »
  /// (`type` = `prepa`) — deux listes distinctes, masqués compris.
  Future<List<DepartementItem>> mesDepartements(String type) async {
    final data = await _api.get(FormationEndpoints.apprenantMesDepartements, query: {'type': type});
    return _asList(data, DepartementItem.fromJson);
  }

  /// Ajoute un département à ma liste (le réaffiche s'il était masqué).
  Future<void> ajouterAMaListe(int departementId) async {
    await _api.post(FormationEndpoints.apprenantMesDepartements, data: {'departement_id': departementId});
  }

  /// Masque / réaffiche un département de ma liste — rien n'est perdu.
  Future<void> masquerDeMaListe(int departementId, {required bool masque}) async {
    await _api.patch(FormationEndpoints.apprenantMonDepartement(departementId), data: {'masque': masque});
  }

  /// Retire un département de ma liste : l'apprenant perd aussi ses
  /// abonnements et son accès à ce département.
  Future<void> retirerDeMaListe(int departementId) async {
    await _api.delete(FormationEndpoints.apprenantMonDepartement(departementId));
  }

  /// Départements du cursus de l'apprenant : suivis (dont l'actif) et
  /// ceux qu'il peut encore ajouter, dans le même parcours.
  Future<MonCursus> monCursus() async {
    final data = await _api.get(FormationEndpoints.apprenantMonCursus);
    return MonCursus.fromJson(Map<String, dynamic>.from(data as Map));
  }

  Future<void> ajouterDepartementCursus(int departementId) async {
    await _api.post(FormationEndpoints.apprenantMonCursus, data: {'departement_id': departementId});
  }

  /// Change le département actif. Niveau, abonnements et progression
  /// restent inchangés ; l'appelant demande ensuite une reconnexion.
  Future<void> activerDepartementCursus(int departementId) async {
    await _api.post(FormationEndpoints.apprenantMonCursusActiver, data: {'departement_id': departementId});
  }

  /// Niveaux distincts d'un département — endpoint public (consulté avant
  /// connexion depuis l'inscription).
  Future<List<String>> niveauxForDepartement(int departementId) async {
    final data = await _api.get(FormationEndpoints.departementsNiveaux(departementId));
    final list = data is List ? data : (data['results'] as List? ?? []);
    return list.map((e) => e.toString()).toList();
  }

  /// Niveaux distincts, toutes plateformes confondues — pour les écrans
  /// authentifiés qui filtrent sans se limiter à un département (filtre
  /// devoirs, création d'olympiade, tableau de bord admin).
  Future<List<String>> niveaux() async {
    final data = await _api.get(FormationEndpoints.niveaux);
    final list = data is List ? data : (data['results'] as List? ?? []);
    return list.map((e) => e.toString()).toList();
  }

  /// Niveaux de formation professionnelle (départements "formation métier")
  /// — liste fermée mais administrable côté backend (`ParametreSysteme`),
  /// jamais figée en dur côté Flutter (P11.6).
  Future<List<NiveauFormation>> niveauxFormation() async {
    final data = await _api.get(FormationEndpoints.niveauxFormation);
    final list = data is List ? data : (data['results'] as List? ?? []);
    return list.map((e) => NiveauFormation.fromJson(Map<String, dynamic>.from(e as Map))).toList();
  }

  /// Vérifie l'accès de l'apprenant connecté à un département à accès
  /// restreint — `{acces: bool, statut: String?}` (`en_attente`/`refusee`
  /// si une demande existe déjà, absent sinon).
  Future<Map<String, dynamic>> verifierAcces(int departementId) async {
    final data = await _api.get(FormationEndpoints.apprenantDepartementAcces(departementId));
    return Map<String, dynamic>.from(data as Map);
  }

  Future<void> demanderAcces(int departementId, String message) async {
    await _api.post(FormationEndpoints.departementsDemanderAcces(departementId), data: {'message': message});
  }

  /// Détail complet d'un département (concours/formation), vue apprenant
  /// — P8.3 : `concours_detail_page.dart` appelait à la main
  /// `${baseUrl}/departement/${id}/` (chemin inexistant côté backend,
  /// sans le préfixe `apprenant/` — confirmé en comparant avec
  /// `formation_detail_page.dart`, qui utilise déjà la bonne route).
  /// Corrigé ici via `FormationEndpoints.apprenantDepartement`
  /// (`ApprenantDepartementDetailView`, `GET /apprenant/departement/<pk>/`).
  Future<DepartementItem> detailApprenant(int departementId) async {
    final data = await _api.get(FormationEndpoints.apprenantDepartement(departementId));
    return DepartementItem.fromJson(Map<String, dynamic>.from(data as Map));
  }

  /// Choix (ou changement) du sous-niveau de l'apprenant dans une formation.
  Future<void> choisirSousNiveau(int departementId, String sousNiveau) =>
      _api.post(FormationEndpoints.apprenantDepartementSousNiveau(departementId), data: {'sous_niveau': sousNiveau});

  /// Demandes d'accès à un département restreint, filtrées par statut
  /// (`en_attente`/`acceptee`/`refusee`) — `gestion_demandes_page.dart`,
  /// P11.8.
  Future<List<Map<String, dynamic>>> demandesAcces(int departementId, String statut) async {
    final data = await _api.get(FormationEndpoints.departementsDemandes(departementId), query: {'statut': statut});
    final list = data is List ? data : (data['results'] as List? ?? []);
    return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  Future<void> traiterDemandeAcces(int departementId, int demandeId, {required String action, required String reponse}) =>
      _api.post(
        FormationEndpoints.departementsDemandesTraiter(departementId, demandeId),
        data: {'action': action, 'reponse': reponse},
      );

  /// Reprises de lecture récentes — carte "Continuer la lecture"
  /// (Accueil, P11.1 ; consommait déjà `cursus_page.dart` en `http` brut).
  Future<List<LectureRecente>> lecturesRecentes({int limit = 5}) async {
    final data = await _api.get(
      FormationEndpoints.apprenantLecturesRecentes,
      query: {'limit': limit.toString()},
    );
    return _asList(data, LectureRecente.fromJson);
  }

  /// Détail d'un département vu par son enseignant cadre (gestion — pas le
  /// même schéma que [detailApprenant]) — `detail_departement_page.dart`,
  /// P11.3, migre l'appel `http` brut vers `FormationEndpoints.
  /// enseignantCadreDepartement`.
  Future<DepartementCadreDetail> detailEnseignantCadre(int departementId) async {
    final data = await _api.get(FormationEndpoints.enseignantCadreDepartement(departementId));
    return DepartementCadreDetail.fromJson(Map<String, dynamic>.from(data as Map));
  }
}
