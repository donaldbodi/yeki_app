// lib/models/vocapic_models.dart
//
// Vocapic : images commentées à la voix, jointes à une question ou une
// réponse du forum. Chaque image n'est affichée que pendant son commentaire.

import 'dart:typed_data';

class SequenceVocapic {
  /// Séquence enregistrée sur l'appareil, pas encore envoyée.
  const SequenceVocapic.locale({
    required Uint8List this.image,
    required Uint8List this.audio,
    required this.extension,
    required this.dureeMs,
  }) : imageUrl = null,
       audioUrl = null;

  /// Séquence reçue du serveur.
  const SequenceVocapic.distante({
    required String this.imageUrl,
    required String this.audioUrl,
    required this.dureeMs,
  }) : image = null,
       audio = null,
       extension = '';

  final Uint8List? image;
  final Uint8List? audio;
  final String? imageUrl;
  final String? audioUrl;

  /// Format de [audio], sans point (`m4a` ou `webm`).
  final String extension;
  final int dureeMs;

  /// Type MIME du son, requis par certains lecteurs (navigateurs, iOS).
  String get typeAudio {
    final source = audioUrl == null ? '.$extension' : Uri.parse(audioUrl!).path.toLowerCase();
    if (source.endsWith('.webm')) return 'audio/webm';
    if (source.endsWith('.ogg') || source.endsWith('.opus')) return 'audio/ogg';
    if (source.endsWith('.wav')) return 'audio/wav';
    if (source.endsWith('.mp3')) return 'audio/mpeg';
    if (source.endsWith('.aac')) return 'audio/aac';
    return 'audio/mp4';
  }

  /// Séquences du champ `vocapic` renvoyé par l'API du forum.
  static List<SequenceVocapic> listeDepuisJson(dynamic json) => [
    for (final s in (json as List? ?? const []).whereType<Map>())
      if (s['image_url'] is String && s['audio_url'] is String)
        SequenceVocapic.distante(
          imageUrl: s['image_url'] as String,
          audioUrl: s['audio_url'] as String,
          dureeMs: (s['duree_ms'] as num?)?.toInt() ?? 0,
        ),
  ];

  /// Stockage local (brouillons) — séquences locales uniquement.
  Map<String, dynamic> versMap() => {
    'image': image,
    'audio': audio,
    'extension': extension,
    'duree_ms': dureeMs,
  };

  static SequenceVocapic depuisMap(Map map) => SequenceVocapic.locale(
    image: map['image'] as Uint8List,
    audio: map['audio'] as Uint8List,
    extension: map['extension'] as String,
    dureeMs: map['duree_ms'] as int,
  );
}

/// « 3 images · 0:42 »
String resumeVocapic(List<SequenceVocapic> sequences) {
  final total = sequences.fold<int>(0, (somme, s) => somme + s.dureeMs);
  return '${sequences.length} image${sequences.length > 1 ? 's' : ''} · ${formaterDureeVocapic(total)}';
}

String formaterDureeVocapic(int ms) {
  final secondes = (ms / 1000).round();
  return '${secondes ~/ 60}:${(secondes % 60).toString().padLeft(2, '0')}';
}
