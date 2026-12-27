// lib/widgets/vocapic/capture_photo.dart
//
// Prise de photo DANS Yéki (paquet officiel `camera`), sans ouvrir
// l'application Appareil photo du téléphone. Bug corrigé : sur les
// téléphones à peu de mémoire, Android fermait Yéki pendant que l'appareil
// photo externe était ouvert ; au retour, l'apprenant se retrouvait au
// démarrage de l'application et perdait son PicVoice.

import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:yeki/core/i18n/texte.dart';

import 'package:yeki/core/design/components/components.dart';
import 'package:yeki/core/design/tokens/tokens.dart';

/// Ouvre la capture plein écran. Renvoie l'image (JPEG) ou `null` si
/// l'apprenant ferme sans photographier.
Future<Uint8List?> prendrePhotoDansYeki(BuildContext context) {
  return showGeneralDialog<Uint8List>(
    context: context,
    useRootNavigator: true,
    barrierDismissible: false,
    barrierColor: YkColors.fondSombre,
    transitionDuration: Duration.zero,
    pageBuilder: (_, _, _) => const _CapturePhoto(),
  );
}

class _CapturePhoto extends StatefulWidget {
  const _CapturePhoto();

  @override
  State<_CapturePhoto> createState() => _CapturePhotoState();
}

class _CapturePhotoState extends State<_CapturePhoto> with WidgetsBindingObserver {
  List<CameraDescription> _cameras = const [];
  CameraController? _controleur;
  int _indexCamera = 0;
  bool _prise = false;
  String? _erreur;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _demarrer();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controleur?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final c = _controleur;
    if (c == null || !c.value.isInitialized) return;
    if (state == AppLifecycleState.inactive) {
      _controleur = null;
      c.dispose();
      if (mounted) setState(() {});
    } else if (state == AppLifecycleState.resumed) {
      _ouvrir(_indexCamera);
    }
  }

  Future<void> _demarrer() async {
    try {
      _cameras = await availableCameras();
      if (_cameras.isEmpty) {
        if (mounted) setState(() => _erreur = 'Aucun appareil photo disponible.');
        return;
      }
      final arriere = _cameras.indexWhere((c) => c.lensDirection == CameraLensDirection.back);
      await _ouvrir(arriere < 0 ? 0 : arriere);
    } catch (e) {
      debugPrint('CapturePhoto._demarrer : $e');
      if (mounted) setState(() => _erreur = _messageErreur(e));
    }
  }

  Future<void> _ouvrir(int index) async {
    final ancien = _controleur;
    _controleur = null;
    if (mounted) setState(() {});
    await ancien?.dispose();
    // Résolution moyenne : suffisante pour un PicVoice, légère en mémoire.
    final c = CameraController(
      _cameras[index],
      ResolutionPreset.high,
      enableAudio: false,
      imageFormatGroup: ImageFormatGroup.jpeg,
    );
    try {
      await c.initialize();
      if (!mounted) {
        await c.dispose();
        return;
      }
      setState(() {
        _indexCamera = index;
        _controleur = c;
        _erreur = null;
      });
    } catch (e) {
      debugPrint('CapturePhoto._ouvrir : $e');
      await c.dispose();
      if (mounted) setState(() => _erreur = _messageErreur(e));
    }
  }

  String _messageErreur(Object e) {
    if (e is CameraException && e.code.contains('Access')) {
      return "Autorisez l'accès à l'appareil photo dans les réglages de votre téléphone.";
    }
    return "Impossible d'ouvrir l'appareil photo.";
  }

  Future<void> _photographier() async {
    final c = _controleur;
    if (c == null || !c.value.isInitialized || _prise) return;
    setState(() => _prise = true);
    try {
      final fichier = await c.takePicture();
      final octets = await fichier.readAsBytes();
      if (mounted) Navigator.of(context).pop(octets);
    } catch (e) {
      debugPrint('CapturePhoto._photographier : $e');
      if (mounted) {
        setState(() => _prise = false);
        YkSnack.error(context, 'La photo n’a pas pu être prise. Réessayez.');
      }
    }
  }

  void _retourner() {
    if (_cameras.length < 2) return;
    _ouvrir((_indexCamera + 1) % _cameras.length);
  }

  @override
  Widget build(BuildContext context) {
    final c = _controleur;
    final blanc = YkColors.textOnPrimary;
    return Material(
      color: YkColors.fondSombre,
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.symmetric(horizontal: YkSpacing.xs, vertical: YkSpacing.xxs),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Fermer',
                    icon: Icon(Icons.close_rounded, color: blanc),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  Expanded(
                    child: Text(
                      'Prendre une photo',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: YkTypography.label(context).copyWith(color: blanc),
                    ),
                  ),
                  SizedBox(width: 48),
                ],
              ),
            ),
            Expanded(
              child: Center(
                child: _erreur != null
                    ? Padding(
                        padding: EdgeInsets.all(YkSpacing.lg),
                        child: Text(
                          _erreur!,
                          textAlign: TextAlign.center,
                          style: YkTypography.bodyMd(context).copyWith(color: blanc),
                        ),
                      )
                    : (c == null || !c.value.isInitialized)
                    ? CircularProgressIndicator(color: blanc)
                    : ClipRRect(
                        borderRadius: BorderRadius.circular(YkRadius.md),
                        child: CameraPreview(c),
                      ),
              ),
            ),
            Padding(
              padding: EdgeInsets.symmetric(vertical: YkSpacing.lg),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  SizedBox(width: 48),
                  Semantics(
                    button: true,
                    label: 'Photographier',
                    child: GestureDetector(
                      onTap: _photographier,
                      child: Container(
                        width: 74,
                        height: 74,
                        padding: EdgeInsets.all(YkSpacing.xxs),
                        decoration: ShapeDecoration(
                          shape: CircleBorder(side: BorderSide(color: blanc, width: 4)),
                        ),
                        child: DecoratedBox(
                          decoration: ShapeDecoration(
                            shape: const CircleBorder(),
                            color: _prise ? blanc.withValues(alpha: 0.5) : blanc,
                          ),
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Changer d’appareil photo',
                    icon: Icon(Icons.cameraswitch_rounded, color: _cameras.length > 1 ? blanc : Colors.transparent),
                    onPressed: _cameras.length > 1 ? _retourner : null,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
