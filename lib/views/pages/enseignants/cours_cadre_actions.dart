// lib/views/pages/enseignants/cours_cadre_actions.dart
//
// Actions de l'enseignant cadre sur un cours de son département : modifier,
// changer d'enseignant principal, supprimer. La suppression est possible
// mais volontairement découragée : elle est irréversible (leçons, devoirs,
// progression des apprenants), affiche ce qui sera perdu et exige de
// recopier le titre exact du cours.

import 'package:flutter/material.dart' hide Text;
import 'package:yeki/core/i18n/texte.dart';

import 'package:yeki/core/design/components/components.dart';
import 'package:yeki/core/design/tokens/tokens.dart';
import 'package:yeki/core/network/api_exception.dart';
import 'package:yeki/repositories/cours_repository.dart';
import 'package:yeki/repositories/dashboard_repository.dart';
import 'package:yeki/views/pages/enseignants/departement_models.dart';
import 'package:yeki/widgets/modifier_cours_sheet.dart';

/// Menu des actions d'un cours ; [onChange] est appelé après toute
/// modification réussie (pour recharger la liste).
Future<void> ouvrirActionsCoursCadre(
  BuildContext context,
  CoursCadreItem cours, {
  required VoidCallback onChange,
}) async {
  final choix = await YkSheet.show<String>(
    context: context,
    title: cours.titre,
    bodyBuilder: (ctx) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        YkButton(
          label: 'Modifier le cours',
          icon: Icons.edit_outlined,
          variant: YkButtonVariant.secondary,
          onPressed: () => Navigator.pop(ctx, 'modifier'),
        ),
        SizedBox(height: YkSpacing.sm),
        YkButton(
          label: "Changer d'enseignant principal",
          icon: Icons.manage_accounts_outlined,
          variant: YkButtonVariant.secondary,
          onPressed: () => Navigator.pop(ctx, 'enseignant'),
        ),
        SizedBox(height: YkSpacing.lg),
        Text(
          'Zone dangereuse',
          style: YkTypography.label(ctx).copyWith(color: YkColors.error),
        ),
        SizedBox(height: YkSpacing.xxs),
        Text(
          'À éviter : la suppression efface définitivement le cours et tout son contenu. '
          'Préférez la modification.',
          style: YkTypography.caption(ctx).copyWith(color: YkColors.textSecondary(ctx)),
        ),
        SizedBox(height: YkSpacing.sm),
        YkButton(
          label: 'Supprimer le cours…',
          icon: Icons.delete_forever_outlined,
          variant: YkButtonVariant.ghost,
          color: YkColors.error,
          onPressed: () => Navigator.pop(ctx, 'supprimer'),
        ),
      ],
    ),
  );
  if (!context.mounted || choix == null) return;
  switch (choix) {
    case 'modifier':
      await showModalBottomSheet<void>(
        context: context,
        useRootNavigator: true,
        backgroundColor: Colors.transparent,
        isScrollControlled: true,
        builder: (_) => ModifierCoursSheet(cours: cours.versFormulaire(), onSuccess: onChange),
      );
    case 'enseignant':
      if (await _changerEnseignantPrincipal(context, cours)) onChange();
    case 'supprimer':
      if (await _supprimerCours(context, cours)) onChange();
  }
}

