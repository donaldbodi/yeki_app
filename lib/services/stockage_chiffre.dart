// lib/services/stockage_chiffre.dart
//
// Stockage chiffré sur le téléphone, sans bloquer l'affichage (mobile).
//
// Pourquoi (lenteur de la version Android) : les réponses du serveur et les
// photos étaient gardées dans des bases Hive chiffrées. Hive chiffre et
// déchiffre sur le fil qui dessine l'écran, et une base normale est
// entièrement lue ET déchiffrée à son ouverture, avant le premier écran.
// Plus l'application servait, plus elle démarrait lentement, et chaque
// réponse ou photo coûtait des images perdues pendant le défilement.
//
// Ici : un fichier par entrée, dans l'espace privé de l'application,
// chiffré en AES-256-GCM (même clé que le reste du contenu hors ligne,
// `OfflineEncryptionService`). Le chiffrement et le déchiffrement des
// contenus de plus de quelques Ko se font dans un isolat séparé
// (`compute`) : l'écran reste fluide. Rien n'est chargé au démarrage.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:encrypt/encrypt.dart' as encrypt;
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'package:yeki/services/offline_encryption_service.dart';

/// Empreinte stable d'une chaîne (deux FNV-1a 32 bits) : nom de fichier
/// court et sans caractère spécial.
String empreinteStable(String texte) {
  final octets = utf8.encode(texte);
  String fnv(int base) {
    var h = base;
    for (final o in octets) {
      h = ((h ^ o) * 16777619) & 0xFFFFFFFF;
    }
    return h.toRadixString(16).padLeft(8, '0');
  }

  return '${fnv(0x811c9dc5)}${fnv(0x050c5d1f)}';
}

/// En dessous, le travail est plus court que le lancement d'un isolat.
const int _seuilIsolat = 16 * 1024;

Uint8List _chiffrer((Uint8List, Uint8List) m) =>
    OfflineEncryptionService.encryptBytesWithKey(m.$2, encrypt.Key(m.$1));

Uint8List _dechiffrer((Uint8List, Uint8List) m) =>
    OfflineEncryptionService.decryptBytesWithKey(m.$2, encrypt.Key(m.$1));

Uint8List _encoderEtChiffrer((Uint8List, Object?) m) => OfflineEncryptionService.encryptBytesWithKey(
    Uint8List.fromList(utf8.encode(jsonEncode(m.$2))), encrypt.Key(m.$1));

Object? _dechiffrerEtDecoder((Uint8List, Uint8List) m) =>
    jsonDecode(utf8.decode(OfflineEncryptionService.decryptBytesWithKey(m.$2, encrypt.Key(m.$1))));

class StockageChiffre {
  StockageChiffre(this.nomDossier, {this.entreesMax, this.octetsMax});

  final String nomDossier;

  /// Limites : au-delà, les entrées les plus anciennes partent d'abord.
  final int? entreesMax;
  final int? octetsMax;

  Directory? _dossier;
  final Set<String> _presents = {};
  int _ecrituresDepuisElagage = 0;
  bool _elagageEnCours = false;

  bool get pret => _dossier != null;

  /// Prépare le dossier — immédiat. La liste des entrées présentes se
  /// construit ensuite en arrière-plan.
  Future<void> init() async {
    if (kIsWeb || _dossier != null) return;
    final base = await getApplicationSupportDirectory();
    final dossier = Directory('${base.path}/$nomDossier');
    await dossier.create(recursive: true);
    _dossier = dossier;
    unawaited(_listerPuisElaguer());
  }

  File _fichier(String cle) => File('${_dossier!.path}/${empreinteStable(cle)}');

  /// Vrai si l'entrée est connue (liste construite en arrière-plan : peut
  /// répondre `false` juste après le démarrage).
  bool contient(String cle) => _presents.contains(empreinteStable(cle));

  Future<Uint8List?> lireOctets(String cle) async {
    final paquet = await _lirePaquet(cle);
    if (paquet == null) return null;
    try {
      final k = await _cle();
      return paquet.length < _seuilIsolat ? _dechiffrer((k, paquet)) : await compute(_dechiffrer, (k, paquet));
    } catch (e) {
      await _supprimer(cle); // fichier abîmé ou clé changée : à retélécharger
      return null;
    }
  }

  Future<void> ecrireOctets(String cle, Uint8List clair) async {
    if (_dossier == null) return;
    try {
      final k = await _cle();
      final paquet = clair.length < _seuilIsolat ? _chiffrer((k, clair)) : await compute(_chiffrer, (k, clair));
      await _ecrirePaquet(cle, paquet);
    } catch (e) {
      debugPrint('StockageChiffre($nomDossier).ecrireOctets : $e');
    }
  }

