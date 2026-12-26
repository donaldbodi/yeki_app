// lib/views/pages/enseignants/departement_models.dart
//
// Modèles Dart partagés entre les écrans enseignants qui gèrent un
// département (`detail_departement_page.dart`, P11.3) — réponse de
// `GET /enseignant/cadre/departement/<id>/`, distincte du modèle
// `DepartementItem` côté apprenant (`apprenants/formations_models.dart`) :
// champs orientés gestion (nb_apprenants, taux_completion par cours,
// enseignant_principal en objet) plutôt que catalogue/accès.

import 'package:yeki/core/utils/prix_departement.dart' as prix_utils;

class CoursCadreItem {
  const CoursCadreItem({
    required this.id,
    required this.titre,
    required this.niveau,
    required this.colorHex,
    required this.tauxCompletion,
    required this.nbApprenants,
    this.nbInscrits = 0,
    required this.nbLecons,
    required this.nbDevoirs,
    this.enseignantPrincipalNom,
    this.enseignantPrincipalId,
    this.descriptionBrief = '',
    this.iconName = 'school',
  });

  final int id;
  final String titre;
  final String niveau;
  final String colorHex;
  final double tauxCompletion;
  final int nbApprenants;

  /// Élèves ayant un abonnement en cours.
  final int nbInscrits;
  final int nbLecons;
  final int nbDevoirs;
  final String? enseignantPrincipalNom;
  final int? enseignantPrincipalId;
  final String descriptionBrief;
  final String iconName;

  /// Forme attendue par `ModifierCoursSheet`.
  Map<String, dynamic> versFormulaire() => {
        'id': id,
        'titre': titre,
        'niveau': niveau,
        'description_brief': descriptionBrief,
        'color_code': colorHex,
        'icon_name': iconName,
      };

  factory CoursCadreItem.fromJson(Map<String, dynamic> json) {
    final ep = json['enseignant_principal'];
    return CoursCadreItem(
      id: json['id'] as int,
      titre: json['titre']?.toString() ?? '',
      niveau: json['niveau']?.toString() ?? '',
      colorHex: json['color_code']?.toString() ?? '#135F74',
      tauxCompletion: (json['taux_completion'] as num?)?.toDouble() ?? 0.0,
      nbApprenants: (json['nb_apprenants'] as num?)?.toInt() ?? 0,
      nbInscrits: (json['nb_inscrits'] as num?)?.toInt() ?? 0,
      nbLecons: (json['nb_lecons'] as num?)?.toInt() ?? 0,
      nbDevoirs: (json['nb_devoirs'] as num?)?.toInt() ?? 0,
      enseignantPrincipalNom: ep is Map ? ep['nom']?.toString() : null,
      enseignantPrincipalId: ep is Map ? (ep['id'] as num?)?.toInt() : null,
      descriptionBrief: json['description_brief']?.toString() ?? '',
      iconName: json['icon_name']?.toString() ?? 'school',
    );
  }
}

class DepartementCadreDetail {
  const DepartementCadreDetail({
    required this.id,
    required this.nom,
    required this.colorHex,
    required this.typeDepartement,
    required this.nbApprenants,
    this.nbInscrits = 0,
    required this.prix,
    this.prixMensuel = 0,
    this.prixAnnuel = 0,
    required this.parcours,
    required this.ville,
    required this.tauxMoyen,
    required this.cours,
  });

  final int id;
  final String nom;
  final String colorHex;
  final String typeDepartement;
  final int nbApprenants;

  /// Élèves ayant un abonnement en cours.
  final int nbInscrits;
  final int prix;

  /// Prix réels des abonnements (voir `prix_departement.dart`).
  final int prixMensuel;
  final int prixAnnuel;
  bool get estGratuit => prix_utils.estGratuit(prixMensuel: prixMensuel, prixAnnuel: prixAnnuel, prix: prix);
  String get libellePrix =>
      prix_utils.libellePrixDepartement(prixMensuel: prixMensuel, prixAnnuel: prixAnnuel, prix: prix);
  final String parcours;
  final String ville;
  final double tauxMoyen;
  final List<CoursCadreItem> cours;

  factory DepartementCadreDetail.fromJson(Map<String, dynamic> json) {
    final coursJson = json['cours'] as List? ?? [];
    return DepartementCadreDetail(
      id: json['id'] as int,
      nom: json['nom']?.toString() ?? '',
      colorHex: json['couleur']?.toString() ?? '#135F74',
      typeDepartement: json['type_departement']?.toString() ?? 'cursus',
      nbApprenants: (json['nb_apprenants'] as num?)?.toInt() ?? 0,
      nbInscrits: (json['nb_inscrits'] as num?)?.toInt() ?? 0,
      prix: (json['prix'] as num?)?.toInt() ?? 0,
      prixMensuel: (json['prix_mensuel'] as num?)?.toInt() ?? 0,
      prixAnnuel: (json['prix_annuel'] as num?)?.toInt() ?? 0,
      parcours: json['parcours']?.toString() ?? '',
      ville: json['ville']?.toString() ?? '',
      tauxMoyen: (json['taux_moyen'] as num?)?.toDouble() ?? 0.0,
      cours: coursJson.map((e) => CoursCadreItem.fromJson(Map<String, dynamic>.from(e as Map))).toList(),
    );
  }
}
