// lib/services/media_perso_service.dart
//
// Petits médias personnels gardés sur le téléphone : photos de profil,
// photos et audios envoyés dans le forum, PicVoice, images et audios
// échangés avec Yéki IA.
//
// - Téléchargés une seule fois, automatiquement, puis resservis depuis
//   l'appareil : moins de connexions, affichage immédiat, et toujours
//   visibles hors connexion.
// - Chiffrés, dans l'espace privé de l'application : ils n'apparaissent pas
//   dans les fichiers de l'utilisateur, contrairement aux téléchargements
//   volontaires (leçons, supports PDF).
// - Un fichier par média (`StockageChiffre`), chiffré et déchiffré hors du
//   fil d'affichage. Avant, une base Hive chiffrée de jusqu'à 200 Mo était
//   parcourue au démarrage, et chaque photo affichée était déchiffrée
//   pendant que l'écran se dessinait (saccades au défilement sur Android).
// - Un média tout juste téléchargé s'affiche aussitôt ; sa copie chiffrée
//   est écrite ensuite, en arrière-plan.
// - Effacés à la déconnexion (données du compte).
//
// Sur le web, rien n'est gardé : le navigateur a son propre cache.

import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';

import 'package:yeki/core/network/api_client.dart';
import 'package:yeki/services/stockage_chiffre.dart';

class MediaPersoService {
  MediaPersoService._();

  /// Au-delà, ce n'est plus un « petit » média : jamais gardé ici.
  static const int tailleMaxFichier = 6 * 1024 * 1024;

  /// Place totale réservée ; les plus anciens partent en premier.
  static const int tailleMaxTotale = 200 * 1024 * 1024;

  static final _stockage = StockageChiffre('yeki_media_perso', octetsMax: tailleMaxTotale);

  static final Map<String, Future<Uint8List>> _enCours = {};
  static final List<String> _file = [];
  static final Set<String> _revalidees = {};
  static bool _prechargementActif = false;

  static bool get disponible => _stockage.pret;

  /// À appeler au démarrage (mobile), après l'initialisation de Hive —
  /// immédiat. Supprime aussi les anciennes bases Hive de médias.
  static Future<void> init() async {
    if (kIsWeb || _stockage.pret) return;
    try {
      await _stockage.init();
    } catch (e) {
      debugPrint('MediaPersoService.init : $e');
    }
    for (final ancienne in const ['yeki_media_perso', 'yeki_media_perso_index', 'yeki_images']) {
      unawaited(Hive.deleteBoxFromDisk(ancienne).then((_) {}, onError: (_) {}));
    }
  }

  /// Octets du média : la copie de l'appareil si elle existe, sinon
  /// téléchargés puis gardés.
  static Future<Uint8List> octets(String url) async {
    final garde = await _stockage.lireOctets(url);
    if (garde != null && garde.isNotEmpty) {
      // Photo de profil : le stockage peut remplacer le fichier sous la
      // même adresse. La copie est servie tout de suite et rafraîchie
      // discrètement une fois par lancement.
      if (url.contains('/avatars/') && _revalidees.add(url)) {
        unawaited(_telecharger(url).then<void>((_) {}, onError: (_) {}));
      }
      return garde;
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
    if (_stockage.pret && donnees.isNotEmpty && donnees.length <= tailleMaxFichier) {
      // Pas d'attente : l'image s'affiche pendant que sa copie s'écrit.
      unawaited(_stockage.ecrireOctets(url, donnees));
    }
    return donnees;
  }

  /// Télécharge en arrière-plan, un par un, les médias pas encore gardés.
  /// Sans effet sur le web ou pour ceux déjà présents.
  static void precharger(Iterable<String?> urls) {
    if (!_stockage.pret) return;
    for (final url in urls) {
      if (url == null || url.isEmpty || _file.contains(url) || _stockage.contient(url)) continue;
      _file.add(url);
    }
    if (!_prechargementActif) unawaited(_viderFile());
  }

  static Future<void> _viderFile() async {
    _prechargementActif = true;
    try {
      while (_file.isNotEmpty) {
        final url = _file.removeAt(0);
        if (_stockage.contient(url)) continue;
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
    await _stockage.vider();
  }
}
