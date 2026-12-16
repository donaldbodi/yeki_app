// lib/widgets/form_preoccupation_sheet.dart
//
// Refondu en P10.5 (rituel P5.0). Corrige le bug transverse « rien ne
// s'affiche dans le forum après soumission » : `cours_id` n'était ajouté
// au corps POST QUE pour la branche `lecon` — les branches `exercice`/
// `devoir` l'omettaient, alors qu'une question sans `cours_id` n'apparaît
// jamais dans le forum filtré par cours. Corrigé À LA SOURCE dans
// `ForumRepository.creerQuestion` (ajoute `cours_id` dès que `coursId` est
// fourni, indépendamment de `source`), donc corrigé pour ce fichier ET
// pour tout futur appelant du repository.
//
// Navigation post-envoi : le backend renvoie la question créée COMPLÈTE, on
// ouvre directement son détail (`AppRoute.forumQuestionDetail`).
//
// Le formulaire lui-même est partagé avec l'onglet Forum
// (`formulaire_preoccupation.dart`).

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:yeki/core/design/components/components.dart';
import 'package:yeki/core/design/tokens/tokens.dart';
import 'package:yeki/core/router/route_names.dart';
import 'package:yeki/services/brouillons_preoccupation_service.dart';
import 'package:yeki/widgets/formulaire_preoccupation.dart';
import 'package:yeki/widgets/forum_style.dart';

void ouvrirPreoccupation({
  required BuildContext context,
  required String source,
  String contenuPrefill = '',
  int? leconId,
  String? leconTitre,
  int? coursId,
  String? coursTitre,
  int? coursColor,
  int? exerciceId,
  String? exerciceTitre,
  int? devoirId,
  String? devoirTitre,
}) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _PreoccupationSheet(
      contexte: ContextePreoccupation(
        source: source,
        leconId: leconId,
        leconTitre: leconTitre,
        coursId: coursId,
        coursTitre: coursTitre,
        exerciceId: exerciceId,
        exerciceTitre: exerciceTitre,
        devoirId: devoirId,
        devoirTitre: devoirTitre,
      ),
      contenuPrefill: contenuPrefill,
      coursColor: coursColor,
    ),
  );
}

class _PreoccupationSheet extends StatefulWidget {
  const _PreoccupationSheet({
    required this.contexte,
    required this.contenuPrefill,
    this.coursColor,
  });

  final ContextePreoccupation contexte;
  final String contenuPrefill;
  final int? coursColor;

  @override
  State<_PreoccupationSheet> createState() => _PreoccupationSheetState();
}

class _PreoccupationSheetState extends State<_PreoccupationSheet> {
  late final SaisiePreoccupation _saisie = SaisiePreoccupation(
    widget.contexte,
    texteInitial: widget.contenuPrefill,
  );

  @override
  void dispose() {
    _saisie.fermer();
    super.dispose();
  }

  void _surEnvoyee(Map<String, dynamic>? question) {
    _saisie.vider();
    Navigator.pop(context);
    final id = question?['id'] as int?;
    if (id == null) {
      YkSnack.info(context, 'Pas de connexion : envoi automatique dès le retour du réseau.');
      return;
    }
    context.pushNamed(
      AppRoute.forumQuestionDetail,
      pathParameters: {'questionId': id.toString()},
      queryParameters: {if (widget.coursColor != null) 'coursColor': widget.coursColor.toString()},
    );
    YkSnack.success(context, 'Question envoyée au forum !');
  }

  void _surMiseEnAttente() {
    _saisie.vider();
    Navigator.pop(context);
    YkSnack.success(
      context,
      'Gardée dans « En attente », dans le forum du cours : envoyez-la quand vous voulez.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final couleur = sourcePreoccupationCouleur(context, widget.contexte.source);
    final icone = sourcePreoccupationIcone(widget.contexte.source);
    final titreSource = widget.contexte.titreSource;
    final contexteLabel = titreSource.isEmpty ? 'Question libre' : titreSource;

    final feuille = Container(
      decoration: BoxDecoration(
        color: YkColors.surface(context),
        borderRadius: BorderRadius.vertical(top: Radius.circular(YkRadius.xl)),
      ),
      padding: EdgeInsets.only(
        left: YkSpacing.lg,
        right: YkSpacing.lg,
        top: YkSpacing.md,
        bottom: MediaQuery.of(context).viewInsets.bottom + YkSpacing.lg,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: YkColors.border(context),
                  borderRadius: BorderRadius.circular(YkRadius.full),
                ),
              ),
            ),
            SizedBox(height: YkSpacing.lg),
            Row(
              children: [
                CircleAvatar(
                  radius: 20,
                  backgroundColor: couleur.withValues(alpha: 0.12),
                  child: Icon(icone, color: couleur, size: 20),
                ),
                SizedBox(width: YkSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Poser une question',
                        style: YkTypography.h4(
                          context,
                        ).copyWith(color: YkColors.textPrimary(context)),
                      ),
                      if (contexteLabel.isNotEmpty)
                        Text(
                          contexteLabel,
                          style: YkTypography.bodySm(context).copyWith(color: couleur),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                    ],
                  ),
                ),
              ],
            ),
            SizedBox(height: YkSpacing.md),
            FormulairePreoccupation(
              saisie: _saisie,
              onEnvoyee: _surEnvoyee,
              onMiseEnAttente: _surMiseEnAttente,
              autofocus: true,
            ),
            SizedBox(height: YkSpacing.xs),
            Text(
              'Si vous fermez sans envoyer, votre préoccupation reste dans « En attente ».',
              textAlign: TextAlign.center,
              style: YkTypography.caption(context).copyWith(color: YkColors.textTertiary(context)),
            ),
          ],
        ),
      ),
    );
    final accent = widget.coursColor;
    return accent == null ? feuille : YkAccent(couleur: Color(accent), child: feuille);
  }
}
