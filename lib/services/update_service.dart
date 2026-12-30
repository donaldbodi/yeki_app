// lib/services/update_service.dart
//
// Mise à jour intégrée de l'application Android, en arrière-plan.
//
// Déroulé : au démarrage, [UpdateService.verifierAuDemarrage] interroge le
// serveur (version obligatoire d'abord, puis simple mise à jour) sans rien
// afficher. Le nouvel APK se télécharge en silence (en Wi‑Fi ; sur données
// mobiles, un bandeau discret propose de le télécharger), son empreinte
// SHA-256 est vérifiée, puis un bandeau « Installer » apparaît — aucune
// fenêtre bloquante, aucune barre de progression. Le fichier prêt reste en
// cache : le bandeau revient au lancement suivant tant que la version n'est
// pas installée. Seule une mise à jour OBLIGATOIRE ouvre une fenêtre, et
// seulement une fois le fichier déjà téléchargé.
//
// Android ne permet pas d'installer un APK hors Play Store sans un geste de
// l'utilisateur : le dernier clic « Installer » reste donc nécessaire.

import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:crypto/crypto.dart' show sha256;
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb, debugPrint, visibleForTesting;
import 'package:flutter/material.dart' hide Text;
import 'package:yeki/core/i18n/texte.dart';
import 'package:open_file/open_file.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yeki/core/design/components/components.dart';
import 'package:yeki/core/design/tokens/tokens.dart';
import 'package:yeki/core/network/api_client.dart';
import 'package:yeki/core/router/app_router.dart' show appRouter, rootNavigatorKey;
import 'package:yeki/core/router/route_paths.dart';

/// Modèle d'information de mise à jour
class UpdateInfo {
  final int latestVersion;
  final int currentVersion;
  final String versionName;
  final String downloadUrl;
  final String changelog;
  final bool forceUpdate;
  final bool isUpdateAvailable;
  final int fileSize;
  final String releaseDate;
  final bool isNoUpdate;

  /// Empreinte SHA-256 (hex) du binaire, vérifiée avant installation —
  /// vide si le serveur ne l'a pas renseignée (installation non bloquée).
  final String checksumSha256;

  /// Canal de diffusion ('stable'/'beta'/'alpha') de cette version.
  final String canal;

  UpdateInfo({
    required this.latestVersion,
    required this.currentVersion,
    required this.versionName,
    required this.downloadUrl,
    required this.changelog,
    required this.forceUpdate,
    this.isUpdateAvailable = true,
    this.fileSize = 0,
    this.releaseDate = '',
    this.isNoUpdate = false,
    this.checksumSha256 = '',
    this.canal = 'stable',
  });

  factory UpdateInfo.noUpdate(int currentVersion) {
    return UpdateInfo(
      latestVersion: currentVersion,
      currentVersion: currentVersion,
      versionName: 'v1.0.0',
      downloadUrl: '',
      changelog: '',
      forceUpdate: false,
      isUpdateAvailable: false,
      isNoUpdate: true,
    );
  }

  factory UpdateInfo.fromJson(Map<String, dynamic> json, int currentVersion) {
    return UpdateInfo(
      latestVersion: json['version_code'] as int? ?? 1,
      currentVersion: currentVersion,
      versionName: json['version_name'] as String? ?? 'v1.0.0',
      downloadUrl: json['download_url'] as String? ?? '',
      changelog: json['changelog'] as String? ?? '',
      forceUpdate: json['force_update'] as bool? ?? false,
      isUpdateAvailable: json['is_update_available'] as bool? ?? false,
      fileSize: json['file_size'] as int? ?? 0,
      releaseDate: json['release_date'] as String? ?? '',
      checksumSha256: json['checksum_sha256'] as String? ?? '',
      canal: json['canal'] as String? ?? 'stable',
    );
  }
}

/// Issue d'une tentative d'installation.
enum ResultatMiseAJour {
  installationLancee,
  nonSupporte,
  permissionRefusee,
  echecTelechargement,
  empreinteInvalide,
  echecInstallation,
}

/// Service de mise à jour
class UpdateService {
  static const String prefSkipVersion = 'skip_version';
  static const String prefLastCheck = 'last_update_check';

  static bool _verificationEnCours = false;
  static bool _telechargementEnCours = false;

  static bool get _surAndroid => !kIsWeb && Platform.isAndroid;

  static Future<int> _buildInstalle() async {
    final packageInfo = await PackageInfo.fromPlatform();
    return int.tryParse(packageInfo.buildNumber) ?? 1;
  }

  // ─────────────────────────────────────────────────────────────
  //  VÉRIFICATIONS
  // ─────────────────────────────────────────────────────────────

