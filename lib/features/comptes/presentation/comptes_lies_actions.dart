// lib/features/comptes/presentation/comptes_lies_actions.dart
//
// Comptes liés d'un apprenant (un compte par niveau, même e-mail,
// téléphone et mot de passe) : choix du compte (connexion, paramètres) et
// passage d'un compte à l'autre.

import 'dart:async';

import 'package:flutter/material.dart';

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
  return YkSheet.show<CompteLie>(
    context: context,
    title: titre,
    bodyBuilder: (ctx) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Votre e-mail et votre numéro sont associés à plusieurs comptes, '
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
    return YkCard(
      variant: compte.actuel ? YkCardVariant.tinted : YkCardVariant.outlined,
      accentColor: compte.actuel ? YkColors.accent(context) : null,
      onTap: compte.actuel ? null : onTap,
      semanticLabel: 'Compte ${compte.username}, ${compte.description}',
      child: Row(
        children: [
          CircleAvatar(
            backgroundColor: YkColors.primary700,
            child: Text(
              compte.niveau.isEmpty ? '?' : compte.niveau.substring(0, 1).toUpperCase(),
              style: YkTypography.label(context).copyWith(color: YkColors.textOnPrimary),
            ),
          ),
          SizedBox(width: YkSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  compte.niveau.isEmpty ? compte.username : compte.niveau,
                  style: YkTypography.h4(context).copyWith(color: YkColors.textPrimary(context)),
                ),
                SizedBox(height: YkSpacing.xxs),
                Text(
                  '@${compte.username}'
                  '${compte.description.isEmpty ? '' : ' · ${[compte.parcours, compte.departement].where((e) => e.isNotEmpty).join(' — ')}'}',
                  style: YkTypography.caption(context).copyWith(color: YkColors.textSecondary(context)),
                ),
              ],
            ),
          ),
          if (compte.actuel)
            const YkBadge(label: 'Actuel', variant: YkBadgeVariant.label)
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

/// Paramètres → « Changer de compte » : liste les comptes liés et bascule.
Future<void> ouvrirChangementDeCompte(BuildContext context) async {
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
    await YkDialog.alert(
      context: context,
      title: 'Un seul compte',
      message: "Vous n'avez pas encore d'autre compte. Changer de niveau crée un "
          'nouveau compte lié à celui-ci, accessible ensuite depuis ici.',
    );
    return;
  }
  final choix = await choisirCompteLie(context, comptes, titre: 'Changer de compte');
  if (choix == null || choix.actuel || !context.mounted) return;
  await basculerVersCompte(context, choix);
}
