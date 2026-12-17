// lib/widgets/vocapic/editeur_vocapic.dart
//
// Enregistrement d'un Vocapic : choisir une image, maintenir le micro pour
// la commenter (relâcher arrête l'enregistrement), recommencer avec autant
// d'images que voulu.

import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import 'package:yeki/core/design/components/components.dart';
import 'package:yeki/core/design/tokens/tokens.dart';
import 'package:yeki/models/vocapic_models.dart';
import 'package:yeki/widgets/vocapic/lecteur_vocapic.dart';

/// Même limite que le serveur (`apps/forum/vocapic.py`).
const int kMaxSequencesVocapic = 10;
const Duration _dureeMax = Duration(seconds: 60);
const Duration _dureeMin = Duration(milliseconds: 500);

/// Ouvre l'éditeur. Chaque image commentée est ajoutée aussitôt à
/// [sequences] : fermer la feuille ne perd rien.
Future<void> ouvrirEditeurVocapic(
  BuildContext context,
  ValueNotifier<List<SequenceVocapic>> sequences,
) {
  final accent = YkColors.accent(context);
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    // Maintenir le micro ne doit pas faire glisser la feuille.
    enableDrag: false,
    backgroundColor: YkColors.surface(context),
    clipBehavior: Clip.antiAlias,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(YkRadius.xl)),
    ),
    builder: (_) => YkAccent(
      couleur: accent,
      child: _EditeurVocapic(sequences: sequences),
    ),
  );
}

class _EditeurVocapic extends StatefulWidget {
  const _EditeurVocapic({required this.sequences});

  final ValueNotifier<List<SequenceVocapic>> sequences;

  @override
  State<_EditeurVocapic> createState() => _EditeurVocapicState();
}

class _EditeurVocapicState extends State<_EditeurVocapic> with WidgetsBindingObserver {
  final AudioRecorder _micro = AudioRecorder();
  final Stopwatch _chrono = Stopwatch();
  Timer? _horloge;

  Uint8List? _image;
  String _extension = 'm4a';

  /// Doigt posé sur le micro.
  bool _appui = false;