  /// Point d'entrée unique du démarrage. Tout se passe en arrière-plan :
  /// ne lève jamais d'exception, ne bloque jamais le démarrage, n'ouvre
  /// aucune fenêtre (sauf version obligatoire déjà téléchargée).
  static Future<void> verifierAuDemarrage() async {
    if (!_surAndroid || _verificationEnCours) return;
    _verificationEnCours = true;
    try {
      final installe = await _buildInstalle();
      await _nettoyerAnciensFichiers(installe);

      final info = await checkMandatoryVersion() ?? await checkForUpdate(forceCheck: true);
      if (info == null) return;

      final pret = await _fichierPret(info);
      if (pret != null) {
        await _proposerInstallation(info, pret);
        return;
      }
      // Sur données mobiles, on ne consomme pas le forfait sans accord
      // (sauf version obligatoire).
      if (!info.forceUpdate && !await _surWifi()) {
        final contexte = await _contexteHorsDemarrage();
        if (contexte == null || !contexte.mounted) return;
        YkSnack.info(
          contexte,
          'Yéki ${info.versionName} est disponible',
          undoLabel: 'Télécharger',
          onUndo: () => unawaited(_telechargerPuisProposer(info)),
        );
        return;
      }
      await _telechargerPuisProposer(info);
    } catch (e) {
      debugPrint('Vérification de mise à jour au démarrage : $e');
    } finally {
      _verificationEnCours = false;
    }
  }

  static Future<void> _telechargerPuisProposer(UpdateInfo info) async {
    final fichier = await telecharger(info);
    // Échec silencieux : nouvel essai au prochain lancement.
    if (fichier != null) await _proposerInstallation(info, fichier);
  }

  static Future<bool> _surWifi() async {
    try {
      final etats = await Connectivity().checkConnectivity();
      return etats.any((e) => e == ConnectivityResult.wifi || e == ConnectivityResult.ethernet);
    } catch (_) {
      return false;
    }
  }

  /// Contexte du navigateur racine une fois l'écran de démarrage quitté :
  /// un message affiché sur le splash disparaîtrait avec lui.
  static Future<BuildContext?> _contexteHorsDemarrage() async {
    for (var i = 0; i < 100; i++) {
      final chemin = appRouter.routerDelegate.currentConfiguration.uri.path;
      final contexte = rootNavigatorKey.currentState?.overlay?.context;
      if (contexte != null && chemin != AppPath.splash) {
        // Laisse la transition vers l'écran suivant se terminer.
        await Future<void>.delayed(const Duration(milliseconds: 1500));
        return rootNavigatorKey.currentState?.overlay?.context;
      }
      await Future<void>.delayed(const Duration(milliseconds: 300));
    }
    return null;
  }

  /// Mise à jour facultative (`/latest-version/`). Interrogée au plus une
  /// fois par heure, sauf [forceCheck] ou [showNoUpdate].
  static Future<UpdateInfo?> checkForUpdate({
    bool showNoUpdate = false,
    bool forceCheck = false,
  }) async {
    try {
      final currentVersion = await _buildInstalle();
      final prefs = await SharedPreferences.getInstance();

      if (!forceCheck && !showNoUpdate) {
        final lastCheck = prefs.getInt(prefLastCheck) ?? 0;
        final now = DateTime.now().millisecondsSinceEpoch;
        if ((now - lastCheck) < 3600000) return null;
        await prefs.setInt(prefLastCheck, now);
      }

      // Le build installé est transmis : sans lui, le serveur répond
      // toujours « pas de mise à jour ».
      final data = await ApiClient().get('/latest-version/', query: {
        'platform': _getPlatform(),
        'current_version': currentVersion.toString(),
      }) as Map<String, dynamic>;
      final info = UpdateInfo.fromJson(data, currentVersion);

      final disponible = info.downloadUrl.isNotEmpty && info.latestVersion > currentVersion;
      if (!disponible) {
        return showNoUpdate ? UpdateInfo.noUpdate(currentVersion) : null;
      }
      return info;
    } catch (e) {
      debugPrint('Erreur vérification mise à jour: $e');
    }
    return null;
  }

  /// Interroge `/latest-version/` pour une plateforme EXPLICITE (écran de
  /// téléchargement). `null` si aucune version publiée pour cette plateforme.
  static Future<UpdateInfo?> fetchVersion({required String platform}) async {
    try {
      final data = await ApiClient().get('/latest-version/', query: {'platform': platform});
      final info = UpdateInfo.fromJson(data, 0);
      return info.downloadUrl.isEmpty ? null : info;
    } catch (e) {
      debugPrint('UpdateService.fetchVersion($platform) — $e');
      return null;
    }
  }