Future<bool> _changerEnseignantPrincipal(BuildContext context, CoursCadreItem cours) async {
  final repo = DashboardRepository();
  List<Map<String, dynamic>> enseignants;
  try {
    enseignants = await repo.enseignantsListe('principal');
  } catch (_) {
    if (context.mounted) YkSnack.error(context, 'Impossible de charger les enseignants principaux.');
    return false;
  }
  if (!context.mounted) return false;
  if (enseignants.isEmpty) {
    YkSnack.error(context, 'Aucun enseignant principal disponible.');
    return false;
  }

  int? selection = cours.enseignantPrincipalId;
  final valide = await YkSheet.show<bool>(
    context: context,
    title: "Changer d'enseignant principal",
    bodyBuilder: (ctx) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Cours : ${cours.titre}\nActuel : ${cours.enseignantPrincipalNom ?? 'aucun'}',
          style: YkTypography.bodySm(ctx).copyWith(color: YkColors.textSecondary(ctx)),
        ),
        SizedBox(height: YkSpacing.md),
        YkDropdown<int>(
          label: 'Nouvel enseignant principal',
          value: enseignants.any((e) => e['id'] == selection) ? selection : null,
          items: [
            for (final e in enseignants)
              YkDropdownItem(value: e['id'] as int, label: (e['nom'] ?? e['username'] ?? '').toString()),
          ],
          onChanged: (v) => YkSheet.modifier(ctx, () => selection = v),
        ),
      ],
    ),
    actionsBuilder: (ctx) => [
      YkButton(
        label: 'Enregistrer',
        onPressed: selection == null || selection == cours.enseignantPrincipalId
            ? null
            : () => Navigator.pop(ctx, true),
      ),
    ],
  );
  if (valide != true || selection == null || !context.mounted) return false;
  try {
    await repo.changerEnseignantPrincipal(cours.id, selection!);
    if (context.mounted) YkSnack.success(context, 'Enseignant principal mis à jour.');
    return true;
  } on ApiException catch (e) {
    if (context.mounted) YkSnack.error(context, e.message);
  } catch (_) {
    if (context.mounted) YkSnack.error(context, 'Erreur réseau.');
  }
  return false;
}

Future<bool> _supprimerCours(BuildContext context, CoursCadreItem cours) async {
  final repo = CoursRepository();
  Map<String, dynamic> bilan;
  try {
    bilan = await repo.bilanSuppressionCours(cours.id);
  } on ApiException catch (e) {
    if (context.mounted) YkSnack.error(context, e.message);
    return false;
  } catch (_) {
    if (context.mounted) YkSnack.error(context, 'Erreur réseau.');
    return false;
  }
  if (!context.mounted) return false;

  // Premier avertissement, puis saisie du titre exact.
  final continuer = await YkDialog.confirm(
    context: context,
    title: 'Suppression irréversible',
    message:
        'Supprimer « ${cours.titre} » effacera définitivement :\n'
        '• ${bilan['nb_modules'] ?? 0} module(s) et ${bilan['nb_lecons'] ?? 0} leçon(s)\n'
        '• ${bilan['nb_devoirs'] ?? 0} devoir(s) et ${bilan['nb_exercices'] ?? 0} exercice(s)\n'
        '• la progression de ${bilan['nb_apprenants_en_cours'] ?? 0} apprenant(s)\n\n'
        'Rien ne pourra être récupéré. Cette action est fortement déconseillée : '
        'modifiez plutôt le cours ou changez son enseignant principal.',
    confirmLabel: 'Je comprends, continuer',
    cancelLabel: 'Garder le cours',
    variant: YkDialogVariant.destructive,
  );
  if (continuer != true || !context.mounted) return false;

  final saisie = TextEditingController();
  final titre = cours.titre.trim();
  try {
    final confirme = await YkSheet.show<bool>(
      context: context,
      title: 'Confirmer la suppression',
      bodyBuilder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Pour confirmer, recopiez exactement le titre du cours :',
            style: YkTypography.bodySm(ctx).copyWith(color: YkColors.textSecondary(ctx)),
          ),
          SizedBox(height: YkSpacing.xs),
          Text(titre, style: YkTypography.label(ctx).copyWith(color: YkColors.error)),
          SizedBox(height: YkSpacing.sm),
          YkTextField(
            controller: saisie,
            label: 'Titre du cours',
            onChanged: (_) => YkSheet.modifier(ctx, () {}),
          ),
        ],
      ),
      actionsBuilder: (ctx) => [
        YkButton(
          label: 'Supprimer définitivement',
          variant: YkButtonVariant.destructive,
          icon: Icons.delete_forever_outlined,
          onPressed: saisie.text.trim() == titre ? () => Navigator.pop(ctx, true) : null,
        ),
      ],
    );
    if (confirme != true || !context.mounted) return false;
    await repo.supprimerCours(cours.id, confirmation: saisie.text.trim());
    if (context.mounted) YkSnack.success(context, 'Cours « $titre » supprimé définitivement.');
    return true;
  } on ApiException catch (e) {
    if (context.mounted) YkSnack.error(context, e.message);
  } catch (_) {
    if (context.mounted) YkSnack.error(context, 'Erreur réseau.');
  } finally {
    saisie.dispose();
  }
  return false;
}
