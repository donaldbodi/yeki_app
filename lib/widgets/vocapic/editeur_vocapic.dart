// lib/widgets/vocapic/editeur_vocapic.dart
//
// Enregistrement d'un PicVoice : choisir une image, maintenir le micro pour
// la commenter (relâcher arrête l'enregistrement), recommencer avec autant
// d'images que voulu.

import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:yeki/core/i18n/texte.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import 'package:yeki/core/design/components/components.dart';
import 'package:yeki/core/design/tokens/tokens.dart';
import 'package:yeki/models/vocapic_models.dart';
import 'package:yeki/widgets/vocapic/capture_photo.dart';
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

  /// Niveau de la voix (0 à 1), du plus ancien au plus récent.
  final List<double> _niveaux = [];
  StreamSubscription<Amplitude>? _niveauAbo;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _horloge?.cancel();
    _niveauAbo?.cancel();
    _micro.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) _relacher();
  }

  Future<void> _choisirImage(ImageSource source) async {
    if (widget.sequences.value.length >= kMaxSequencesVocapic) {
      YkSnack.warning(context, '$kMaxSequencesVocapic images au maximum par PicVoice.');
      return;
    }
    try {
      final Uint8List? octets;
      if (source == ImageSource.camera && !kIsWeb) {
        // Capture DANS Yéki : l'appareil photo externe faisait fermer
        // l'application par Android (retour au démarrage, PicVoice perdu).
        octets = await prendrePhotoDansYeki(context);
      } else {
        final choix = await ImagePicker().pickImage(source: source, imageQuality: 70, maxWidth: 1600);
        octets = await choix?.readAsBytes();
      }
      if (octets == null || !mounted) return;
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
      _niveaux.clear();
      _niveauAbo = _micro.onAmplitudeChanged(const Duration(milliseconds: 90)).listen((a) {
        // dBFS : environ -50 (silence) à 0 (voix forte).
        _niveaux.add(((a.current + 50) / 50).clamp(0.04, 1.0));
        if (_niveaux.length > 36) _niveaux.removeAt(0);
      }, onError: (Object _) {});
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
    _niveauAbo?.cancel();
    _niveauAbo = null;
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
      height: MediaQuery.sizeOf(context).height * 0.92,
      child: SafeArea(
        top: false,
        child: ValueListenableBuilder<List<SequenceVocapic>>(
          valueListenable: widget.sequences,
          builder: (context, sequences, _) => Column(
            children: [
              _entete(context, sequences),
              Expanded(child: _image == null ? _choix(context, sequences) : _scene(context, sequences)),
              if (_image != null) _zoneMicro(context),
              if (sequences.isNotEmpty) _bande(context, sequences),
              if (_image == null && sequences.isNotEmpty) _fin(context, sequences),
            ],
          ),
        ),
      ),
    );
  }

  Widget _entete(BuildContext context, List<SequenceVocapic> sequences) {
    return Padding(
      padding: EdgeInsets.fromLTRB(YkSpacing.md, YkSpacing.sm, YkSpacing.sm, YkSpacing.xs),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'PicVoice',
                  style: YkTypography.h4(context).copyWith(color: YkColors.textPrimary(context)),
                ),
                Text(
                  'Vos images, expliquées de vive voix',
                  style: YkTypography.caption(
                    context,
                  ).copyWith(color: YkColors.textSecondary(context)),
                ),
              ],
            ),
          ),
          if (sequences.isNotEmpty)
            Padding(
              padding: EdgeInsets.only(right: YkSpacing.xs),
              child: YkBadge(
                variant: YkBadgeVariant.label,
                label: '${sequences.length}/$kMaxSequencesVocapic',
                color: YkColors.accent(context),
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

  /// Avant chaque image : deux grandes tuiles (galerie, appareil photo) et
  /// le mode d'emploi en trois gestes.
  Widget _choix(BuildContext context, List<SequenceVocapic> sequences) {
    final premiere = sequences.isEmpty;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(YkSpacing.md, YkSpacing.sm, YkSpacing.md, YkSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            premiere ? 'Choisissez une première image' : 'Image suivante',
            style: YkTypography.label(context).copyWith(color: YkColors.textPrimary(context)),
          ),
          SizedBox(height: YkSpacing.sm),
          Row(
            children: [
              Expanded(
                child: _TuileSource(
                  icone: Icons.photo_library_outlined,
                  label: 'Galerie',
                  onTap: () => _choisirImage(ImageSource.gallery),
                ),
              ),
              if (!kIsWeb) ...[
                SizedBox(width: YkSpacing.sm),
                Expanded(
                  child: _TuileSource(
                    icone: Icons.photo_camera_outlined,
                    label: 'Appareil photo',
                    onTap: () => _choisirImage(ImageSource.camera),
                  ),
                ),
              ],
            ],
          ),
          if (premiere) ...[
            SizedBox(height: YkSpacing.lg),
            const _Etape(numero: 1, texte: 'Choisissez une image : schéma, exercice, page de cahier…'),
            const _Etape(numero: 2, texte: 'Maintenez le micro et expliquez ce qu’elle montre.'),
            const _Etape(
              numero: 3,
              texte: 'Relâchez : l’image est ajoutée. Recommencez, jusqu’à 10 images.',
            ),
          ],
        ],
      ),
    );
  }

  /// L'image à commenter, en grand. Pendant l'enregistrement : pastille
  /// « REC » et niveau de la voix en direct.
  Widget _scene(BuildContext context, List<SequenceVocapic> sequences) {
    final blanc = YkColors.textOnPrimary;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: YkSpacing.md),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(YkRadius.lg),
        child: ColoredBox(
          color: YkColors.fondSombre,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Image.memory(_image!, fit: BoxFit.contain, gaplessPlayback: true),
              Positioned(
                top: YkSpacing.sm,
                left: YkSpacing.sm,
                child: _Pastille(
                  couleur: _enregistre ? YkColors.error : YkColors.fondSombre.withValues(alpha: 0.7),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_enregistre) ...[
                        Icon(Icons.circle, size: 8, color: blanc),
                        SizedBox(width: YkSpacing.xxs),
                      ],
                      Text(
                        _enregistre
                            ? '${formaterDureeVocapic(_chrono.elapsedMilliseconds)} / ${formaterDureeVocapic(_dureeMax.inMilliseconds)}'
                            : 'Image ${sequences.length + 1}',
                        style: YkTypography.caption(context).copyWith(color: blanc),
                      ),
                    ],
                  ),
                ),
              ),
              if (_enregistre)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: ColoredBox(
                    color: YkColors.fondSombre.withValues(alpha: 0.55),
                    child: SizedBox(height: 56, child: _Niveaux(niveaux: _niveaux, couleur: blanc)),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _zoneMicro(BuildContext context) {
    final texte = _enregistre ? 'Relâchez pour ajouter l’image' : 'Maintenez pour parler';
    return Padding(
      padding: EdgeInsets.fromLTRB(YkSpacing.md, YkSpacing.sm, YkSpacing.md, YkSpacing.xs),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            texte,
            style: YkTypography.label(
              context,
            ).copyWith(color: _enregistre ? YkColors.error : YkColors.textSecondary(context)),
          ),
          SizedBox(height: YkSpacing.xs),
          Row(
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: YkIconButton(
                    icon: Icons.flip_camera_ios_outlined,
                    label: "Changer d'image",
                    onPressed: _enregistre ? null : () => setState(() => _image = null),
                  ),
                ),
              ),
              _boutonMicro(context),
              Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: Text(
                    '1 min max.',
                    style: YkTypography.caption(context).copyWith(color: YkColors.textTertiary(context)),
                  ),
                ),
              ),
            ],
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
            dimension: 92,
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox.square(
                  dimension: 90,
                  child: CircularProgressIndicator(
                    value: _enregistre ? progression.clamp(0.0, 1.0) : 0,
                    strokeWidth: 3,
                    color: couleur,
                    backgroundColor: couleur.withValues(alpha: 0.16),
                  ),
                ),
                AnimatedScale(
                  scale: _enregistre ? 1.1 : 1,
                  duration: const Duration(milliseconds: 120),
                  child: CircleAvatar(
                    radius: 34,
                    backgroundColor: couleur,
                    child: Icon(
                      _enregistre ? Icons.graphic_eq_rounded : Icons.mic_rounded,
                      size: 32,
                      color: YkColors.textOnPrimary,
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

  /// Les images déjà commentées, dans l'ordre de lecture.
  Widget _bande(BuildContext context, List<SequenceVocapic> sequences) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(YkSpacing.md, YkSpacing.xs, YkSpacing.md, 0),
          child: Text(
            'Votre PicVoice · ${resumeVocapic(sequences)}',
            style: YkTypography.caption(context).copyWith(color: YkColors.textSecondary(context)),
          ),
        ),
        SizedBox(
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
        ),
      ],
    );
  }

  Widget _fin(BuildContext context, List<SequenceVocapic> sequences) {
    return Padding(
      padding: EdgeInsets.fromLTRB(YkSpacing.md, YkSpacing.xs, YkSpacing.md, YkSpacing.md),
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

/// Grande tuile plate « Galerie » / « Appareil photo ».
class _TuileSource extends StatelessWidget {
  const _TuileSource({required this.icone, required this.label, required this.onTap});

  final IconData icone;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: YkColors.surfaceVariant(context),
      borderRadius: BorderRadius.circular(YkRadius.lg),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: YkSpacing.lg),
          child: Column(
            children: [
              Icon(icone, size: 34, color: YkColors.accent(context)),
              SizedBox(height: YkSpacing.xs),
              Text(label, style: YkTypography.label(context).copyWith(color: YkColors.textPrimary(context))),
            ],
          ),
        ),
      ),
    );
  }
}