  /// Donnée JSON (Map/List) : encodage + chiffrement hors du fil d'affichage.
  Future<void> ecrireJson(String cle, Object? donnees) async {
    if (_dossier == null) return;
    try {
      final k = await _cle();
      final paquet = await compute(_encoderEtChiffrer, (k, donnees));
      await _ecrirePaquet(cle, paquet);
    } catch (e) {
      debugPrint('StockageChiffre($nomDossier).ecrireJson : $e');
    }
  }

  Future<Object?> lireJson(String cle) async {
    final paquet = await _lirePaquet(cle);
    if (paquet == null) return null;
    try {
      return await compute(_dechiffrerEtDecoder, (await _cle(), paquet));
    } catch (e) {
      await _supprimer(cle);
      return null;
    }
  }

  /// Efface tout (déconnexion).
  Future<void> vider() async {
    final dossier = _dossier;
    _presents.clear();
    if (dossier == null) return;
    try {
      await for (final f in dossier.list()) {
        try {
          await f.delete();
        } catch (_) {}
      }
    } catch (e) {
      debugPrint('StockageChiffre($nomDossier).vider : $e');
    }
  }

  // ── Interne ────────────────────────────────────────────────────────────

  /// Clé gardée en mémoire par `OfflineEncryptionService`.
  static Future<Uint8List> _cle() => OfflineEncryptionService.getOrCreateKey().then((k) => k.bytes);

  Future<Uint8List?> _lirePaquet(String cle) async {
    if (_dossier == null) return null;
    final f = _fichier(cle);
    try {
      if (!await f.exists()) return null;
      return await f.readAsBytes();
    } catch (_) {
      return null;
    }
  }

  Future<void> _ecrirePaquet(String cle, Uint8List paquet) async {
    final f = _fichier(cle);
    // Écriture atomique : jamais de fichier à moitié écrit relu plus tard.
    final temp = File('${f.path}.tmp');
    await temp.writeAsBytes(paquet, flush: false);
    await temp.rename(f.path);
    _presents.add(empreinteStable(cle));
    if (++_ecrituresDepuisElagage >= 40) unawaited(_elaguer());
  }

  Future<void> _supprimer(String cle) async {
    _presents.remove(empreinteStable(cle));
    try {
      await _fichier(cle).delete();
    } catch (_) {}
  }

  Future<void> _listerPuisElaguer() async {
    final dossier = _dossier;
    if (dossier == null) return;
    try {
      await for (final f in dossier.list()) {
        final nom = f.uri.pathSegments.last;
        if (nom.endsWith('.tmp')) {
          unawaited(f.delete().then((_) {}, onError: (_) {}));
        } else {
          _presents.add(nom);
        }
      }
    } catch (_) {}
    await _elaguer();
  }

  /// Retire les entrées les plus anciennes au-delà des limites — d'après la
  /// date et la taille des fichiers, sans rien lire ni déchiffrer.
  Future<void> _elaguer() async {
    final dossier = _dossier;
    if (dossier == null || _elagageEnCours || (entreesMax == null && octetsMax == null)) return;
    _elagageEnCours = true;
    _ecrituresDepuisElagage = 0;
    try {
      final entrees = <(File, DateTime, int)>[];
      var total = 0;
      await for (final f in dossier.list()) {
        if (f is! File || f.path.endsWith('.tmp')) continue;
        final s = await f.stat();
        entrees.add((f, s.modified, s.size));
        total += s.size;
      }
      final tropDEntrees = entreesMax != null && entrees.length > entreesMax!;
      final tropLourd = octetsMax != null && total > octetsMax!;
      if (!tropDEntrees && !tropLourd) return;
      entrees.sort((a, b) => a.$2.compareTo(b.$2));
      var nombre = entrees.length;
      for (final (f, _, taille) in entrees) {
        final assezPeu = entreesMax == null || nombre <= (entreesMax! * 0.85).floor();
        final assezLeger = octetsMax == null || total <= (octetsMax! * 0.8).floor();
        if (assezPeu && assezLeger) break;
        try {
          await f.delete();
          _presents.remove(f.uri.pathSegments.last);
          nombre--;
          total -= taille;
        } catch (_) {}
      }
    } catch (e) {
      debugPrint('StockageChiffre($nomDossier)._elaguer : $e');
    } finally {
      _elagageEnCours = false;
    }
  }
}
