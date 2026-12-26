// lib/services/cache_api_service.dart
//
// Cache hors ligne des réponses du serveur (mobile), « comme WhatsApp » :
// chaque réponse GET reçue est gardée sur le téléphone ; sans réseau,
// `HorsLigneInterceptor` la ressert telle quelle. Tous les écrans (cours,
// leçons, profil, tableaux de bord…) restent donc consultables hors ligne
// avec les dernières données reçues, sans code spécifique par écran.
//
// Chiffré (même clé que les autres données hors ligne, P12.3), vidé à la
// déconnexion, limité en nombre d'entrées (les plus anciennes partent
// d'abord). Un fichier par réponse, encodage et chiffrement hors du fil
// d'affichage (`StockageChiffre`) : avant, une base Hive chiffrée était
// entièrement déchiffrée au démarrage et chaque réponse était chiffrée
// pendant que l'écran se dessinait — principale cause de lenteur sur Android.

import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;
import 'package:hive/hive.dart';

import 'package:yeki/services/stockage_chiffre.dart';

class CacheApiService {
  CacheApiService._();

  static final _stockage = StockageChiffre('yeki_cache_api', entreesMax: 800);

  /// Ancienne base Hive (supprimée au premier lancement de cette version).
  static const _ancienneBox = 'yeki_cache_api';

  /// À appeler au démarrage (immédiat : rien n'est lu).
  static Future<void> init() async {
    if (kIsWeb || _stockage.pret) return;
    try {
      await _stockage.init();
    } catch (e) {
      debugPrint('CacheApiService.init : $e');
    }
    unawaited(Hive.deleteBoxFromDisk(_ancienneBox).then((_) {}, onError: (_) {}));
  }

  static String cle(String chemin, Map<String, dynamic> query) {
    if (query.isEmpty) return chemin;
    final cles = query.keys.toList()..sort();
    return '$chemin?${cles.map((k) => '$k=${query[k]}').join('&')}';
  }

  static Future<void> enregistrer(String cle, dynamic donnees) async {
    if (!(donnees is Map || donnees is List)) return;
    await _stockage.ecrireJson(cle, donnees);
  }

  /// Dernière réponse connue pour [cle], ou `null`.
  static Future<dynamic> lire(String cle) => _stockage.lireJson(cle);

  static Future<void> vider() => _stockage.vider();
}