/// Une étape du mode d'emploi.
class _Etape extends StatelessWidget {
  const _Etape({required this.numero, required this.texte});

  final int numero;
  final String texte;

  @override
  Widget build(BuildContext context) {
    final accent = YkColors.accent(context);
    return Padding(
      padding: EdgeInsets.only(bottom: YkSpacing.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 12,
            backgroundColor: accent.withValues(alpha: 0.14),
            child: Text('$numero', style: YkTypography.caption(context).copyWith(color: accent)),
          ),
          SizedBox(width: YkSpacing.sm),
          Expanded(
            child: Text(
              texte,
              style: YkTypography.bodySm(context).copyWith(color: YkColors.textSecondary(context)),
            ),
          ),
        ],
      ),
    );
  }
}

/// Petite étiquette arrondie posée sur l'image.
class _Pastille extends StatelessWidget {
  const _Pastille({required this.couleur, required this.child});

  final Color couleur;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: couleur,
      shape: const StadiumBorder(),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: YkSpacing.sm, vertical: YkSpacing.xxs),
        child: child,
      ),
    );
  }
}

/// Niveau de la voix en direct : barres verticales, les plus récentes à
/// droite.
class _Niveaux extends StatelessWidget {
  const _Niveaux({required this.niveaux, required this.couleur});

  final List<double> niveaux;
  final Color couleur;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: YkSpacing.md, vertical: YkSpacing.xs),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          for (final n in niveaux)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 1.5),
              child: SizedBox(
                width: 3,
                height: 4 + n * 34,
                child: ColoredBox(color: couleur),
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
