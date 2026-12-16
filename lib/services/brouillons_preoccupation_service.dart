// lib/services/brouillons_preoccupation_service.dart
//
// Préoccupations « en attente » : rédigées, gardées sur l'appareil (texte,
// image, audio, Vocapic), envoyées quand l'utilisateur le décide.
// Chiffrées sur mobile comme le reste du contenu hors ligne ; propres à
// chaque compte (plusieurs comptes peuvent partager un appareil).

import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';

import 'package:yeki/core/network/api_exception.dart';
import 'package:yeki/core/router/auth_state.dart';
import 'package:yeki/models/vocapic_models.dart';
import 'package:yeki/repositories/auth_repository.dart';
import 'package:yeki/repositories/forum_repository.dart';
import 'package:yeki/services/offline_encryption_service.dart';

/// Ce à quoi se rapporte une préoccupation.
class ContextePreoccupation {
  const ContextePreoccupation({
    this.source = 'libre',
    this.leconId,
    this.leconTitre,
    this.coursId,
    this.coursTitre,
    this.exerciceId,
    this.exerciceTitre,
    this.devoirId,
    this.devoirTitre,
  });

  final String source;
  final int? leconId;
  final String? leconTitre;
  final int? coursId;
  final String? coursTitre;
  final int? exerciceId;
  final String? exerciceTitre;
  final int? devoirId;
  final String? devoirTitre;

  String get titreSource => switch (source) {
    'lecon' => leconTitre ?? '',
    'exercice' => exerciceTitre ?? '',
    'devoir' => devoirTitre ?? '',
    _ => '',
  };

  ContextePreoccupation avecSource(String source) => ContextePreoccupation(
    source: source,
    leconId: leconId,
    leconTitre: leconTitre,
    coursId: coursId,
    coursTitre: coursTitre,
    exerciceId: exerciceId,
    exerciceTitre: exerciceTitre,
    devoirId: devoirId,
    devoirTitre: devoirTitre,
  );

  Map<String, dynamic> versMap() => {
    'source': source,
    'lecon_id': leconId,
    'lecon_titre': leconTitre,
    'cours_id': coursId,
    'cours_titre': coursTitre,
    'exercice_id': exerciceId,
    'exercice_titre': exerciceTitre,
    'devoir_id': devoirId,
    'devoir_titre': devoirTitre,
  };

  static ContextePreoccupation depuisMap(Map map) => ContextePreoccupation(
    source: map['source'] as String? ?? 'libre',
    leconId: map['lecon_id'] as int?,
    leconTitre: map['lecon_titre'] as String?,
    coursId: map['cours_id'] as int?,
    coursTitre: map['cours_titre'] as String?,
    exerciceId: map['exercice_id'] as int?,
    exerciceTitre: map['exercice_titre'] as String?,
    devoirId: map['devoir_id'] as int?,
    devoirTitre: map['devoir_titre'] as String?,
  );
}

@immutable
class BrouillonPreoccupation {
  const BrouillonPreoccupation({
    required this.id,
    required this.contexte,
    required this.texte,
    this.image,
    this.audio,
    this.audioNom,
    this.vocapic = const [],
  });

  /// Horodatage de création, qui sert aussi d'ordre d'affichage.
  final int id;
  final ContextePreoccupation contexte;
  final String texte;
  final Uint8List? image;
  final Uint8List? audio;
  final String? audioNom;
  final List<SequenceVocapic> vocapic;

  Map<String, dynamic> versMap() => {
    'id': id,
    'contexte': contexte.versMap(),
    'texte': texte,
    'image': image,
    'audio': audio,
    'audio_nom': audioNom,
    'vocapic': [for (final s in vocapic) s.versMap()],
  };

  static BrouillonPreoccupation depuisMap(Map map) => BrouillonPreoccupation(
    id: map['id'] as int,
    contexte: ContextePreoccupation.depuisMap(map['contexte'] as Map),
    texte: map['texte'] as String? ?? '',
    image: map['image'] as Uint8List?,
    audio: map['audio'] as Uint8List?,
    audioNom: map['audio_nom'] as String?,
    vocapic: [
      for (final s in (map['vocapic'] as List? ?? const [])) SequenceVocapic.depuisMap(s as Map),
    ],
  );
}

