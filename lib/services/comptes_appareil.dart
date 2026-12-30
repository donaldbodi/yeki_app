// lib/services/comptes_appareil.dart
//
// Comptes ajoutés sur cet appareil, comme dans WhatsApp : chaque compte
// connecté une fois est gardé (jeton dans le stockage chiffré du téléphone),
// on passe de l'un à l'autre en un geste, et on peut en retirer un de la
// liste. Les comptes liés côté serveur (même e-mail : un compte par niveau,
// profils enseignants) apparaissent aussi ; on peut les masquer de la liste.
//
// La liste (sans les jetons) est dans les préférences ; les jetons, dans
// `flutter_secure_storage` (Keystore / Keychain), avec repli sur les
// préférences là où le stockage chiffré est indisponible — même règle que
// le jeton de la session ouverte (`AuthStateNotifier`).

import 'dart:convert';

import 'package:dio/dio.dart' show Options;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:yeki/core/network/api_client.dart';
import 'package:yeki/core/network/api_endpoints.dart';
import 'package:yeki/core/network/api_exception.dart';

/// Un compte gardé sur l'appareil.
class CompteAppareil {
  const CompteAppareil({
    required this.id,
    required this.username,
    required this.nom,
    required this.role,
    this.niveau = '',
    this.avatarUrl,
  });

  final int id;
  final String username;
  final String nom;
  final String role;
  final String niveau;
  final String? avatarUrl;

  Map<String, dynamic> toJson() => {
        'id': id,
        'username': username,
        'nom': nom,
        'role': role,
        'niveau': niveau,
        'avatar_url': avatarUrl,
      };

  factory CompteAppareil.fromJson(Map<String, dynamic> json) => CompteAppareil(
        id: (json['id'] as num).toInt(),
        username: json['username']?.toString() ?? '',
        nom: json['nom']?.toString() ?? json['username']?.toString() ?? '',
        role: json['role']?.toString() ?? '',
        niveau: json['niveau']?.toString() ?? '',
        avatarUrl: (json['avatar_url'] as String?)?.isNotEmpty == true ? json['avatar_url'] as String : null,
      );
}

/// Réponse de `GET /auth/comptes/` lue avec un jeton donné.
class EtatComptes {
  const EtatComptes({required this.actuel, required this.lies});

  /// Le compte du jeton (`actuel: true`).
  final Map<String, dynamic> actuel;

  /// Les autres comptes liés (même e-mail), en attente compris.
  final List<Map<String, dynamic>> lies;
}

class ComptesAppareil {
  ComptesAppareil._();

  static const _kListe = 'comptes_appareil';
  static const _kMasques = 'comptes_lies_masques';
  static const _kJetonsRepli = 'comptes_appareil_jetons';
  static const _stockage = FlutterSecureStorage();
  static String _cleJeton(int id) => 'compte_jeton_$id';

  /// Marqueur posé sur les requêtes faites avec le jeton d'un AUTRE compte :
  /// un 401 ne doit pas fermer la session ouverte (même clé que
  /// `AuthStateNotifier.sansDeconnexionAuto`, recopiée pour éviter un
  /// import circulaire).
  static const _sansDeconnexionAuto = 'sans_deconnexion_auto';

  // ── Liste ─────────────────────────────────────────────────────────────

  static Future<List<CompteAppareil>> liste() async {
    try {
      final brut = (await SharedPreferences.getInstance()).getString(_kListe);
      if (brut == null || brut.isEmpty) return [];
      return [
        for (final e in jsonDecode(brut) as List)
          if (e is Map) CompteAppareil.fromJson(Map<String, dynamic>.from(e)),
      ];
    } catch (_) {
      return [];
    }
  }

  static Future<void> _ecrireListe(List<CompteAppareil> comptes) async {
    try {
      await (await SharedPreferences.getInstance())
          .setString(_kListe, jsonEncode([for (final c in comptes) c.toJson()]));
    } catch (_) {}
  }

  /// Ajoute ou met à jour [compte] (en tête de liste) avec son [jeton].
  static Future<void> memoriser(CompteAppareil compte, String jeton) async {
    final comptes = await liste();
    comptes.removeWhere((c) => c.id == compte.id);
    comptes.insert(0, compte);
    await _ecrireListe(comptes);
    await _ecrireJeton(compte.id, jeton);
    await demasquer(compte.id);
  }

  /// Retire [id] de la liste de l'appareil (le compte n'est pas supprimé).
  static Future<void> retirer(int id) async {
    final comptes = await liste();
    comptes.removeWhere((c) => c.id == id);
    await _ecrireListe(comptes);
    await _effacerJeton(id);
  }

