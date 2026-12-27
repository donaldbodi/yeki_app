// lib/features/comptes/presentation/comptes_lies_actions.dart
//
// Comptes liés (même e-mail, téléphone et mot de passe) : un compte par
// niveau pour un apprenant, un compte par profil pour un enseignant.
// Choix du compte (connexion, paramètres), passage d'un compte à l'autre
// et création d'un nouveau profil enseignant.

import 'dart:async';

import 'package:flutter/material.dart' hide Text;
import 'package:yeki/core/i18n/texte.dart';

import 'package:yeki/core/design/components/components.dart';
import 'package:yeki/core/design/tokens/tokens.dart';
import 'package:yeki/core/network/api_exception.dart';
import 'package:yeki/core/router/auth_state.dart';
import 'package:yeki/models/compte_lie.dart';
import 'package:yeki/repositories/auth_repository.dart';
import 'package:yeki/services/push_notification_service.dart';

/// Feuille de choix parmi [comptes]. Renvoie le compte touché, ou `null`.
Future<CompteLie?> choisirCompteLie(
  BuildContext context,
  List<CompteLie> comptes, {
  String titre = 'Choisissez un compte',
}) {
  final enseignant = comptes.any((c) => c.estEnseignant);
  return YkSheet.show<CompteLie>(
    context: context,
    title: titre,
    bodyBuilder: (ctx) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          enseignant
              ? 'Votre e-mail est associé à plusieurs profils. '
                  'Touchez celui que vous voulez utiliser.'
              : 'Votre e-mail et votre numéro sont associés à plusieurs comptes, '
                  'un par niveau. Touchez celui que vous voulez utiliser.',
          style: YkTypography.bodySm(ctx).copyWith(color: YkColors.textSecondary(ctx)),
        ),
        SizedBox(height: YkSpacing.md),
        for (final compte in comptes) ...[
          CarteCompteLie(compte: compte, onTap: () => Navigator.of(ctx).pop(compte)),
          SizedBox(height: YkSpacing.sm),
        ],
      ],
    ),
  );
}

class CarteCompteLie extends StatelessWidget {
  const CarteCompteLie({super.key, required this.compte, this.onTap});

  final CompteLie compte;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final titre = compte.estEnseignant
        ? compte.libelleRole
        : (compte.niveau.isEmpty ? compte.username : compte.niveau);
    final lieu = [compte.parcours, compte.departement].where((e) => e.isNotEmpty).join(' — ');
    final details = [
      '@${compte.username}',
      if (compte.estEnseignant && compte.niveau.isNotEmpty) compte.niveau,
      if (lieu.isNotEmpty) lieu,
    ].join(' · ');
    final touchable = !compte.actuel && !compte.enAttente;
    return YkCard(
      variant: compte.actuel ? YkCardVariant.tinted : YkCardVariant.outlined,
      accentColor: compte.actuel ? YkColors.accent(context) : null,
      onTap: touchable ? onTap : null,
      semanticLabel: 'Compte ${compte.username}, $titre'
          '${compte.enAttente ? ', en attente de validation' : ''}',
      child: Row(
        children: [
          CircleAvatar(
            backgroundColor: YkColors.primary700,
            child: compte.estEnseignant
                ? const Icon(Icons.school_outlined, color: YkColors.textOnPrimary, size: 20)
                : Text(
                    titre.isEmpty ? '?' : titre.substring(0, 1).toUpperCase(),
                    style: YkTypography.label(context).copyWith(color: YkColors.textOnPrimary),
                  ),
          ),
          SizedBox(width: YkSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  titre,
                  style: YkTypography.h4(context).copyWith(color: YkColors.textPrimary(context)),
                ),
                SizedBox(height: YkSpacing.xxs),
                Text(
                  details,
                  style: YkTypography.caption(context).copyWith(color: YkColors.textSecondary(context)),
                ),
              ],
            ),
          ),
          if (compte.actuel)
            const YkBadge(label: 'Actuel', variant: YkBadgeVariant.label)
          else if (compte.enAttente)
            const YkBadge(label: 'En attente', variant: YkBadgeVariant.label)
          else
            Icon(Icons.chevron_right_rounded, color: YkColors.textTertiary(context)),
        ],
      ),
    );
  }
}

/// Ouvre la session du compte lié [compte] (sans ressaisir le mot de
/// passe) ; le routeur renvoie vers l'accueil du compte choisi.
Future<void> basculerVersCompte(BuildContext context, CompteLie compte) async {
  try {
    final resultat = await AuthRepository().changerCompte(compte.id);
    await authState.changerDeSession(token: resultat.token, role: resultat.role);
    unawaited(PushNotificationService().initialiser());
  } on ApiException catch (e) {
    if (context.mounted) YkSnack.error(context, e.message);
  } catch (_) {
    if (context.mounted) YkSnack.error(context, 'Erreur réseau.');
  }
}

