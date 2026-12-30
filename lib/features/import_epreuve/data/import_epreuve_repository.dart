// lib/features/import_epreuve/data/import_epreuve_repository.dart
//
// Import d'une épreuve photographiée : analyse des photos par le serveur
// (Claude), puis enregistrement du brouillon relu dans un devoir ou un
// exercice. Photo du développement d'une réponse directe, copie corrigée.

import 'dart:typed_data';

import 'package:dio/dio.dart';

import 'package:yeki/core/network/api_client.dart';

/// Photo choisie par l'utilisateur, prête à l'envoi.
class PhotoEpreuve {
  const PhotoEpreuve({required this.octets, required this.nom});

  final Uint8List octets;
  final String nom;
}

class ImportEpreuveRepository {
  ImportEpreuveRepository({ApiClient? apiClient}) : _api = apiClient ?? ApiClient();

  final ApiClient _api;

  /// L'analyse lit plusieurs pages : jusqu'à deux ou trois minutes.
  static const _delaiAnalyse = Duration(minutes: 4);

  Future<Map<String, dynamic>> analyser(List<PhotoEpreuve> photos) async {
    final data = await _api.post(
      '/epreuves/analyser-photos/',
      data: FormData.fromMap({
        'photos': [for (final p in photos) MultipartFile.fromBytes(p.octets, filename: p.nom)],
      }),
      options: Options(sendTimeout: _delaiAnalyse, receiveTimeout: _delaiAnalyse),
    );
    return Map<String, dynamic>.from(data as Map);
  }

  Future<Map<String, dynamic>> importerDevoir(int devoirId, Map<String, dynamic> corps) async {
    final data = await _api.post('/devoirs/$devoirId/importer/', data: corps);
    return Map<String, dynamic>.from(data as Map);
  }

  Future<Map<String, dynamic>> importerExercice(int exerciceId, Map<String, dynamic> corps) async {
    final data = await _api.post('/exercices/$exerciceId/importer/', data: corps);
    return Map<String, dynamic>.from(data as Map);
  }

  /// Photo du développement d'une réponse directe (élève, composition en cours).
  Future<String?> joindrePhotoReponse(int devoirId, int questionId, PhotoEpreuve photo) async {
    final data = await _api.post(
      '/devoirs/$devoirId/questions/$questionId/photo/',
      data: FormData.fromMap({'photo': MultipartFile.fromBytes(photo.octets, filename: photo.nom)}),
      options: Options(sendTimeout: const Duration(minutes: 2)),
    );
    return (data as Map?)?['photo_url'] as String?;
  }

  Future<void> retirerPhotoReponse(int devoirId, int questionId) =>
      _api.delete('/devoirs/$devoirId/questions/$questionId/photo/');

  /// Copie de l'élève annotée par l'enseignant.
  Future<String?> deposerCopieCorrigee(int soumissionId, PhotoEpreuve fichier) async {
    final data = await _api.post(
      '/soumissions/$soumissionId/copie-corrigee/',
      data: FormData.fromMap({'fichier': MultipartFile.fromBytes(fichier.octets, filename: fichier.nom)}),
      options: Options(sendTimeout: const Duration(minutes: 2)),
    );
    return (data as Map?)?['copie_corrigee'] as String?;
  }
}