  // ── Comptes liés masqués ──────────────────────────────────────────────

  static Future<Set<int>> masques() async {
    try {
      return {
        for (final s in (await SharedPreferences.getInstance()).getStringList(_kMasques) ?? const <String>[])
          if (int.tryParse(s) != null) int.parse(s),
      };
    } catch (_) {
      return {};
    }
  }

  static Future<void> masquer(int id) async {
    final ids = await masques();
    ids.add(id);
    try {
      await (await SharedPreferences.getInstance()).setStringList(_kMasques, [for (final i in ids) '$i']);
    } catch (_) {}
    await retirer(id);
  }

  static Future<void> demasquer(int id) async {
    final ids = await masques();
    if (!ids.remove(id)) return;
    try {
      await (await SharedPreferences.getInstance()).setStringList(_kMasques, [for (final i in ids) '$i']);
    } catch (_) {}
  }

  // ── Jetons ────────────────────────────────────────────────────────────

  static Future<String?> jeton(int id) async {
    try {
      final j = await _stockage.read(key: _cleJeton(id));
      if (j != null && j.isNotEmpty) return j;
    } catch (_) {}
    return (await _jetonsRepli())[id.toString()];
  }

  static Future<Map<String, String>> _jetonsRepli() async {
    try {
      final brut = (await SharedPreferences.getInstance()).getString(_kJetonsRepli);
      if (brut == null || brut.isEmpty) return {};
      return Map<String, String>.from(jsonDecode(brut) as Map);
    } catch (_) {
      return {};
    }
  }

  static Future<void> _ecrireJeton(int id, String jeton) async {
    try {
      await _stockage.write(key: _cleJeton(id), value: jeton);
      return;
    } catch (_) {}
    final repli = await _jetonsRepli();
    repli[id.toString()] = jeton;
    try {
      await (await SharedPreferences.getInstance()).setString(_kJetonsRepli, jsonEncode(repli));
    } catch (_) {}
  }

  static Future<void> _effacerJeton(int id) async {
    try {
      await _stockage.delete(key: _cleJeton(id));
    } catch (_) {}
    final repli = await _jetonsRepli();
    if (repli.remove(id.toString()) != null) {
      try {
        await (await SharedPreferences.getInstance()).setString(_kJetonsRepli, jsonEncode(repli));
      } catch (_) {}
    }
  }

  // ── Serveur ───────────────────────────────────────────────────────────

  /// Comptes vus avec [jeton] (sans toucher à la session ouverte). Lève
  /// [ApiException] (401 : jeton expiré, reconnexion nécessaire).
  static Future<EtatComptes> lireAvecJeton(String jeton) async {
    final data = await ApiClient.depuisReseau(
      () => ApiClient().get(
        AccountsEndpoints.authComptes,
        options: Options(
          headers: {'Authorization': 'Token $jeton'},
          extra: {_sansDeconnexionAuto: true},
        ),
      ),
    );
    final comptes = [
      for (final e in (Map<String, dynamic>.from(data as Map)['comptes'] as List? ?? const []))
        Map<String, dynamic>.from(e as Map),
    ];
    final actuel = comptes.firstWhere((c) => c['actuel'] == true, orElse: () => const {});
    return EtatComptes(actuel: actuel, lies: [for (final c in comptes) if (c['actuel'] != true) c]);
  }

  /// Après chaque connexion (mot de passe, empreinte, changement de compte) :
  /// garde le compte ouvert avec [jeton]. Jamais bloquant.
  static Future<void> memoriserSession(String jeton) async {
    try {
      final etat = await lireAvecJeton(jeton);
      final c = etat.actuel;
      if (c['id'] == null) return;
      await memoriser(
        CompteAppareil(
          id: (c['id'] as num).toInt(),
          username: c['username']?.toString() ?? '',
          nom: c['nom']?.toString() ?? c['username']?.toString() ?? '',
          role: c['role']?.toString() ?? '',
          niveau: c['niveau']?.toString() ?? '',
          avatarUrl: c['avatar_url'] as String?,
        ),
        jeton,
      );
    } catch (_) {}
  }

  /// Déconnexion : le jeton [jeton] est révoqué, son compte quitte la liste.
  static Future<void> oublierJeton(String jeton) async {
    for (final c in await liste()) {
      if (await ComptesAppareil.jeton(c.id) == jeton) await retirer(c.id);
    }
  }
}
