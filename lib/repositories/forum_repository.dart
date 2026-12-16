import 'dart:typed_data';

import 'package:dio/dio.dart' show FormData, MultipartFile, Options;

import 'package:yeki/core/network/api_client.dart';
import 'package:yeki/core/network/api_endpoints.dart';
import 'package:yeki/models/vocapic_models.dart';

/// Texte d'une question composée seulement de médias (le serveur exige un
/// texte) — masqué à l'affichage.
const String kMessageAvecMedia = '[Message avec média]';

/// Un Vocapic pèse quelques Mo : délais adaptés aux connexions lentes.
final Options _envoiMedia = Options(
  sendTimeout: const Duration(minutes: 5),
  receiveTimeout: const Duration(seconds: 90),
);

/// Champs attendus par `apps/forum/vocapic.py`.
Map<String, dynamic> _champsVocapic(List<SequenceVocapic> sequences) => {
  for (final (i, s) in sequences.indexed) ...{
    'vocapic_image_$i': MultipartFile.fromBytes(s.image!, filename: 'vocapic_$i.jpg'),
    'vocapic_audio_$i': MultipartFile.fromBytes(s.audio!, filename: 'vocapic_$i.${s.extension}'),
    'vocapic_duree_$i': s.dureeMs,
  },
};

/// Forum (P10.5 — étendu au-delà de la liste initiale : détail, réponses,
/// likes, résolution, sondage temps réel), consommé par `forum_page.dart`,
/// `details_question_forum.dart` et `form_preoccupation_sheet.dart`.
class ForumRepository {
  final ApiClient _api;

  ForumRepository({ApiClient? apiClient}) : _api = apiClient ?? ApiClient();

  Future<List<Map<String, dynamic>>> listQuestions({String? source, int? coursId}) async {
    final query = <String, dynamic>{};
    if (source != null && source != 'tous') query['source'] = source;
    if (coursId != null) query['cours_id'] = coursId.toString();
    final data = await _api.get(ForumEndpoints.forumQuestions, query: query.isEmpty ? null : query);
    final list = data is List ? data : (data['results'] as List? ?? []);
    return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  /// [compterVue] : `false` pour un rechargement déclenché par le temps réel,
  /// qui n'est pas une nouvelle consultation.
  Future<Map<String, dynamic>> getQuestion(int id, {bool compterVue = true}) async {
    final data = await _api.get(
      ForumEndpoints.forumQuestionsDetail(id),
      query: compterVue ? null : {'sans_vue': '1'},
    );
    return Map<String, dynamic>.from(data as Map);
  }

  /// Sondage léger (`?since=`) — repli quand le WebSocket du forum est
  /// indisponible, voir `ApiConstants.forumRealtimeEnabled`.
  Future<Map<String, dynamic>> sonderActivite(String room, {DateTime? since}) async {
    final query = since != null ? {'since': since.toUtc().toIso8601String()} : null;
    final data = await _api.get(ForumEndpoints.forumMessages(room), query: query);
    return Map<String, dynamic>.from(data as Map);
  }

  /// Répond à une question. `imageBytes` optionnel (jamais `dart:io File` —
  /// portabilité web, voir `YkPickedFile`).
  Future<void> repondre({
    required int questionId,
    required String contenu,
    Uint8List? imageBytes,
    String? imageNom,
    List<SequenceVocapic> vocapic = const [],
  }) async {
    final avecMedia = imageBytes != null || vocapic.isNotEmpty;
    final data = avecMedia
        ? FormData.fromMap({
            'contenu': contenu,
            if (imageBytes != null)
              'image': MultipartFile.fromBytes(imageBytes, filename: imageNom ?? 'image.jpg'),
            ..._champsVocapic(vocapic),
          })
        : {'contenu': contenu};
    await _api.post(
      ForumEndpoints.forumQuestionsRepondre(questionId),
      data: data,
      options: avecMedia ? _envoiMedia : null,
    );
  }

  Future<Map<String, dynamic>> liker(int reponseId) async {
    final data = await _api.post(ForumEndpoints.forumReponsesLiker(reponseId));
    return Map<String, dynamic>.from(data as Map);
  }

  Future<void> marquerSolution(int reponseId) async {
    await _api.patch(ForumEndpoints.forumReponsesSolution(reponseId));
  }

  Future<void> resoudreQuestion(int questionId) async {
    await _api.patch(ForumEndpoints.forumQuestionsResoudre(questionId));
  }

  /// Crée une question et renvoie l'objet COMPLET tel que sérialisé par le
  /// backend (`QuestionForumListSerializer` — `id`, `cours_id`,
  /// `cours_titre`, etc.). L'appelant doit naviguer d'après CETTE réponse,
  /// jamais d'après les valeurs qu'il a lui-même envoyées (P10.5 : le
  /// backend fait autorité sur le `cours_id` réellement enregistré).
  Future<Map<String, dynamic>> creerQuestion({
    required String contenu,
    required String source,
    int? leconId,
    String? leconTitre,
    int? coursId,
    String? coursTitre,
    int? exerciceId,
    String? exerciceTitre,
    int? devoirId,
    String? devoirTitre,
    Uint8List? imageBytes,
    Uint8List? audioBytes,
    String? audioNom,
    List<SequenceVocapic> vocapic = const [],
  }) async {
    final champs = <String, dynamic>{'contenu': contenu, 'source': source};
    if (leconId != null) {
      champs['lecon_id'] = leconId;
      champs['lecon_titre'] = leconTitre ?? '';
    }
    if (coursId != null) {
      champs['cours_id'] = coursId;
      champs['cours_titre'] = coursTitre ?? '';
    }
    if (exerciceId != null) {
      champs['exercice_id'] = exerciceId;
      champs['exercice_titre'] = exerciceTitre ?? '';
    }
    if (devoirId != null) {
      champs['devoir_id'] = devoirId;
      champs['devoir_titre'] = devoirTitre ?? '';
    }
    final horodatage = DateTime.now().millisecondsSinceEpoch;
    final extensionAudio = audioNom?.split('.').last.toLowerCase() ?? 'm4a';
    final data = (imageBytes != null || audioBytes != null || vocapic.isNotEmpty)
        ? await _api.post(
            ForumEndpoints.forumQuestions,
            data: FormData.fromMap({
              ...champs,
              if (imageBytes != null)
                'image': MultipartFile.fromBytes(imageBytes, filename: 'question_image_$horodatage.jpg'),
              if (audioBytes != null)
                'audio': MultipartFile.fromBytes(audioBytes, filename: 'question_audio_$horodatage.$extensionAudio'),
              ..._champsVocapic(vocapic),
            }),
            options: _envoiMedia,
          )
        : await _api.post(ForumEndpoints.forumQuestions, data: champs);
    return Map<String, dynamic>.from(data as Map);
  }
}