  /// Mise à jour obligatoire ou disponible selon `/api/app/version/`.
  /// Une panne réseau ne bloque jamais l'utilisateur : `null`.
  static Future<UpdateInfo?> checkMandatoryVersion() async {
    try {
      final currentVersion = await _buildInstalle();
      final data = await ApiClient().get(
        '/app/version/',
        query: {'plateforme': currentPlatform, 'build': currentVersion.toString()},
      ) as Map<String, dynamic>;

      final obligatoire = data['obligatoire'] as bool? ?? false;
      final disponible = data['mise_a_jour_disponible'] as bool? ?? false;
      final url = data['download_url'] as String? ?? '';
      if ((!obligatoire && !disponible) || url.isEmpty) return null;

      return UpdateInfo(
        latestVersion: data['version_code'] as int? ?? currentVersion,
        currentVersion: currentVersion,
        versionName: data['version_name'] as String? ?? 'v1.0.0',
        downloadUrl: url,
        changelog: data['changelog'] as String? ?? (data['message'] as String? ?? ''),
        forceUpdate: obligatoire,
        isUpdateAvailable: disponible,
        fileSize: data['file_size'] as int? ?? 0,
        checksumSha256: data['checksum_sha256'] as String? ?? '',
        canal: data['canal'] as String? ?? 'stable',
      );
    } catch (e) {
      debugPrint('Vérification version obligatoire : $e');
    }
    return null;
  }

  // ─────────────────────────────────────────────────────────────
  //  TÉLÉCHARGEMENT ET INSTALLATION
  // ─────────────────────────────────────────────────────────────

  /// Nom du fichier APK d'une version : le build est en fin de nom pour
  /// permettre le nettoyage des versions déjà installées.
  @visibleForTesting
  static String nomFichier(UpdateInfo info) =>
      'yeki_${info.versionName.replaceAll('v', '')}_${info.latestVersion}.apk';

  /// Build extrait d'un nom produit par [nomFichier] (`null` sinon).
  @visibleForTesting
  static int? buildDuFichier(String nom) =>
      int.tryParse(RegExp(r'_(\d+)\.apk$').firstMatch(nom)?.group(1) ?? '');

  /// APK déjà téléchargé ET vérifié pour cette version, sinon `null`. Le
  /// fichier final n'existe qu'une fois le téléchargement complet et
  /// l'empreinte contrôlée (écriture dans un `.part` puis renommage).
  static Future<File?> _fichierPret(UpdateInfo info) async {
    final dossier = await _getDownloadDirectory();
    final fichier = File('${dossier.path}/${nomFichier(info)}');
    return await fichier.exists() ? fichier : null;
  }

  /// Supprime les APK des versions déjà installées et les téléchargements
  /// interrompus.
  static Future<void> _nettoyerAnciensFichiers(int buildInstalle) async {
    try {
      final dossier = await _getDownloadDirectory();
      await for (final f in dossier.list()) {
        if (f is! File) continue;
        final nom = f.uri.pathSegments.last;
        final build = buildDuFichier(nom);
        if (nom.endsWith('.part') && !_telechargementEnCours) {
          await f.delete();
        } else if (build != null && build <= buildInstalle) {
          await f.delete();
        }
      }
    } catch (e) {
      debugPrint('Nettoyage des mises à jour : $e');
    }
  }

  /// Télécharge l'APK en arrière-plan et vérifie son empreinte. `null` en
  /// cas d'échec (réseau, empreinte) — sans rien afficher.
  static Future<File?> telecharger(UpdateInfo info) async {
    if (!_surAndroid || info.downloadUrl.isEmpty || _telechargementEnCours) return null;
    _telechargementEnCours = true;
    final dossier = await _getDownloadDirectory();
    final chemin = '${dossier.path}/${nomFichier(info)}';
    final partiel = File('$chemin.part');
    try {
      if (await partiel.exists()) await partiel.delete();
      // Client dédié : pas d'en-tête d'authentification vers l'hébergeur
      // du fichier, et pas de délai de 30 s pour un fichier volumineux.
      await Dio().download(
        info.downloadUrl,
        partiel.path,
        options: Options(receiveTimeout: const Duration(minutes: 3)),
      );
      if (info.checksumSha256.isNotEmpty) {
        final empreinte = (await sha256.bind(partiel.openRead()).first).toString();
        if (empreinte.toLowerCase() != info.checksumSha256.toLowerCase()) {
          debugPrint('Mise à jour : empreinte invalide, fichier supprimé');
          await partiel.delete();
          return null;
        }
      }
      return await partiel.rename(chemin);
    } catch (e) {
      debugPrint('Téléchargement de la mise à jour : $e');
      try {
        if (await partiel.exists()) await partiel.delete();
      } catch (_) {}
      return null;
    } finally {
      _telechargementEnCours = false;
    }
  }

