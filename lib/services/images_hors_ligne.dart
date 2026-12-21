// lib/services/images_hors_ligne.dart
//
// Photos personnelles (profil, photos du forum, Vocapic, Yéki IA)
// disponibles hors ligne sur mobile : téléchargées une seule fois puis
// resservies depuis l'appareil (voir `MediaPersoService`).
// `Image.network`/`NetworkImage` ne gardent les images qu'en mémoire.
//
// Usage : `imageReseau(url)` à la place de `NetworkImage(url)`. Sur le web,
// c'est simplement `NetworkImage` (le navigateur a son propre cache).

import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import 'package:yeki/services/media_perso_service.dart';

ImageProvider imageReseau(String url) => kIsWeb ? NetworkImage(url) : ImageHorsLigne(url);

/// Photo de profil : décodée en petit. Un cliché de téléphone fait 4000 px de
/// large ; le garder entier pour une vignette occupait des dizaines de Mo.
ImageProvider avatarReseau(String url) =>
    ResizeImage(imageReseau(url), width: 320, height: 320, policy: ResizeImagePolicy.fit);

class ImagesHorsLigne {
  ImagesHorsLigne._();

  /// À appeler au démarrage, après `OfflineService.init()` (qui initialise Hive).
  static Future<void> init() => MediaPersoService.init();
}

/// `ImageProvider` qui passe par [MediaPersoService].
@immutable
class ImageHorsLigne extends ImageProvider<ImageHorsLigne> {
  const ImageHorsLigne(this.url);

  final String url;

  @override
  Future<ImageHorsLigne> obtainKey(ImageConfiguration configuration) => SynchronousFuture<ImageHorsLigne>(this);

  @override
  ImageStreamCompleter loadImage(ImageHorsLigne key, ImageDecoderCallback decode) {
    return MultiFrameImageStreamCompleter(codec: _charger(decode), scale: 1.0, debugLabel: url);
  }

  Future<ui.Codec> _charger(ImageDecoderCallback decode) async {
    final octets = await MediaPersoService.octets(url);
    final buffer = await ui.ImmutableBuffer.fromUint8List(octets);
    return decode(buffer);
  }

  @override
  bool operator ==(Object other) => other is ImageHorsLigne && other.url == url;

  @override
  int get hashCode => url.hashCode;
}
