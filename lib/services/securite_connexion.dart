// lib/services/securite_connexion.dart
//
// « Se souvenir de moi » et connexion par empreinte digitale / Face ID.
//
// - La session reste TOUJOURS ouverte quand l'application est fermée ou
//   balayée : seule la déconnexion (ou un mot de passe changé) la ferme.
// - Se souvenir de moi (coché par défaut) : l'identifiant est prérempli à
//   la prochaine connexion. Décoché : il n'est pas gardé sur l'appareil.
// - Biométrie (Paramètres) : l'identifiant et le mot de passe sont gardés
//   dans le stockage chiffré du téléphone (Keystore / Keychain) et ne sont
//   relus qu'après une empreinte ou un visage reconnus. L'application
//   demande aussi l'empreinte à son ouverture quand une session est ouverte.
//   Indisponible sur la version web.

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SecuriteConnexion {
  SecuriteConnexion._();

  static const _kSeSouvenir = 'se_souvenir_de_moi';
  static const _kIdentifiant = 'dernier_identifiant';
  static const kSessionTemporaire = 'session_temporaire';
  static const _kBiometrie = 'biometry_enabled';
  static const _kBioIdentifiant = 'bio_identifiant';
  static const _kBioMotDePasse = 'bio_mot_de_passe';

  static const _stockage = FlutterSecureStorage();
  static final _auth = LocalAuthentication();

  // ── Se souvenir de moi ────────────────────────────────────────────────

  static Future<bool> seSouvenir() async {
    try {
      return (await SharedPreferences.getInstance()).getBool(_kSeSouvenir) ?? true;
    } catch (_) {
      return true;
    }
  }

  static Future<String?> dernierIdentifiant() async {
    try {
      return (await SharedPreferences.getInstance()).getString(_kIdentifiant);
    } catch (_) {
      return null;
    }
  }

  /// Après une connexion réussie avec mot de passe.
  static Future<void> apresConnexion({
    required String identifiant,
    required String motDePasse,
    required bool seSouvenir,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_kSeSouvenir, seSouvenir);
      // Ancien réglage « session fermée à la sortie de l'application »,
      // abandonné : retiré des appareils qui l'avaient.
      await prefs.remove(kSessionTemporaire);
      if (seSouvenir) {
        await prefs.setString(_kIdentifiant, identifiant);
      } else {
        await prefs.remove(_kIdentifiant);
      }
    } catch (_) {}
    // Biométrie active : identifiants à jour (nouveau mot de passe, autre compte).
    if (await biometrieActivee()) {
      await enregistrerIdentifiants(identifiant, motDePasse);
    }
  }

  // ── Biométrie ─────────────────────────────────────────────────────────

  /// Capteur présent et au moins une empreinte / un visage enregistré.
  static Future<bool> biometrieDisponible() async {
    if (kIsWeb) return false;
    try {
      if (!await _auth.isDeviceSupported()) return false;
      if (!await _auth.canCheckBiometrics) return false;
      return (await _auth.getAvailableBiometrics()).isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> biometrieActivee() async {
    if (kIsWeb) return false;
    try {
      return (await SharedPreferences.getInstance()).getBool(_kBiometrie) ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Demande l'empreinte (ou le visage). Vrai si reconnue.
  static Future<bool> authentifier(String raison) async {
    if (kIsWeb) return false;
    try {
      return await _auth.authenticate(
        localizedReason: raison,
        options: const AuthenticationOptions(biometricOnly: true, stickyAuth: true),
      );
    } catch (_) {
      return false;
    }
  }

  static Future<void> activerBiometrie(String identifiant, String motDePasse) async {
    await enregistrerIdentifiants(identifiant, motDePasse);
    try {
      await (await SharedPreferences.getInstance()).setBool(_kBiometrie, true);
    } catch (_) {}
  }

  static Future<void> desactiverBiometrie() async {
    await effacerIdentifiants();
    try {
      await (await SharedPreferences.getInstance()).setBool(_kBiometrie, false);
    } catch (_) {}
  }

  static Future<void> enregistrerIdentifiants(String identifiant, String motDePasse) async {
    try {
      await _stockage.write(key: _kBioIdentifiant, value: identifiant);
      await _stockage.write(key: _kBioMotDePasse, value: motDePasse);
    } catch (_) {}
  }

  static Future<void> effacerIdentifiants() async {
    try {
      await _stockage.delete(key: _kBioIdentifiant);
      await _stockage.delete(key: _kBioMotDePasse);
    } catch (_) {}
  }

  /// Identifiants gardés pour la connexion par empreinte (`null` si aucun).
  /// À n'appeler qu'après [authentifier].
  static Future<(String, String)?> identifiants() async {
    if (!await biometrieActivee()) return null;
    try {
      final identifiant = await _stockage.read(key: _kBioIdentifiant);
      final motDePasse = await _stockage.read(key: _kBioMotDePasse);
      if (identifiant == null || identifiant.isEmpty || motDePasse == null || motDePasse.isEmpty) return null;
      return (identifiant, motDePasse);
    } catch (_) {
      return null;
    }
  }

  /// Des identifiants sont gardés (sans les lire).
  static Future<bool> connexionBiometriquePossible() async {
    if (!await biometrieActivee()) return false;
    try {
      return await _stockage.containsKey(key: _kBioIdentifiant);
    } catch (_) {
      return false;
    }
  }
}
