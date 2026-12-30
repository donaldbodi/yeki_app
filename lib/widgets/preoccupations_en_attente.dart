// lib/widgets/preoccupations_en_attente.dart
//
// Préoccupations gardées sur l'appareil : modifier, envoyer une à une ou
// toutes ensemble, supprimer. Invisible quand il n'y en a pas.

import 'package:flutter/material.dart' hide Text;
import 'package:yeki/core/i18n/texte.dart';

import 'package:yeki/core/design/components/components.dart';
import 'package:yeki/core/design/tokens/tokens.dart';
import 'package:yeki/core/network/api_exception.dart';
import 'package:yeki/models/vocapic_models.dart';
import 'package:yeki/services/brouillons_preoccupation_service.dart';
import 'package:yeki/widgets/forum_style.dart';

class PreoccupationsEnAttente extends StatefulWidget {
  const PreoccupationsEnAttente({
    super.key,
    required this.coursId,
    required this.onModifier,
    required this.onEnvoyees,
  });

  final int? coursId;
  final ValueChanged<BrouillonPreoccupation> onModifier;

  /// Appelé après un ou plusieurs envois réussis.
  final VoidCallback onEnvoyees;

  @override
  State<PreoccupationsEnAttente> createState() => _PreoccupationsEnAttenteState();
}

class _PreoccupationsEnAttenteState extends State<PreoccupationsEnAttente> {
  List<BrouillonPreoccupation> _brouillons = const [];
  final Set<int> _enCours = {};

  @override
  void initState() {
    super.initState();
    BrouillonsPreoccupationService.version.addListener(_charger);
    _charger();
  }

  @override
  void dispose() {
    BrouillonsPreoccupationService.version.removeListener(_charger);
    super.dispose();
  }

  Future<void> _charger() async {
    try {
      final liste = await BrouillonsPreoccupationService.lister(coursId: widget.coursId);
      if (mounted) setState(() => _brouillons = liste);
    } catch (e) {
      debugPrint('PreoccupationsEnAttente._charger : $e');
    }
  }

  Future<void> _envoyer(List<BrouillonPreoccupation> liste) async {
    setState(() => _enCours.addAll(liste.map((b) => b.id)));
    var envoyees = 0;
    var differees = 0;
    String? erreur;
    // Une par une, dans l'ordre de rédaction ; un refus n'arrête pas les suivantes.
    for (final b in liste.reversed) {
      try {
        final question = await BrouillonsPreoccupationService.envoyer(b);
        question == null ? differees++ : envoyees++;
      } on ApiException catch (e) {
        erreur = e.message;
        if (e.isNetworkError) break;
      } catch (e) {
        debugPrint('PreoccupationsEnAttente._envoyer : $e');
        erreur = "L'envoi a échoué. Réessayez.";
      }
    }
    if (!mounted) return;
    setState(() => _enCours.removeAll(liste.map((b) => b.id)));
    if (erreur != null) {
      final reste = liste.length - envoyees - differees;
      YkSnack.error(
        context,
        liste.length == 1
            ? erreur
            : '$reste préoccupation${reste > 1 ? 's' : ''} non envoyée${reste > 1 ? 's' : ''} : $erreur',
      );
    } else if (differees > 0) {
      YkSnack.info(context, 'Pas de connexion : envoi automatique dès le retour du réseau.');
    } else {
      YkSnack.success(
        context,
        envoyees > 1 ? '$envoyees préoccupations envoyées' : 'Préoccupation envoyée',
      );
    }
    if (envoyees > 0) widget.onEnvoyees();
  }

  Future<void> _supprimer(BrouillonPreoccupation b) async {
    final ok = await YkDialog.confirm(
      context: context,
      title: 'Supprimer cette préoccupation ?',
      message: "Elle n'a pas été envoyée et sera définitivement effacée de cet appareil.",
    );
    if (ok != true) return;
    try {
      await BrouillonsPreoccupationService.supprimer(b.id);
    } catch (_) {
      if (mounted) YkSnack.error(context, 'La suppression a échoué.');
    }
  }

  String _medias(BrouillonPreoccupation b) => [
    if (b.image != null) 'Image',
    if (b.audio != null) 'Audio',
    if (b.vocapic.isNotEmpty) 'PicVoice (${resumeVocapic(b.vocapic)})',
  ].join(' · ');

  @override
  Widget build(BuildContext context) {
    if (_brouillons.isEmpty) return const SizedBox.shrink();
    final accent = YkColors.accent(context);
    final occupe = _enCours.isNotEmpty;
    return Padding(
      padding: EdgeInsets.fromLTRB(YkSpacing.md, YkSpacing.xs, YkSpacing.md, YkSpacing.xs),
      child: YkCard(
        variant: YkCardVariant.outlined,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.schedule_send_rounded, size: 18, color: accent),
                SizedBox(width: YkSpacing.xs),
                Expanded(
                  child: Text(
                    'En attente (${_brouillons.length})',
                    style: YkTypography.label(
                      context,
                    ).copyWith(color: YkColors.textPrimary(context)),
                  ),
                ),
                if (_brouillons.length > 1)
                  YkButton(
                    label: 'Tout envoyer',
                    size: YkButtonSize.sm,
                    isLoading: occupe,
                    onPressed: occupe ? null : () => _envoyer(_brouillons),
                  ),
              ],
            ),
            for (final b in _brouillons) _ligne(context, b, occupe),
          ],
        ),
      ),
    );
  }

  Widget _ligne(BuildContext context, BrouillonPreoccupation b, bool occupe) {
    final medias = _medias(b);
    final titreSource = b.contexte.titreSource;
    return Padding(
      padding: EdgeInsets.only(top: YkSpacing.xs),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              onTap: occupe ? null : () => widget.onModifier(b),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (b.texte.isNotEmpty)
                    Text(
                      b.texte,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: YkTypography.bodySm(
                        context,
                      ).copyWith(color: YkColors.textPrimary(context)),
                    ),
                  Text(
                    [
                      sourceLabelCourt(b.contexte.source) +
                          (titreSource.isEmpty ? '' : ' : $titreSource'),
                      if (medias.isNotEmpty) medias,
                    ].join(' · '),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: YkTypography.caption(
                      context,
                    ).copyWith(color: YkColors.textSecondary(context)),
                  ),
                ],
              ),
            ),
          ),
          if (_enCours.contains(b.id))
            Padding(
              padding: EdgeInsets.all(YkSpacing.sm),
              child: const YkProgress(shape: YkProgressShape.circular, size: 20, strokeWidth: 2),
            )
          else ...[
            YkIconButton(
              icon: Icons.delete_outline_rounded,
              label: 'Supprimer',
              onPressed: occupe ? null : () => _supprimer(b),
            ),
            YkIconButton(
              icon: Icons.send_rounded,
              label: 'Envoyer',
              variant: YkIconButtonVariant.tonal,
              onPressed: occupe ? null : () => _envoyer([b]),
            ),
          ],
        ],
      ),
    );
  }
}
