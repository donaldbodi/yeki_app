// lib/services/media_perso_service.dart
//
// Petits médias personnels gardés sur le téléphone : photos de profil,
// photos et audios envoyés dans le forum, PicVoice, images et audios
// échangés avec Yéki IA.
//
// - Téléchargés une seule fois, automatiquement, puis resservis depuis
//   l'appareil : moins de connexions, affichage immédiat, et toujours
//   visibles hors connexion.
// - Rangés dans une base chiffrée, dans l'espace privé de l'application :
//   ils n'apparaissent pas dans les fichiers de l'utilisateur, contrairement
//   aux téléchargements volontaires (leçons, supports PDF).
// - Base « paresseuse » (`LazyBox`) : seul l'index est en mémoire, chaque
//   média est lu sur le disque à la demande.
// - Effacés à la déconnexion (données du compte).
//
// Sur le web, rien n'est gardé : le navigateur a son propre cache.

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';

import 'package:yeki/core/network/api_client.dart';
import 'package:yeki/services/offline_encryption_service.dart';

class MediaPersoService {
  MediaPersoService._();

  /// Au-delà, ce n'est plus un « petit » média : jamais gardé ici.
  static const int tailleMaxFichier = 6 * 1024 * 1024;

  /// Place totale réservée ; les plus anciens partent en premier.
  static const int tailleMaxTotale = 200 * 1024 * 1024;

  static const _nomMedias = 'yeki_media_perso';
  static const _nomIndex = 'yeki_media_perso_index';

  static LazyBox<Uint8List>? _medias;

  /// Clé → « date ISO|taille », pour l'élagage.
  static Box<String>? _index;

  static final Map<String, Future<Uint8List>> _enCours = {};
  static final List<String> _file = [];
  static final Set<String> _revalidees = {};
  static bool _prechargementActif = false;

  static bool get disponible => _medias != null;

  /// À appeler au démarrage (mobile), après l'initialisation de Hive.
  /// Supprime aussi l'ancien cache d'images, chargé entièrement en mémoire.
  static Future<void> init() async {
    if (kIsWeb || _medias != null) return;
    try {
      final chiffre = await OfflineEncryptionService.hiveCipher();
      _medias = await Hive.openLazyBox<Uint8List>(_nomMedias, encryptionCipher: chiffre);
      _index = await Hive.openBox<String>(_nomIndex, encryptionCipher: chiffre);
      unawaited(_elaguer());
    } catch (e) {
      debugPrint('MediaPersoService.init : $e');
      try {
        await Hive.deleteBoxFromDisk(_nomMedias);
        await Hive.deleteBoxFromDisk(_nomIndex);
        final chiffre = await OfflineEncryptionService.hiveCipher();
        _medias = await Hive.openLazyBox<Uint8List>(_nomMedias, encryptionCipher: chiffre);
        _index = await Hive.openBox<String>(_nomIndex, encryptionCipher: chiffre);
      } catch (e2) {
        debugPrint('MediaPersoService.init (2e essai) : $e2');
        _medias = null;
        _index = null;
      }
    }
    try {
      await Hive.deleteBoxFromDisk('yeki_images');
    } catch (_) {}
  }

  /// Empreinte stable de l'adresse (deux FNV-1a 32 bits), utilisée comme
  /// clé : les clés Hive sont limitées à 255 caractères.
  static String _cle(String url) {
    final octets = utf8.encode(url);
    String fnv(int base) {
      var h = base;
      for (final o in octets) {
        h = ((h ^ o) * 16777619) & 0xFFFFFFFF;
      }
      return h.toRadixString(16).padLeft(8, '0');
    }

    return '${fnv(0x811c9dc5)}${fnv(0x050c5d1f)}';
  }

  static bool _garde(String url) => _medias?.containsKey(_cle(url)) ?? false;

  /// Octets du média : la copie de l'appareil si elle existe, sinon
  /// téléchargés puis gardés.
  static Future<Uint8List> octets(String url) async {
    final medias = _medias;
    final cle = _cle(url);
    if (medias != null && medias.containsKey(cle)) {
      final garde = await medias.get(cle);
      if (garde != null && garde.isNotEmpty) {
        // Photo de profil : le stockage peut remplacer le fichier sous la
        // même adresse. La copie est servie tout de suite et rafraîchie
        // discrètement une fois par lancement.
        if (url.contains('/avatars/') && _revalidees.add(url)) {
          unawaited(_telecharger(url).then<void>((_) {}, onError: (_) {}));
        }
        return garde;
      }
    }
    return _enCours[url] ??= _telecharger(url).whenComplete(() => _enCours.remove(url));
  }

  static Future<Uint8List> _telecharger(String url) async {
    final reponse = await ApiClient().downloadStream(url);
    final tampon = BytesBuilder(copy: false);
    await for (final morceau in reponse.data!.stream) {
      tampon.add(morceau);
    }
    final donnees = tampon.takeBytes();
    final medias = _medias;
    if (medias != null && donnees.isNotEmpty && donnees.length <= tailleMaxFichier) {
      try {
        final cle = _cle(url);
        await medias.put(cle, donnees);
        await _index?.put(cle, '${DateTime.now().toIso8601String()}|${donnees.length}');
      } catch (e) {
        debugPrint('MediaPersoService : copie non gardée ($e)');
      }
    }
    return donnees;
  }

  /// Télécharge en arrière-plan, un par un, les médias pas encore gardés.
  /// Sans effet sur le web ou pour ceux déjà présents.
  static void precharger(Iterable<String?> urls) {
    if (_medias == null) return;
    for (final url in urls) {
      if (url == null || url.isEmpty || _file.contains(url) || _garde(url)) continue;
      _file.add(url);
    }
    if (!_prechargementActif) unawaited(_viderFile());
  }

  static Future<void> _viderFile() async {
    _prechargementActif = true;
    try {
      while (_file.isNotEmpty) {
        final url = _file.removeAt(0);
        try {
          await octets(url).timeout(const Duration(seconds: 60));
        } catch (_) {
          // Réseau absent : le média sera repris à l'affichage.
        }
      }
    } finally {
      _prechargementActif = false;
    }
  }

  /// Efface tous les médias gardés (déconnexion).
  static Future<void> vider() async {
    _file.clear();
    _revalidees.clear();
    try {
      await _medias?.clear();
      await _index?.clear();
    } catch (e) {
      debugPrint('MediaPersoService.vider : $e');
    }
  }

  static Future<void> _elaguer() async {
    final medias = _medias;
    final index = _index;
    if (medias == null || index == null) return;
    try {
      final entrees = <(String, String, int)>[];
      var total = 0;
      for (final cle in index.keys.cast<String>()) {
        final parties = (index.get(cle) ?? '').split('|');
        final taille = parties.length == 2 ? int.tryParse(parties[1]) ?? 0 : 0;
        total += taille;
        entrees.add((cle, parties.first, taille));
      }
      if (total <= tailleMaxTotale) return;
      entrees.sort((a, b) => a.$2.compareTo(b.$2));
      for (final (cle, _, taille) in entrees) {
        if (total <= tailleMaxTotale * 0.8) break;
        await medias.delete(cle);
        await index.delete(cle);
        total -= taille;
      }
      await medias.compact();
    } catch (e) {
      debugPrint('MediaPersoService._elaguer : $e');
    }
  }
}
