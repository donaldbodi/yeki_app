/// Un des comptes liés d'un apprenant (un par niveau, même e-mail /
/// téléphone / mot de passe) — `resume_compte` côté backend.
class CompteLie {
  final int id;
  final String username;
  final String niveau;
  final String parcours;
  final String departement;
  final String role;
  final bool actuel;

  const CompteLie({
    required this.id,
    required this.username,
    required this.niveau,
    required this.parcours,
    required this.departement,
    required this.role,
    required this.actuel,
  });

  factory CompteLie.fromJson(Map<String, dynamic> json) => CompteLie(
        id: json['id'] as int,
        username: json['username'] as String? ?? '',
        niveau: json['niveau'] as String? ?? '',
        parcours: json['parcours'] as String? ?? '',
        departement: json['departement'] as String? ?? '',
        role: json['role'] as String? ?? '',
        actuel: json['actuel'] as bool? ?? false,
      );

  /// « Licence 1 · Université — Physique »
  String get description {
    final lieu = [parcours, departement].where((e) => e.isNotEmpty).join(' — ');
    return [niveau, lieu].where((e) => e.isNotEmpty).join(' · ');
  }
}

/// Département du cursus de l'apprenant (`GET /apprenant/mon-cursus/`).
class DepartementCursus {
  final int id;
  final String nom;
  final String description;
  final String couleur;
  final String? imageUrl;
  final int nbCours;
  final bool actif;
  final bool premium;

  const DepartementCursus({
    required this.id,
    required this.nom,
    required this.description,
    required this.couleur,
    required this.imageUrl,
    required this.nbCours,
    required this.actif,
    required this.premium,
  });

  factory DepartementCursus.fromJson(Map<String, dynamic> json) => DepartementCursus(
        id: json['id'] as int,
        nom: json['nom'] as String? ?? '',
        description: json['description'] as String? ?? '',
        couleur: json['couleur'] as String? ?? '#2884A0',
        imageUrl: json['image_url'] as String?,
        nbCours: json['nb_cours'] as int? ?? 0,
        actif: json['actif'] as bool? ?? false,
        premium: json['premium'] as bool? ?? false,
      );
}

class MonCursus {
  final String? parcoursNom;
  final String niveau;
  final List<DepartementCursus> suivis;
  final List<DepartementCursus> disponibles;

  const MonCursus({
    required this.parcoursNom,
    required this.niveau,
    required this.suivis,
    required this.disponibles,
  });

  factory MonCursus.fromJson(Map<String, dynamic> json) {
    List<DepartementCursus> liste(String cle) => (json[cle] as List? ?? [])
        .map((e) => DepartementCursus.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    final parcours = json['parcours'];
    return MonCursus(
      parcoursNom: parcours is Map ? parcours['nom'] as String? : null,
      niveau: json['niveau'] as String? ?? '',
      suivis: liste('suivis'),
      disponibles: liste('disponibles'),
    );
  }
}