class BrouillonsPreoccupationService {
  BrouillonsPreoccupationService._();

  static const _nomBox = 'yeki_brouillons_preoccupation';
  static Future<LazyBox<dynamic>>? _ouverture;

  /// Change à chaque ajout ou suppression : les listes affichées se rechargent.
  static final ValueNotifier<int> version = ValueNotifier(0);

  static (String, int)? _compte;

  static Future<LazyBox<dynamic>> _box() async {
    try {
      return await (_ouverture ??= () async {
        // Sur mobile, Hive est initialisé au démarrage par `OfflineService`.
        final chiffre = kIsWeb ? null : await OfflineEncryptionService.hiveCipher();
        return Hive.openLazyBox<dynamic>(_nomBox, encryptionCipher: chiffre);
      }());
    } catch (_) {
      _ouverture = null; // nouvel essai à la prochaine demande
      rethrow;
    }
  }

  static Future<String> _prefixe() async {
    final jeton = authState.value.token ?? '';
    final connu = _compte;
    if (connu != null && connu.$1 == jeton) return '${connu.$2}:';
    final id = (await AuthRepository().getCurrentUser()).id;
    _compte = (jeton, id);
    return '$id:';
  }

  /// Brouillons du compte connecté, du plus récent au plus ancien. Avec
  /// [coursId] : ceux de ce cours, et ceux sans cours connu.
  static Future<List<BrouillonPreoccupation>> lister({int? coursId}) async {
    final box = await _box();
    final prefixe = await _prefixe();
    final resultat = <BrouillonPreoccupation>[];
    for (final cle in box.keys.whereType<String>().where((c) => c.startsWith(prefixe)).toList()) {
      try {
        final brouillon = BrouillonPreoccupation.depuisMap(await box.get(cle) as Map);
        final cours = brouillon.contexte.coursId;
        if (coursId == null || cours == null || cours == coursId) resultat.add(brouillon);
      } catch (e) {
        debugPrint('Brouillon illisible ($cle) : $e');
      }
    }
    return resultat..sort((a, b) => b.id.compareTo(a.id));
  }

  static Future<void> enregistrer(BrouillonPreoccupation brouillon) async {
    final prefixe = await _prefixe();
    await (await _box()).put('$prefixe${brouillon.id}', brouillon.versMap());
    version.value++;
  }

  static Future<void> supprimer(int id) async {
    final prefixe = await _prefixe();
    await (await _box()).delete('$prefixe$id');
    version.value++;
  }

  /// Envoie au forum puis retire le brouillon. Renvoie la question créée, ou
  /// `null` si, faute de réseau, l'envoi est confié à la file hors ligne.
  /// En cas d'échec, le brouillon est conservé et l'erreur remonte.
  static Future<Map<String, dynamic>?> envoyer(BrouillonPreoccupation b) async {
    Map<String, dynamic>? question;
    try {
      final c = b.contexte;
      question = await ForumRepository().creerQuestion(
        contenu: b.texte.isEmpty ? kMessageAvecMedia : b.texte,
        source: c.source,
        leconId: c.leconId,
        leconTitre: c.leconTitre,
        coursId: c.coursId,
        coursTitre: c.coursTitre,
        exerciceId: c.exerciceId,
        exerciceTitre: c.exerciceTitre,
        devoirId: c.devoirId,
        devoirTitre: c.devoirTitre,
        imageBytes: b.image,
        audioBytes: b.audio,
        audioNom: b.audioNom,
        vocapic: b.vocapic,
      );
    } on ApiException catch (e) {
      if (!e.isEnAttente) rethrow;
    }
    try {
      await supprimer(b.id);
    } catch (e) {
      // Question bien envoyée : ne pas signaler un échec d'envoi.
      debugPrint('Suppression du brouillon ${b.id} : $e');
    }
    return question;
  }
}
