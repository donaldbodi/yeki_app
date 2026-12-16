// lib/widgets/vocapic/lecteur_vocapic.dart
//
// Lecture d'un Vocapic en plein écran : le commentaire audio de chaque
// image est joué à la suite, et l'image n'est visible que pendant le sien.

import 'dart:async';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';

import 'package:yeki/core/design/components/components.dart';
import 'package:yeki/core/design/tokens/tokens.dart';
import 'package:yeki/core/network/api_client.dart';
import 'package:yeki/models/vocapic_models.dart';
import 'package:yeki/services/images_hors_ligne.dart';

/// Ouvre le lecteur, au-dessus de tout (formulaires compris).
Future<void> lireVocapic(BuildContext context, List<SequenceVocapic> sequences) {
  final accent = YkColors.accent(context);
  return showGeneralDialog<void>(
    context: context,
    barrierColor: Colors.black,
    transitionDuration: const Duration(milliseconds: 200),
    transitionBuilder: (_, animation, _, child) => FadeTransition(opacity: animation, child: child),
    pageBuilder: (_, _, _) => _LecteurVocapic(sequences: sequences, accent: accent),
  );
}

ImageProvider imageDeSequence(SequenceVocapic sequence) {
  final octets = sequence.image;
  return octets != null ? MemoryImage(octets) : imageReseau(sequence.imageUrl!);
}

/// Vocapic au repos dans un message : les images restent masquées tant que
/// la lecture n'est pas lancée.
class CarteVocapic extends StatelessWidget {
  const CarteVocapic({super.key, required this.sequences});

  final List<SequenceVocapic> sequences;

