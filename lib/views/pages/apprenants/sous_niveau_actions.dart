// lib/views/pages/apprenants/sous_niveau_actions.dart
//
// Formation découpée en sous-niveaux (Groupe A, Module débutant…) :
// l'apprenant choisit le sien avant d'accéder aux cours ; il ne voit ensuite
// que les cours de son niveau et de ce sous-niveau. Il peut en changer.

import 'package:flutter/material.dart' hide Text;
import 'package:yeki/core/i18n/texte.dart';

import 'package:yeki/core/design/components/components.dart';
import 'package:yeki/core/design/tokens/tokens.dart';
import 'package:yeki/core/network/api_exception.dart';
import 'package:yeki/repositories/formation_repository.dart';

/// Ouvre le choix du sous-niveau ; renvoie `true` si un choix a été
/// enregistré sur le serveur.
Future<bool> choisirSousNiveauFormation(
  BuildContext context, {
  required int departementId,
  required String nomFormation,
  required List<String> sousNiveaux,
  String? actuel,
}) async {
  final choix = await YkSheet.show<String>(
    context: context,
    title: 'Choisissez votre sous-niveau',
    bodyBuilder: (ctx) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '« $nomFormation » est organisée en sous-niveaux. Choisissez celui qui vous '
          'convient : vous verrez ensuite les cours de votre niveau et de ce sous-niveau. '
          'Vous pourrez en changer plus tard.',
          style: YkTypography.bodySm(ctx).copyWith(color: YkColors.textSecondary(ctx)),
        ),
        SizedBox(height: YkSpacing.md),
        for (final s in sousNiveaux) ...[
          YkCard(
            variant: s == actuel ? YkCardVariant.tinted : YkCardVariant.outlined,
            accentColor: s == actuel ? YkColors.accent(ctx) : null,
            onTap: () => Navigator.of(ctx).pop(s),
            semanticLabel: 'Sous-niveau $s',
            child: Row(
              children: [
                Icon(Icons.layers_rounded, color: YkColors.accent(ctx)),
                SizedBox(width: YkSpacing.sm),
                Expanded(
                  child: Text(s, style: YkTypography.label(ctx).copyWith(color: YkColors.textPrimary(ctx))),
                ),
                if (s == actuel)
                  const YkBadge(label: 'Actuel', variant: YkBadgeVariant.label)
                else
                  Icon(Icons.chevron_right_rounded, color: YkColors.textTertiary(ctx)),
              ],
            ),
          ),
          SizedBox(height: YkSpacing.sm),
        ],
      ],
    ),
  );
  if (choix == null || choix == actuel || !context.mounted) return false;
  try {
    await FormationRepository().choisirSousNiveau(departementId, choix);
    if (context.mounted) YkSnack.success(context, 'Sous-niveau « $choix » enregistré.');
    return true;
  } on ApiException catch (e) {
    if (context.mounted) YkSnack.error(context, e.message);
  } catch (_) {
    if (context.mounted) YkSnack.error(context, 'Erreur réseau.');
  }
  return false;
}