  /// Ouvre l'installateur Android sur un APK déjà vérifié.
  static Future<ResultatMiseAJour> installer(File fichier) async {
    if (!_surAndroid) return ResultatMiseAJour.nonSupporte;
    // Android 8+ : autorisation « installer des applications inconnues »,
    // accordée une fois depuis l'écran système qui s'ouvre ici.
    var autorisation = await Permission.requestInstallPackages.status;
    if (!autorisation.isGranted) {
      autorisation = await Permission.requestInstallPackages.request();
    }
    if (!autorisation.isGranted) return ResultatMiseAJour.permissionRefusee;

    final ouverture = await OpenFile.open(fichier.path, type: 'application/vnd.android.package-archive');
    if (ouverture.type != ResultType.done) {
      debugPrint('Ouverture de l\'installateur : ${ouverture.type} ${ouverture.message}');
      return ResultatMiseAJour.echecInstallation;
    }
    return ResultatMiseAJour.installationLancee;
  }

  static Future<Directory> _getDownloadDirectory() async {
    final externe = await getExternalStorageDirectory();
    final base = externe ?? await getApplicationDocumentsDirectory();
    final dossier = Directory('${base.path}/mises_a_jour');
    if (!await dossier.exists()) await dossier.create(recursive: true);
    return dossier;
  }

  static String _getPlatform() {
    if (kIsWeb) return 'web';
    if (Platform.isAndroid) return 'android';
    if (Platform.isIOS) return 'ios';
    if (Platform.isWindows || Platform.isMacOS || Platform.isLinux) return 'desktop';
    return 'web';
  }

  /// Plateforme courante, telle qu'attendue par le serveur.
  static String get currentPlatform => _getPlatform();

  // ─────────────────────────────────────────────────────────────
  //  PROPOSITION D'INSTALLATION
  // ─────────────────────────────────────────────────────────────

  /// Facultative : bandeau discret « Installer » qui se referme seul.
  /// Obligatoire : fenêtre, reproposée tant que l'installation n'a pas
  /// été lancée.
  static Future<void> _proposerInstallation(UpdateInfo info, File fichier) async {
    final contexte = await _contexteHorsDemarrage();
    if (contexte == null || !contexte.mounted) return;

    if (!info.forceUpdate) {
      YkSnack.success(
        contexte,
        'Yéki ${info.versionName} est prête à être installée',
        undoLabel: 'Installer',
        onUndo: () => unawaited(_installerAvecRetour(fichier)),
      );
      return;
    }

    while (true) {
      if (!contexte.mounted) return;
      final accepte = await _fenetreObligatoire(contexte, info);
      if (accepte != true || !contexte.mounted) return;
      final resultat = await installer(fichier);
      if (resultat == ResultatMiseAJour.installationLancee) return;
      if (!contexte.mounted) return;
      await YkDialog.alert(context: contexte, title: 'Mise à jour impossible', message: _messageErreur(resultat));
    }
  }

  static Future<void> _installerAvecRetour(File fichier) async {
    final resultat = await installer(fichier);
    if (resultat == ResultatMiseAJour.installationLancee) return;
    final contexte = rootNavigatorKey.currentState?.overlay?.context;
    if (contexte != null && contexte.mounted) YkSnack.error(contexte, _messageErreur(resultat));
  }

  static Future<bool?> _fenetreObligatoire(BuildContext context, UpdateInfo info) {
    return showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => PopScope(
        canPop: false,
        child: YkAlertDialog(
          icon: YkHaloIcon(icon: Icons.system_update_rounded, color: YkColors.accent(ctx), size: 72),
          title: const Text('Mise à jour obligatoire'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Yéki ${info.versionName}', style: YkTypography.label(ctx)),
              SizedBox(height: YkSpacing.sm),
              Text(
                'Cette version est nécessaire pour continuer à utiliser Yéki.',
                style: YkTypography.caption(ctx),
              ),
            ],
          ),
          actions: [
            YkButton(label: 'Installer', onPressed: () => Navigator.pop(ctx, true)),
          ],
        ),
      ),
    );
  }

  static String _messageErreur(ResultatMiseAJour resultat) {
    switch (resultat) {
      case ResultatMiseAJour.permissionRefusee:
        return 'Autorisez Yéki à installer des applications (écran qui vient de s\'ouvrir), puis réessayez.';
      case ResultatMiseAJour.echecTelechargement:
        return 'Le téléchargement a échoué. Vérifiez votre connexion internet puis réessayez.';
      case ResultatMiseAJour.empreinteInvalide:
        return 'Le fichier téléchargé est incomplet ou altéré. Réessayez.';
      case ResultatMiseAJour.echecInstallation:
        return 'L\'installateur Android n\'a pas pu s\'ouvrir. Téléchargez la nouvelle version sur yekigroupe.com.';
      case ResultatMiseAJour.nonSupporte:
      case ResultatMiseAJour.installationLancee:
        return 'Téléchargez la nouvelle version sur yekigroupe.com.';
    }
  }
}