  @override
  Widget build(BuildContext context) {
    final accent = YkColors.accent(context);
    return Semantics(
      button: true,
      label: 'Lire le Vocapic, ${resumeVocapic(sequences)}',
      excludeSemantics: true,
      child: Material(
        color: accent.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(YkRadius.md),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => lireVocapic(context, sequences),
          child: Padding(
            padding: EdgeInsets.all(YkSpacing.sm),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 20,
                  backgroundColor: accent,
                  child: Icon(Icons.play_arrow_rounded, color: YkColors.onAccent(context)),
                ),
                SizedBox(width: YkSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Vocapic',
                        style: YkTypography.label(
                          context,
                        ).copyWith(color: YkColors.textPrimary(context)),
                      ),
                      Text(
                        resumeVocapic(sequences),
                        style: YkTypography.caption(
                          context,
                        ).copyWith(color: YkColors.textSecondary(context)),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.image_rounded, size: 18, color: accent),
                SizedBox(width: YkSpacing.xxs),
                Icon(Icons.graphic_eq_rounded, size: 18, color: accent),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LecteurVocapic extends StatefulWidget {
  const _LecteurVocapic({required this.sequences, required this.accent});

  final List<SequenceVocapic> sequences;
  final Color accent;

  @override
  State<_LecteurVocapic> createState() => _LecteurVocapicState();
}

class _LecteurVocapicState extends State<_LecteurVocapic> with WidgetsBindingObserver {
  final AudioPlayer _player = AudioPlayer();
  final List<StreamSubscription<dynamic>> _abonnements = [];
  final Map<int, Future<Uint8List>> _audios = {};

  int _index = 0;

  /// Change à chaque lancement : une préparation devenue inutile (l'élève est
  /// passé à l'image suivante) ne doit plus rien jouer.
  int _lancement = 0;
  bool _pret = false;
  bool _enPause = false;
  bool _termine = false;
  bool _erreur = false;
  Duration _position = Duration.zero;

  SequenceVocapic get _sequence => widget.sequences[_index];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _abonnements
      ..add(
        _player.onPositionChanged.listen((p) {
          if (mounted && _pret) setState(() => _position = p);
        }),
      )
      ..add(_player.onPlayerComplete.listen((_) => _suivante()));
    WidgetsBinding.instance.addPostFrameCallback((_) => _lire(0));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    for (final a in _abonnements) {
      a.cancel();
    }
    _player.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && _pret && !_enPause) _basculerPause();
  }

  /// Le son est téléchargé en entier avant lecture : le serveur ne gère pas
  /// la lecture partielle dont les lecteurs iOS ont besoin.
  Future<Uint8List> _audio(int i) {
    return _audios[i] ??= () async {
      final sequence = widget.sequences[i];
      final local = sequence.audio;
      if (local != null) return local;
      final reponse = await ApiClient().downloadStream(sequence.audioUrl!);
      final octets = BytesBuilder(copy: false);
      await for (final morceau in reponse.data!.stream) {
        octets.add(morceau);
      }
      return octets.takeBytes();
    }();
  }

  Future<void> _chargerImage(int i) async {
    Object? echec;
    await precacheImage(
      imageDeSequence(widget.sequences[i]),
      context,
      onError: (e, _) => echec = e,
    );
    if (echec != null) throw echec!;
  }

  Future<void> _lire(int i) async {
    final lancement = ++_lancement;
    bool perime() => !mounted || lancement != _lancement;
    if (!mounted) return;
    setState(() {
      _index = i;
      _pret = false;
      _enPause = false;
      _termine = false;
      _erreur = false;
      _position = Duration.zero;
    });
    try {
      await _player.stop();
      if (perime()) return;
      final resultats = await Future.wait<Object?>([_audio(i), _chargerImage(i)]);
      if (perime()) return;
      await _player.play(
        BytesSource(resultats.first! as Uint8List, mimeType: widget.sequences[i].typeAudio),
      );
      if (perime()) return;
      setState(() => _pret = true);
      // Prépare la suite pour un enchaînement sans attente.
      if (i + 1 < widget.sequences.length) {
        _audio(i + 1).ignore();
        _chargerImage(i + 1).ignore();
      }
    } catch (e) {
      debugPrint('LecteurVocapic : $e');
      _audios.remove(i);
      if (!perime()) setState(() => _erreur = true);
    }
  }

  void _suivante() {
    if (!mounted) return;
    if (_index + 1 < widget.sequences.length) {
      _lire(_index + 1);
    } else {
      _lancement++;
      _player.stop();
      setState(() {
        _termine = true;
        _pret = false;
      });
    }
  }

  void _precedente() {
    final debut = _position < const Duration(seconds: 2);
    _lire(debut && _index > 0 ? _index - 1 : _index);
  }

  Future<void> _basculerPause() async {
    if (!_pret) return;
    final pause = !_enPause;
    setState(() => _enPause = pause);
    pause ? await _player.pause() : await _player.resume();
  }

  double _progression(int i) {
    if (_termine || i < _index) return 1;
    if (i > _index) return 0;
    final duree = _sequence.dureeMs;
    return duree <= 0 ? 0 : (_position.inMilliseconds / duree).clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black,
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(YkSpacing.sm, YkSpacing.sm, YkSpacing.sm, 0),
              child: Row(
                children: [
                  for (var i = 0; i < widget.sequences.length; i++)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: LinearProgressIndicator(
                          value: _progression(i),
                          minHeight: 3,
                          color: Colors.white,
                          backgroundColor: Colors.white30,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: EdgeInsets.only(left: YkSpacing.md),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Vocapic · ${_index + 1}/${widget.sequences.length}',
                      style: YkTypography.label(context).copyWith(color: Colors.white),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    color: Colors.white,
                    tooltip: 'Fermer',
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            Expanded(child: _zoneCentrale(context)),
            _commandes(),
          ],
        ),
      ),
    );
  }

  Widget _zoneCentrale(BuildContext context) {
    if (_erreur) {
      return _message(context, 'Lecture impossible. Vérifiez votre connexion.', 'Réessayer', () {
        _lire(_index);
      });
    }
    if (_termine) return _message(context, 'Vocapic terminé', 'Revoir', () => _lire(0));
    if (!_pret) {
      return const Center(
        child: YkProgress(shape: YkProgressShape.circular, color: Colors.white),
      );
    }
    return GestureDetector(
      onTap: _basculerPause,
      child: Stack(
        fit: StackFit.expand,
        children: [
          InteractiveViewer(
            child: Image(image: imageDeSequence(_sequence), fit: BoxFit.contain),
          ),
          if (_enPause)
            const IgnorePointer(
              child: Center(
                child: Icon(Icons.play_circle_fill_rounded, size: 72, color: Colors.white70),
              ),
            ),
        ],
      ),
    );
  }

  Widget _message(BuildContext context, String texte, String action, VoidCallback onAction) {
    return Center(
      child: Padding(
        padding: EdgeInsets.all(YkSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              texte,
              textAlign: TextAlign.center,
              style: YkTypography.bodyMd(context).copyWith(color: Colors.white),
            ),
            SizedBox(height: YkSpacing.md),
            YkButton(
              label: action,
              icon: Icons.replay_rounded,
              color: widget.accent,
              onPressed: onAction,
            ),
          ],
        ),
      ),
    );
  }

  Widget _commandes() {
    return Padding(
      padding: EdgeInsets.all(YkSpacing.md),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          YkIconButton(
            icon: Icons.skip_previous_rounded,
            label: 'Image précédente',
            variant: YkIconButtonVariant.glass,
            onPressed: _termine ? null : _precedente,
          ),
          YkIconButton(
            icon: _enPause || !_pret ? Icons.play_arrow_rounded : Icons.pause_rounded,
            label: _enPause ? 'Reprendre' : 'Pause',
            variant: YkIconButtonVariant.glass,
            iconSize: 28,
            onPressed: _pret ? _basculerPause : null,
          ),
          YkIconButton(
            icon: Icons.skip_next_rounded,
            label: 'Image suivante',
            variant: YkIconButtonVariant.glass,
            onPressed: _termine ? null : _suivante,
          ),
        ],
      ),
    );
  }
}