/// Paramètres / menu → « Changer de compte » ou « Changer de profil » :
/// liste les comptes liés et bascule.
Future<void> ouvrirChangementDeCompte(BuildContext context, {bool enseignant = false}) async {
  List<CompteLie> comptes;
  try {
    comptes = await AuthRepository().comptesLies();
  } on ApiException catch (e) {
    if (context.mounted) YkSnack.error(context, e.message);
    return;
  } catch (_) {
    if (context.mounted) YkSnack.error(context, 'Erreur réseau.');
    return;
  }
  if (!context.mounted) return;
  if (comptes.length < 2) {
    if (enseignant) {
      final creer = await YkDialog.confirm(
        context: context,
        title: 'Un seul profil',
        message: "Vous n'avez pas encore d'autre profil. Vous pouvez en créer un "
            "(par exemple pour enseigner dans un autre établissement) ; "
            "il sera utilisable après validation par l'administration.",
        confirmLabel: 'Ajouter un profil',
        cancelLabel: 'Fermer',
      );
      if (creer == true && context.mounted) await ajouterProfilEnseignant(context);
      return;
    }
    await YkDialog.alert(
      context: context,
      title: 'Un seul compte',
      message: "Vous n'avez pas encore d'autre compte. Changer de niveau crée un "
          'nouveau compte lié à celui-ci, accessible ensuite depuis ici.',
    );
    return;
  }
  final choix = await choisirCompteLie(
    context,
    comptes,
    titre: enseignant ? 'Changer de profil' : 'Changer de compte',
  );
  if (choix == null || choix.actuel || choix.enAttente || !context.mounted) return;
  await basculerVersCompte(context, choix);
}

/// Crée un profil enseignant supplémentaire (même e-mail et mot de passe),
/// en attente de validation par l'administration.
Future<void> ajouterProfilEnseignant(BuildContext context) async {
  final controleur = TextEditingController();
  final erreur = ValueNotifier<String?>(null);
  final enCours = ValueNotifier<bool>(false);
  try {
    final cree = await YkSheet.show<bool>(
      context: context,
      title: 'Ajouter un profil enseignant',
      bodyBuilder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Le nouveau profil est créé comme enseignant secondaire et garde votre '
            'e-mail et votre mot de passe. Il est utilisable après validation par '
            "l'administration ; vous pourrez ensuite passer de l'un à l'autre sans vous reconnecter.",
            style: YkTypography.bodySm(ctx).copyWith(color: YkColors.textSecondary(ctx)),
          ),
          SizedBox(height: YkSpacing.md),
          YkTextField(
            controller: controleur,
            label: "Nom d'utilisateur du nouveau profil",
            hint: 'ex. : dupont_lycee2',
            autofocus: true,
          ),
          ValueListenableBuilder<String?>(
            valueListenable: erreur,
            builder: (c, message, _) => message == null
                ? const SizedBox.shrink()
                : Padding(
                    padding: EdgeInsets.only(top: YkSpacing.xs),
                    child: Text(
                      message,
                      style: YkTypography.caption(c).copyWith(color: YkColors.error),
                    ),
                  ),
          ),
        ],
      ),
      actionsBuilder: (ctx) => [
        ValueListenableBuilder<bool>(
          valueListenable: enCours,
          builder: (c, occupe, _) => YkButton(
            label: 'Créer le profil',
            icon: Icons.person_add_alt_1_outlined,
            isLoading: occupe,
            onPressed: occupe
                ? null
                : () async {
                    final nom = controleur.text.trim();
                    if (nom.isEmpty) {
                      erreur.value = "Indiquez un nom d'utilisateur.";
                      return;
                    }
                    enCours.value = true;
                    erreur.value = null;
                    try {
                      await AuthRepository().ajouterProfilEnseignant(nom);
                      if (ctx.mounted) Navigator.of(ctx).pop(true);
                    } on ApiException catch (e) {
                      erreur.value = e.message;
                    } catch (_) {
                      erreur.value = 'Erreur réseau.';
                    } finally {
                      enCours.value = false;
                    }
                  },
          ),
        ),
      ],
    );
    if (cree == true && context.mounted) {
      await YkDialog.alert(
        context: context,
        title: 'Profil créé',
        message: "Votre nouveau profil d'enseignant secondaire est en attente de validation par l'administration. "
            'Une fois validé, il apparaîtra dans « Changer de profil » et au moment '
            'de la connexion.',
      );
    }
  } finally {
    controleur.dispose();
    erreur.dispose();
    enCours.dispose();
  }
}
