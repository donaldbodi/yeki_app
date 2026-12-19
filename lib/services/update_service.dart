// lib/services/update_service.dart
//
// Mise à jour intégrée de l'application Android.
//
// Déroulé : au démarrage, [UpdateService.verifierAuDemarrage] interroge le
// serveur (version obligatoire d'abord, puis simple mise à jour), attend que
// l'écran de démarrage soit fermé, puis propose la mise à jour. Le
// téléchargement affiche sa progression, l'empreinte SHA-256 est vérifiée,
// puis l'installateur Android s'ouvre.

import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart' show sha256;
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb, debugPrint;
import 'package:flutter/material.dart';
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

/// Issue d'une tentative de mise à jour.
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

  static bool get _surAndroid => !kIsWeb && Platform.isAndroid;

  static Future<int> _buildInstalle() async {
    final packageInfo = await PackageInfo.fromPlatform();
    return int.tryParse(packageInfo.buildNumber) ?? 1;
  }

  // ─────────────────────────────────────────────────────────────
  //  VÉRIFICATIONS
  // ─────────────────────────────────────────────────────────────

  /// Point d'entrée unique du démarrage : version obligatoire d'abord,
  /// sinon mise à jour facultative. Ne lève jamais d'exception et ne
  /// bloque jamais le démarrage.
  static Future<void> verifierAuDemarrage() async {
    if (!_surAndroid || _verificationEnCours) return;
    _verificationEnCours = true;
    try {
      final info = await checkMandatoryVersion() ?? await checkForUpdate();
      if (info == null) return;
      final contexte = await _contexteHorsDemarrage();
      if (contexte == null || !contexte.mounted) return;
      await showUpdateDialog(contexte, info);
    } catch (e) {
      debugPrint('Vérification de mise à jour au démarrage : $e');
    } finally {
      _verificationEnCours = false;
    }
  }

  /// Contexte du navigateur racine une fois l'écran de démarrage quitté :
  /// un dialogue ouvert sur le splash disparaîtrait avec lui.
  static Future<BuildContext?> _contexteHorsDemarrage() async {
    for (var i = 0; i < 100; i++) {
      final chemin = appRouter.routerDelegate.currentConfiguration.uri.path;
      final contexte = rootNavigatorKey.currentState?.overlay?.context;
      if (contexte != null && chemin != AppPath.splash) {
        // Laisse la transition vers l'écran suivant se terminer.
        await Future<void>.delayed(const Duration(milliseconds: 700));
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
      if (!info.forceUpdate && prefs.getString(prefSkipVersion) == info.versionName) {
        return null;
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

      final info = UpdateInfo(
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
      if (!obligatoire) {
        final prefs = await SharedPreferences.getInstance();
        if (prefs.getString(prefSkipVersion) == info.versionName) return null;
      }
      return info;
    } catch (e) {
      debugPrint('Vérification version obligatoire : $e');
    }
    return null;
  }

  // ─────────────────────────────────────────────────────────────
  //  TÉLÉCHARGEMENT ET INSTALLATION
  // ─────────────────────────────────────────────────────────────

  /// Télécharge l'APK (progression via [onProgress], de 0 à 1), vérifie son
  /// empreinte puis ouvre l'installateur Android.
  static Future<ResultatMiseAJour> telechargerEtInstaller(
    UpdateInfo info, {
    void Function(double progression)? onProgress,
  }) async {
    if (!_surAndroid || info.downloadUrl.isEmpty) return ResultatMiseAJour.nonSupporte;

    // Android 8+ : autorisation « installer des applications inconnues »,
    // accordée une fois depuis l'écran système qui s'ouvre ici. Aucune
    // permission de stockage n'est nécessaire : le fichier va dans le
    // dossier propre à l'application.
    var autorisation = await Permission.requestInstallPackages.status;
    if (!autorisation.isGranted) {
      autorisation = await Permission.requestInstallPackages.request();
    }
    if (!autorisation.isGranted) return ResultatMiseAJour.permissionRefusee;

    final dossier = await _getDownloadDirectory();
    final nom = 'yeki_${info.versionName.replaceAll('v', '')}_${info.latestVersion}.apk';
    final chemin = '${dossier.path}/$nom';
    final fichier = File(chemin);

    try {
      if (await fichier.exists()) await fichier.delete();
      // Client dédié : pas d'en-tête d'authentification vers l'hébergeur
      // du fichier, et pas de délai de 30 s pour un fichier volumineux.
      await Dio().download(
        info.downloadUrl,
        chemin,
        options: Options(receiveTimeout: const Duration(minutes: 3)),
        onReceiveProgress: (recu, total) {
          final attendu = total > 0 ? total : info.fileSize;
          if (attendu > 0 && onProgress != null) onProgress((recu / attendu).clamp(0.0, 1.0));
        },
      );
    } catch (e) {
      debugPrint('Téléchargement de la mise à jour : $e');
      if (await fichier.exists()) await fichier.delete();
      return ResultatMiseAJour.echecTelechargement;
    }

    if (info.checksumSha256.isNotEmpty) {
      final empreinte = (await sha256.bind(fichier.openRead()).first).toString();
      if (empreinte.toLowerCase() != info.checksumSha256.toLowerCase()) {
        await fichier.delete();
        return ResultatMiseAJour.empreinteInvalide;
      }
    }

    final ouverture = await OpenFile.open(chemin, type: 'application/vnd.android.package-archive');
    if (ouverture.type != ResultType.done) {
      debugPrint('Ouverture de l\'installateur : ${ouverture.type} ${ouverture.message}');
      return ResultatMiseAJour.echecInstallation;
    }
    return ResultatMiseAJour.installationLancee;
  }

  /// Compatibilité : `true` si l'installateur a été ouvert.
  static Future<bool> downloadAndInstallUpdate(UpdateInfo info) async =>
      await telechargerEtInstaller(info) == ResultatMiseAJour.installationLancee;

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

  /// Ignorer cette version
  static Future<void> skipVersion(String versionName) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(prefSkipVersion, versionName);
  }

  // ─────────────────────────────────────────────────────────────
  //  DIALOGUES
  // ─────────────────────────────────────────────────────────────

  /// Propose la mise à jour, puis la télécharge et l'installe.
  static Future<void> showUpdateDialog(BuildContext context, UpdateInfo info) async {
    if (info.isNoUpdate) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Vous utilisez déjà la dernière version')),
      );
      return;
    }

    // Une mise à jour obligatoire se repropose tant qu'elle n'a pas abouti.
    while (context.mounted) {
      final accepte = await _proposer(context, info);
      if (accepte != true || !context.mounted) return;
      final resultat = await _telechargerAvecProgression(context, info);
      if (!context.mounted) return;
      if (resultat == ResultatMiseAJour.installationLancee) return;
      await YkDialog.alert(context: context, title: 'Mise à jour impossible', message: _messageErreur(resultat));
      if (!info.forceUpdate) return;
    }
  }

  static Future<bool?> _proposer(BuildContext context, UpdateInfo info) {
    final taille = info.fileSize > 0 ? ' · ${(info.fileSize / 1024 / 1024).toStringAsFixed(1)} Mo' : '';
    return showDialog<bool>(
      context: context,
      barrierDismissible: !info.forceUpdate,
      builder: (ctx) => PopScope(
        canPop: !info.forceUpdate,
        child: YkAlertDialog(
          icon: YkHaloIcon(icon: Icons.system_update_rounded, color: YkColors.accent(ctx), size: 72),
          title: Text(info.forceUpdate ? 'Mise à jour obligatoire' : 'Nouvelle version disponible'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Yéki ${info.versionName}$taille', style: YkTypography.label(ctx)),
              if (info.changelog.trim().isNotEmpty) ...[
                SizedBox(height: YkSpacing.sm),
                Text(info.changelog.trim(), style: YkTypography.bodySm(ctx)),
              ],
              if (info.forceUpdate) ...[
                SizedBox(height: YkSpacing.sm),
                Text(
                  'Cette version est nécessaire pour continuer à utiliser Yéki.',
                  style: YkTypography.caption(ctx),
                ),
              ],
            ],
          ),
          actions: [
            if (!info.forceUpdate) ...[
              TextButton(
                onPressed: () async {
                  await skipVersion(info.versionName);
                  if (ctx.mounted) Navigator.pop(ctx, false);
                },
                child: const Text('Ignorer'),
              ),
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Plus tard')),
            ],
            YkButton(label: 'Mettre à jour', onPressed: () => Navigator.pop(ctx, true)),
          ],
        ),
      ),
    );
  }

  static Future<ResultatMiseAJour> _telechargerAvecProgression(BuildContext context, UpdateInfo info) async {
    final progression = ValueNotifier<double?>(null);
    final navigateur = Navigator.of(context, rootNavigator: true);
    unawaited(showDialog<void>(
      context: context,
      barrierDismissible: false,
      useRootNavigator: true,
      builder: (ctx) => PopScope(
        canPop: false,
        child: YkAlertDialog(
          title: Text('Téléchargement de ${info.versionName}'),
          content: ValueListenableBuilder<double?>(
            valueListenable: progression,
            builder: (ctx, valeur, _) => Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                LinearProgressIndicator(value: valeur, minHeight: 8, borderRadius: BorderRadius.circular(YkRadius.full)),
                SizedBox(height: YkSpacing.sm),
                Text(
                  valeur == null ? 'Préparation…' : '${(valeur * 100).round()} %',
                  style: YkTypography.bodySm(ctx),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      ),
    ));
    try {
      return await telechargerEtInstaller(info, onProgress: (p) => progression.value = p);
    } finally {
      if (navigateur.mounted) navigateur.pop();
      progression.dispose();
    }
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