  /// Démarrage ou arrêt du micro en cours : un nouvel appui est ignoré.
  bool _occupe = false;
  bool _enregistre = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _horloge?.cancel();
    _micro.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) _relacher();
  }

  Future<void> _choisirImage(ImageSource source) async {
    if (widget.sequences.value.length >= kMaxSequencesVocapic) {
      YkSnack.warning(context, '$kMaxSequencesVocapic images au maximum par Vocapic.');
      return;
    }
    try {
      final choix = await ImagePicker().pickImage(source: source, imageQuality: 70, maxWidth: 1600);
      if (choix == null) return;
      final octets = await choix.readAsBytes();
      if (!mounted) return;
      setState(() => _image = octets);
      // Autorisation demandée avant d'appuyer : la fenêtre du système
      // interromprait un appui maintenu.
      if (!await _micro.hasPermission() && mounted) _microRefuse();
    } catch (e) {
      debugPrint('EditeurVocapic._choisirImage : $e');
      if (mounted) YkSnack.error(context, "Impossible d'ouvrir cette image.");
    }
  }

  void _microRefuse() => YkSnack.error(
    context,
    "Autorisez l'accès au micro dans les réglages de votre appareil pour commenter l'image.",
  );

  Future<void> _appuyer() async {
    if (_occupe || _enregistre || _image == null) return;
    _occupe = true;
    _appui = true;
    try {
      if (!await _micro.hasPermission(request: false)) {
        final accorde = await _micro.hasPermission();
        if (!mounted) return;
        if (!accorde) return _microRefuse();
        // L'appui a pu être interrompu par la demande d'autorisation.
        if (!_appui)
          return YkSnack.info(context, 'Micro autorisé : maintenez le bouton pour parler.');
      }
      var encodeur = AudioEncoder.aacLc;
      var chemin = '';
      _extension = 'm4a';
      if (kIsWeb) {
        // Safari enregistre en MP4, la plupart des autres navigateurs en WebM.
        if (!await _micro.isEncoderSupported(AudioEncoder.aacLc)) {
          encodeur = AudioEncoder.opus;
          _extension = 'webm';
        }
      } else {
        chemin = '${(await getTemporaryDirectory()).path}/vocapic.m4a';
      }
      if (!mounted) return;
      await _micro.start(
        RecordConfig(encoder: encodeur, bitRate: 64000, numChannels: 1),
        path: chemin,
      );
      if (!mounted) return;
      _chrono
        ..reset()
        ..start();
      HapticFeedback.mediumImpact();
      setState(() => _enregistre = true);
      _horloge = Timer.periodic(const Duration(milliseconds: 100), (_) {
        if (_chrono.elapsed >= _dureeMax) {
          _relacher();
        } else if (mounted) {
          setState(() {});
        }
      });
    } catch (e) {
      debugPrint('EditeurVocapic._appuyer : $e');
      if (mounted) YkSnack.error(context, "L'enregistrement n'a pas pu démarrer.");
    } finally {
      _occupe = false;
    }
    // Relâché pendant le démarrage du micro.
    if (!_appui) await _arreter();
  }

  void _relacher() {
    _appui = false;
    if (!_occupe) _arreter();
  }

  Future<void> _arreter() async {
    if (!_enregistre || _occupe) return;
    _occupe = true;
    _horloge?.cancel();
    _chrono.stop();
    final duree = _chrono.elapsed;
    final image = _image;
    if (mounted) setState(() => _enregistre = false);
    try {
      final chemin = await _micro.stop();
      if (!mounted) return;
      if (duree < _dureeMin) {
        YkSnack.warning(context, 'Maintenez le bouton pendant que vous parlez.');
        return;
      }
      final octets = chemin == null ? Uint8List(0) : await XFile(chemin).readAsBytes();
      if (octets.isEmpty || image == null) throw StateError('enregistrement vide');
      widget.sequences.value = [
        ...widget.sequences.value,
        SequenceVocapic.locale(
          image: image,
          audio: octets,
          extension: _extension,
          dureeMs: duree.inMilliseconds,
        ),
      ];
      HapticFeedback.lightImpact();
      if (mounted) setState(() => _image = null);
    } catch (e) {
      debugPrint('EditeurVocapic._arreter : $e');
      if (mounted) YkSnack.error(context, "L'enregistrement a échoué. Réessayez.");
    } finally {
      _occupe = false;
    }
  }

  void _supprimer(int index) {
    widget.sequences.value = [...widget.sequences.value]..removeAt(index);
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.9,
      child: SafeArea(
        top: false,
        child: ValueListenableBuilder<List<SequenceVocapic>>(
          valueListenable: widget.sequences,
          builder: (context, sequences, _) => Column(
            children: [
              _entete(context),
              if (sequences.isNotEmpty) _bande(context, sequences),
              Expanded(child: _image == null ? _choix(context, sequences) : _apercuImage()),
              if (_image != null)
                _zoneMicro(context)
              else if (sequences.isNotEmpty)
                _fin(context, sequences),
            ],
          ),
        ),
      ),
    );
  }

  Widget _entete(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(YkSpacing.md, YkSpacing.sm, YkSpacing.sm, 0),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Vocapic',
                  style: YkTypography.h4(context).copyWith(color: YkColors.textPrimary(context)),
                ),
                Text(
                  'Vos images, commentées à la voix',
                  style: YkTypography.caption(
                    context,
                  ).copyWith(color: YkColors.textSecondary(context)),
                ),
              ],
            ),
          ),
          YkIconButton(
            icon: Icons.close_rounded,
            label: 'Fermer',
            onPressed: _enregistre ? null : () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }

  Widget _bande(BuildContext context, List<SequenceVocapic> sequences) {
    return SizedBox(
      height: 92,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.symmetric(horizontal: YkSpacing.md, vertical: YkSpacing.xs),
        itemCount: sequences.length,
        separatorBuilder: (_, _) => SizedBox(width: YkSpacing.xs),
        itemBuilder: (_, i) => VignetteVocapic(
          sequence: sequences[i],
          onTap: _enregistre ? null : () => lireVocapic(context, [sequences[i]]),
          onSupprimer: _enregistre ? null : () => _supprimer(i),
        ),
      ),
    );
  }

  Widget _choix(BuildContext context, List<SequenceVocapic> sequences) {
    final premiere = sequences.isEmpty;
    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.all(YkSpacing.lg),
        child: Column(
          children: [
            Icon(Icons.add_photo_alternate_rounded, size: 56, color: YkColors.accent(context)),
            SizedBox(height: YkSpacing.sm),
            Text(
              premiere ? 'Choisissez une première image' : 'Ajoutez une autre image, ou terminez',
              textAlign: TextAlign.center,
              style: YkTypography.label(context).copyWith(color: YkColors.textPrimary(context)),
            ),
            SizedBox(height: YkSpacing.xxs),
            Text(
              "Vous la commenterez ensuite au micro. À la lecture, chaque image ne s'affiche que pendant son commentaire.",
              textAlign: TextAlign.center,
              style: YkTypography.bodySm(context).copyWith(color: YkColors.textSecondary(context)),
            ),
            SizedBox(height: YkSpacing.md),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: YkSpacing.sm,
              runSpacing: YkSpacing.sm,
              children: [
                YkButton(
                  label: 'Galerie',
                  icon: Icons.photo_library_rounded,
                  onPressed: () => _choisirImage(ImageSource.gallery),
                ),
                if (!kIsWeb)
                  YkButton(
                    label: 'Appareil photo',
                    icon: Icons.photo_camera_rounded,
                    variant: YkButtonVariant.secondary,
                    onPressed: () => _choisirImage(ImageSource.camera),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _apercuImage() {
    return Padding(
      padding: EdgeInsets.all(YkSpacing.md),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(YkRadius.md),
        child: Image.memory(_image!, fit: BoxFit.contain, gaplessPlayback: true),
      ),
    );
  }

  Widget _zoneMicro(BuildContext context) {
    final texte = _enregistre
        ? 'Relâchez pour arrêter · ${formaterDureeVocapic(_chrono.elapsedMilliseconds)}'
        : 'Maintenez pour commenter cette image';
    return Padding(
      padding: EdgeInsets.fromLTRB(YkSpacing.md, 0, YkSpacing.md, YkSpacing.md),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            texte,
            style: YkTypography.label(
              context,
            ).copyWith(color: _enregistre ? YkColors.error : YkColors.textSecondary(context)),
          ),
          SizedBox(height: YkSpacing.sm),
          _boutonMicro(context),
          SizedBox(height: YkSpacing.xs),
          YkButton(
            label: "Changer d'image",
            variant: YkButtonVariant.ghost,
            onPressed: _enregistre ? null : () => setState(() => _image = null),
          ),
        ],
      ),
    );
  }

  Widget _boutonMicro(BuildContext context) {
    final couleur = _enregistre ? YkColors.error : YkColors.accent(context);
    final progression = _chrono.elapsedMilliseconds / _dureeMax.inMilliseconds;
    return Semantics(
      button: true,
      label: _enregistre ? "Arrêter l'enregistrement" : 'Enregistrer le commentaire',
      // Lecteur d'écran : un appui maintenu est impossible, on bascule.
      onTap: () => _enregistre ? _relacher() : _appuyer(),
      excludeSemantics: true,
      child: Listener(
        onPointerDown: (_) => _appuyer(),
        onPointerUp: (_) => _relacher(),
        onPointerCancel: (_) => _relacher(),
        // Garde le geste pour le bouton, même si le doigt glisse.
        child: RawGestureDetector(
          gestures: {
            EagerGestureRecognizer: GestureRecognizerFactoryWithHandlers<EagerGestureRecognizer>(
              EagerGestureRecognizer.new,
              (_) {},
            ),
          },
          behavior: HitTestBehavior.opaque,
          child: SizedBox.square(
            dimension: 96,
            child: Stack(
              alignment: Alignment.center,
              children: [
                if (_enregistre)
                  SizedBox.square(
                    dimension: 94,
                    child: CircularProgressIndicator(
                      value: progression.clamp(0.0, 1.0),
                      strokeWidth: 4,
                      color: couleur,
                      backgroundColor: couleur.withValues(alpha: 0.2),
                    ),
                  ),
                AnimatedScale(
                  scale: _enregistre ? 1.08 : 1,
                  duration: const Duration(milliseconds: 150),
                  child: CircleAvatar(
                    radius: 38,
                    backgroundColor: couleur,
                    child: Icon(
                      Icons.mic_rounded,
                      size: 36,
                      color: _enregistre ? YkColors.textOnPrimary : YkColors.onAccent(context),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _fin(BuildContext context, List<SequenceVocapic> sequences) {
    return Padding(
      padding: EdgeInsets.all(YkSpacing.md),
      child: Row(
        children: [
          Expanded(
            child: YkButton(
              label: 'Aperçu',
              icon: Icons.play_arrow_rounded,
              variant: YkButtonVariant.tertiary,
              onPressed: () => lireVocapic(context, sequences),
            ),
          ),
          SizedBox(width: YkSpacing.sm),
          Expanded(
            child: YkButton(
              label: 'Terminer',
              icon: Icons.check_rounded,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ),
        ],
      ),
    );
  }
}

/// Miniature d'une image commentée, avant envoi (formulaires et éditeur).
class VignetteVocapic extends StatelessWidget {
  const VignetteVocapic({super.key, required this.sequence, this.onTap, this.onSupprimer});

  final SequenceVocapic sequence;
  final VoidCallback? onTap;
  final VoidCallback? onSupprimer;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: 76,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(YkRadius.sm),
        child: Stack(
          fit: StackFit.expand,
          children: [
            GestureDetector(
              onTap: onTap,
              child: Image(
                image: ResizeImage(imageDeSequence(sequence), width: 240),
                fit: BoxFit.cover,
              ),
            ),
            Align(
              alignment: Alignment.bottomCenter,
              child: IgnorePointer(
                child: Container(
                  width: double.infinity,
                  color: Colors.black54,
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.graphic_eq_rounded, size: 12, color: Colors.white),
                      const SizedBox(width: 3),
                      Text(
                        formaterDureeVocapic(sequence.dureeMs),
                        style: YkTypography.caption(context).copyWith(color: Colors.white),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (onSupprimer != null)
              Align(
                alignment: Alignment.topRight,
                child: BoutonRetirer(onTap: onSupprimer!),
              ),
          ],
        ),
      ),
    );
  }
}

/// Petite croix posée sur une miniature.
class BoutonRetirer extends StatelessWidget {
  const BoutonRetirer({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Retirer',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: const Padding(
          padding: EdgeInsets.all(4),
          child: CircleAvatar(
            radius: 11,
            backgroundColor: Colors.black54,
            child: Icon(Icons.close_rounded, size: 14, color: Colors.white),
          ),
        ),
      ),
    );
  }
}

/// Miniatures du Vocapic joint à un message en cours de rédaction.
class ApercuVocapic extends StatelessWidget {
  const ApercuVocapic({super.key, required this.sequences});

  final ValueNotifier<List<SequenceVocapic>> sequences;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<SequenceVocapic>>(
      valueListenable: sequences,
      builder: (context, liste, _) {
        if (liste.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: EdgeInsets.only(top: YkSpacing.xs),
          child: SizedBox(
            height: 76,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: liste.length,
              separatorBuilder: (_, _) => SizedBox(width: YkSpacing.xs),
              itemBuilder: (_, i) => VignetteVocapic(
                sequence: liste[i],
                onTap: () => lireVocapic(context, liste),
                onSupprimer: () => sequences.value = [...liste]..removeAt(i),
              ),
            ),
          ),
        );
      },
    );
  }
}
