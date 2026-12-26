// lib/features/directs/data/directs_repository.dart
//
// Directs vidéo du forum d'un cours (serveur : apps/forum/directs.py).

import 'package:yeki/core/network/api_client.dart';

class PersonneDirect {
  const PersonneDirect({required this.id, required this.nom});

  final int id;
  final String nom;

  static PersonneDirect? depuis(Object? json) =>
      json is Map ? PersonneDirect(id: (json['id'] as num).toInt(), nom: '${json['nom'] ?? ''}') : null;
}

class SeanceDirect {
  const SeanceDirect({
    required this.id,
    required this.coursId,
    required this.coursTitre,
    required this.titre,
    required this.description,
    required this.statut,
    required this.debutPrevu,
    required this.debutReel,
    required this.animateur,
    required this.intervenant,
    required this.estAnimateur,
    required this.videoUrl,
    required this.dureeSecondes,
  });

  final int id;
  final int coursId;
  final String coursTitre;
  final String titre;
  final String description;

  /// programme | en_cours | termine | annule
  final String statut;
  final DateTime debutPrevu;
  final DateTime? debutReel;
  final PersonneDirect animateur;
  final PersonneDirect? intervenant;
  final bool estAnimateur;
  final String? videoUrl;
  final int dureeSecondes;

  bool get enCours => statut == 'en_cours';
  bool get programme => statut == 'programme';
  bool get termine => statut == 'termine';

  factory SeanceDirect.fromJson(Map<String, dynamic> j) => SeanceDirect(
    id: (j['id'] as num).toInt(),
    coursId: (j['cours_id'] as num?)?.toInt() ?? 0,
    coursTitre: '${j['cours_titre'] ?? ''}',
    titre: '${j['titre'] ?? ''}',
    description: '${j['description'] ?? ''}',
    statut: '${j['statut'] ?? 'programme'}',
    debutPrevu: DateTime.tryParse('${j['debut_prevu']}')?.toLocal() ?? DateTime.now(),
    debutReel: DateTime.tryParse('${j['debut_reel']}')?.toLocal(),
    animateur: PersonneDirect.depuis(j['animateur']) ?? const PersonneDirect(id: 0, nom: ''),
    intervenant: PersonneDirect.depuis(j['intervenant']),
    estAnimateur: j['est_animateur'] == true,
    videoUrl: j['video_url'] as String?,
    dureeSecondes: (j['duree_secondes'] as num?)?.toInt() ?? 0,
  );
}

class AccesDirect {
  const AccesDirect({required this.url, required this.jeton, required this.seance});

  final String url;
  final String jeton;
  final SeanceDirect seance;
}

class DirectsRepository {
  DirectsRepository({ApiClient? apiClient}) : _api = apiClient ?? ApiClient();

  final ApiClient _api;

  /// (peut lancer un direct ?, séances du forum).
  Future<(bool, List<SeanceDirect>)> lister(int coursId) async {
    final data = Map<String, dynamic>.from(
      await ApiClient.depuisReseau(() => _api.get('/forum/directs/', query: {'cours_id': coursId})) as Map,
    );
    return (
      data['peut_lancer'] == true,
      [for (final s in data['seances'] as List? ?? const []) SeanceDirect.fromJson(Map<String, dynamic>.from(s as Map))],
    );
  }

  Future<SeanceDirect> creer({required int coursId, required String titre, String description = '', DateTime? debut}) async {
    final data = await _api.post('/forum/directs/', data: {
      'cours_id': coursId,
      'titre': titre,
      if (description.isNotEmpty) 'description': description,
      if (debut != null) 'debut_prevu': debut.toUtc().toIso8601String(),
    });
    return SeanceDirect.fromJson(Map<String, dynamic>.from(data as Map));
  }

  Future<AccesDirect> rejoindre(int seanceId) async {
    final data = Map<String, dynamic>.from(await _api.post('/forum/directs/$seanceId/rejoindre/') as Map);
    return AccesDirect(
      url: '${data['url']}',
      jeton: '${data['jeton']}',
      seance: SeanceDirect.fromJson(Map<String, dynamic>.from(data['seance'] as Map)),
    );
  }

  Future<void> intervenir(int seanceId) => _api.post('/forum/directs/$seanceId/intervenir/');

  Future<void> liberer(int seanceId) => _api.post('/forum/directs/$seanceId/liberer/');

  Future<void> terminer(int seanceId) => _api.post('/forum/directs/$seanceId/terminer/');
}
