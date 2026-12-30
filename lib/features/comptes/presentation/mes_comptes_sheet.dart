// lib/features/comptes/presentation/mes_comptes_sheet.dart
//
// « Mes comptes », comme dans WhatsApp :
// - tous les comptes ajoutés sur cet appareil et les comptes liés (même
//   e-mail : un par niveau, profils enseignants) en une liste ;
// - un geste sur un compte l'ouvre aussitôt, sans ressaisir le mot de passe ;
// - « Retirer » l'enlève de la liste (le compte lui-même n'est pas supprimé) ;
// - « Ajouter un compte » : se connecter à un compte EXISTANT (n'importe
//   lequel, avec son identifiant et son mot de passe) ou en créer un
//   nouveau (profil enseignant, compte d'un nouveau niveau).

import 'dart:async';

import 'package:flutter/material.dart' hide Text;
import 'package:go_router/go_router.dart';
import 'package:yeki/core/i18n/texte.dart';

import 'package:yeki/core/design/components/components.dart';
import 'package:yeki/core/design/tokens/tokens.dart';
import 'package:yeki/core/network/api_exception.dart';
import 'package:yeki/core/router/auth_state.dart';
import 'package:yeki/core/router/route_names.dart';
import 'package:yeki/features/comptes/presentation/comptes_lies_actions.dart';
import 'package:yeki/repositories/auth_repository.dart';
import 'package:yeki/services/comptes_appareil.dart';
import 'package:yeki/services/push_notification_service.dart';

/// Une ligne de la liste « Mes comptes ».
class LigneCompte {
  const LigneCompte({
    required this.id,
    required this.username,
    required this.nom,
    required this.role,
    this.niveau = '',
    this.avatarUrl,
    this.actuel = false,
    this.enAttente = false,
    this.surAppareil = false,
    this.lie = false,
  });

  final int id;
  final String username;
  final String nom;
  final String role;
  final String niveau;
  final String? avatarUrl;
  final bool actuel;

  /// Profil enseignant pas encore validé par l'administration.
  final bool enAttente;

  /// Jeton gardé sur cet appareil.
  final bool surAppareil;

  /// Compte lié au compte ouvert (même e-mail).
  final bool lie;

  String get libelle {
    final r = libelleRole(role);
    return [if (r.isNotEmpty) r, if (niveau.isNotEmpty) niveau].join(' · ');
  }

  static LigneCompte depuisServeur(Map<String, dynamic> c, {bool actuel = false, bool surAppareil = false}) => LigneCompte(
        id: (c['id'] as num).toInt(),
        username: c['username']?.toString() ?? '',
        nom: c['nom']?.toString() ?? c['username']?.toString() ?? '',
        role: c['role']?.toString() ?? '',
        niveau: c['niveau']?.toString() ?? '',
        avatarUrl: c['avatar_url'] as String?,
        actuel: actuel,
        enAttente: c['en_attente'] == true,
        surAppareil: surAppareil,
        lie: !actuel,
      );
}

String libelleRole(String role) => switch (role) {
      'admin' => 'Administrateur général',
      'enseignant_admin' => 'Enseignant administrateur',
      'enseignant_cadre' => 'Enseignant cadre',
      'enseignant_principal' => 'Enseignant principal',
      'enseignant' => 'Enseignant',
      'apprenant' => 'Apprenant',
      'service_client' => 'Service client',
      _ => role,
    };

/// Assemble la liste : compte ouvert d'abord, puis les comptes de l'appareil,
/// puis les comptes liés non masqués. Sans doublon.
List<LigneCompte> assemblerComptes({
  required Map<String, dynamic>? actuel,
  required List<Map<String, dynamic>> lies,
  required List<CompteAppareil> appareil,
  required Set<int> masques,
}) {
  final lignes = <LigneCompte>[];
  final vus = <int>{};
  final idsAppareil = {for (final c in appareil) c.id};
  if (actuel != null && actuel['id'] != null) {
    final l = LigneCompte.depuisServeur(actuel, actuel: true, surAppareil: true);
    lignes.add(l);
    vus.add(l.id);
  }
  final idsLies = {for (final c in lies) (c['id'] as num).toInt()};
  for (final c in appareil) {
    if (!vus.add(c.id)) continue;
    lignes.add(LigneCompte(
      id: c.id,
      username: c.username,
      nom: c.nom,
      role: c.role,
      niveau: c.niveau,
      avatarUrl: c.avatarUrl,
      surAppareil: true,
      lie: idsLies.contains(c.id),
    ));
  }
  for (final c in lies) {
    final id = (c['id'] as num).toInt();
    if (masques.contains(id) || !vus.add(id)) continue;
    lignes.add(LigneCompte.depuisServeur(c, surAppareil: idsAppareil.contains(id)));
  }
  return lignes;
}

class _Etat {
  const _Etat({this.chargement = true, this.lignes = const [], this.enCours});

  final bool chargement;
  final List<LigneCompte> lignes;

  /// Compte en cours d'ouverture.
  final int? enCours;
}

Future<List<LigneCompte>> _chargerLignes() async {
  final jeton = authState.value.token;
  Map<String, dynamic>? actuel;
  var lies = <Map<String, dynamic>>[];
  if (jeton != null && jeton.isNotEmpty) {
    try {
      final etat = await ComptesAppareil.lireAvecJeton(jeton);
      actuel = etat.actuel;
      lies = etat.lies;
      // Compte ouvert avant cette version : gardé sur l'appareil dès maintenant.
      unawaited(ComptesAppareil.memoriserSession(jeton));
    } catch (_) {}
  }
  return assemblerComptes(
    actuel: actuel,
    lies: lies,
    appareil: await ComptesAppareil.liste(),
    masques: await ComptesAppareil.masques(),
  );
}

/// Jeton et rôle d'un compte prêt à être ouvert.
typedef SessionCompte = ({String token, String role});

/// Ouvre la session de [token] ; le routeur renvoie vers l'accueil du compte.
Future<void> _ouvrirSession(String token, String role) async {
  await authState.changerDeSession(token: token, role: role);
  unawaited(PushNotificationService().initialiser());
}

/// Menu → « Changer de compte » : la liste « Mes comptes ».
Future<void> ouvrirMesComptes(BuildContext context) async {
  final etat = ValueNotifier(const _Etat());
  Future<void> recharger() async {
    final lignes = await _chargerLignes();
    etat.value = _Etat(chargement: false, lignes: lignes);
  }

  unawaited(recharger());
  SessionCompte? session;
  var ajouter = false;
  try {
    session = await YkSheet.show<SessionCompte>(
      context: context,
      title: 'Mes comptes',
      bodyBuilder: (ctx) => ValueListenableBuilder<_Etat>(
        valueListenable: etat,
        builder: (c, e, _) {
          if (e.chargement) return const YkSkeleton.list(itemCount: 2);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Touchez un compte pour l\'ouvrir.',
                style: YkTypography.bodySm(c).copyWith(color: YkColors.textSecondary(c)),
              ),
              SizedBox(height: YkSpacing.sm),
              for (final ligne in e.lignes) ...[
                _CarteCompte(
                  ligne: ligne,
                  enCours: e.enCours == ligne.id,
                  onTap: ligne.actuel || e.enCours != null
                      ? null
                      : () async {
                          etat.value = _Etat(chargement: false, lignes: e.lignes, enCours: ligne.id);
                          final session = await _preparer(ctx, ligne);
                          if (session != null && ctx.mounted) {
                            Navigator.of(ctx).pop(session);
                          } else if (ctx.mounted) {
                            etat.value = _Etat(chargement: false, lignes: e.lignes);
                          }
                        },
                  onRetirer: ligne.actuel
                      ? null
                      : () async {
                          final ok = await YkDialog.confirm(
                            context: ctx,
                            title: 'Retirer ce compte ?',
                            message: 'Le compte @${ligne.username} quitte la liste de cet appareil. '
                                "Il n'est pas supprimé : vous pourrez le rajouter avec « Ajouter un compte ».",
                            confirmLabel: 'Retirer',
                            variant: YkDialogVariant.destructive,
                          );
                          if (ok != true) return;
                          if (ligne.lie) {
                            await ComptesAppareil.masquer(ligne.id);
                          } else {
                            await ComptesAppareil.retirer(ligne.id);
                          }
                          await recharger();
                        },
                ),
                SizedBox(height: YkSpacing.sm),
              ],
            ],
          );
        },
      ),
      actionsBuilder: (ctx) => [
        YkButton(
          label: 'Ajouter un compte',
          icon: Icons.person_add_alt_1_rounded,
          variant: YkButtonVariant.secondary,
          onPressed: () {
            ajouter = true;
            Navigator.of(ctx).pop();
          },
        ),
      ],
    );
  } finally {
    etat.dispose();
  }
  if (session != null) {
    await _ouvrirSession(session.token, session.role);
  } else if (ajouter && context.mounted) {
    await ouvrirAjoutCompte(context);
  }
}

/// Prépare [ligne] : jeton gardé sur l'appareil, sinon compte lié (sans mot
/// de passe), sinon reconnexion avec le mot de passe. `null` : pas ouvert.
Future<SessionCompte?> _preparer(BuildContext context, LigneCompte ligne) async {
  if (ligne.enAttente) {
    YkSnack.error(context, "Ce profil attend encore la validation de l'administration.");
    return null;
  }
  try {
    if (ligne.surAppareil) {
      final jeton = await ComptesAppareil.jeton(ligne.id);
      if (jeton != null) {
        try {
          final lu = await ComptesAppareil.lireAvecJeton(jeton);
          final role = lu.actuel['role']?.toString() ?? ligne.role;
          if (lu.actuel['en_attente'] == true) {
            if (context.mounted) YkSnack.error(context, "Ce profil attend encore la validation de l'administration.");
            return null;
          }
          return (token: jeton, role: role);
        } on ApiException catch (e) {
          if (e.statusCode != 401 && e.statusCode != 403) rethrow;
          // Session expirée (mot de passe changé, déconnexion ailleurs).
        }
      }
    }
    if (ligne.lie) {
      final resultat = await AuthRepository().changerCompte(ligne.id);
      return (token: resultat.token, role: resultat.role);
    }
    if (!context.mounted) return null;
    return await _seConnecter(context, identifiantInitial: ligne.username, titre: 'Reconnexion à @${ligne.username}');
  } on ApiException catch (e) {
    if (context.mounted) YkSnack.error(context, e.message);
  } catch (_) {
    if (context.mounted) YkSnack.error(context, 'Erreur réseau.');
  }
  return null;
}

/// « Ajouter un compte » : compte existant ou nouveau compte.
Future<void> ouvrirAjoutCompte(BuildContext context) async {
  final role = authState.value.role ?? '';
  final enseignant = role.startsWith('enseignant') || role == 'admin';
  final choix = await YkSheet.show<String>(
    context: context,
    title: 'Ajouter un compte',
    bodyBuilder: (ctx) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _OptionAjout(
          icon: Icons.login_rounded,
          titre: 'Se connecter à un compte existant',
          detail: "Ajoutez n'importe quel compte Yéki avec son identifiant et son mot de passe.",
          onTap: () => Navigator.of(ctx).pop('existant'),
        ),
        SizedBox(height: YkSpacing.sm),
        if (enseignant)
          _OptionAjout(
            icon: Icons.school_outlined,
            titre: 'Créer un nouveau profil enseignant',
            detail: 'Profil enseignant secondaire, même e-mail et mot de passe, utilisable après validation.',
            onTap: () => Navigator.of(ctx).pop('enseignant'),
          ),
        if (role == 'apprenant')
          _OptionAjout(
            icon: Icons.trending_up_rounded,
            titre: "Créer le compte d'un nouveau niveau",
            detail: "Nouveau compte lié à celui-ci ; l'ancien reste intact.",
            onTap: () => Navigator.of(ctx).pop('niveau'),
          ),
      ],
    ),
  );
  if (!context.mounted) return;
  switch (choix) {
    case 'existant':
      final session = await _seConnecter(context);
      if (session != null) await _ouvrirSession(session.token, session.role);
    case 'enseignant':
      await ajouterProfilEnseignant(context);
    case 'niveau':
      unawaited(context.pushNamed(AppRoute.changerNiveau));
  }
}

/// Connexion à un compte existant (ou reconnexion) sans quitter la session
/// ouverte tant que l'identifiant et le mot de passe ne sont pas validés.
/// Renvoie la session à ouvrir (`null` : annulé ou déjà ouvert).
Future<SessionCompte?> _seConnecter(BuildContext context, {String identifiantInitial = '', String titre = 'Ajouter un compte existant'}) async {
  final ident = TextEditingController(text: identifiantInitial);
  final mdp = TextEditingController();
  final erreur = ValueNotifier<String?>(null);
  final occupe = ValueNotifier<bool>(false);
  try {
    final resultat = await YkSheet.show<SessionCompte>(
      context: context,
      title: titre,
      bodyBuilder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          YkTextField(
            controller: ident,
            label: "E-mail, téléphone ou nom d'utilisateur",
            prefixIcon: Icons.person_outline_rounded,
            autofocus: identifiantInitial.isEmpty,
          ),
          SizedBox(height: YkSpacing.sm),
          YkTextField(
            controller: mdp,
            label: 'Mot de passe',
            type: YkTextFieldType.password,
            prefixIcon: Icons.lock_outline_rounded,
            autofocus: identifiantInitial.isNotEmpty,
          ),
          ValueListenableBuilder<String?>(
            valueListenable: erreur,
            builder: (c, message, _) => message == null
                ? const SizedBox.shrink()
                : Padding(
                    padding: EdgeInsets.only(top: YkSpacing.xs),
                    child: Text(message, style: YkTypography.caption(c).copyWith(color: YkColors.error)),
                  ),
          ),
        ],
      ),
      actionsBuilder: (ctx) => [
        ValueListenableBuilder<bool>(
          valueListenable: occupe,
          builder: (c, enCours, _) => YkButton(
            label: 'Se connecter',
            icon: Icons.login_rounded,
            isLoading: enCours,
            onPressed: enCours
                ? null
                : () async {
                    final identifiant = ident.text.trim();
                    final motDePasse = mdp.text.trim();
                    if (identifiant.isEmpty || motDePasse.isEmpty) {
                      erreur.value = 'Saisissez l\'identifiant et le mot de passe.';
                      return;
                    }
                    occupe.value = true;
                    erreur.value = null;
                    try {
                      var r = await AuthRepository().login(identifiant: identifiant, password: motDePasse);
                      if (r.choixCompte) {
                        if (!ctx.mounted) return;
                        final compte = await choisirCompteLie(ctx, r.comptes);
                        if (compte == null) return;
                        r = await AuthRepository().login(identifiant: identifiant, password: motDePasse, compteId: compte.id);
                      }
                      if (ctx.mounted) Navigator.of(ctx).pop((token: r.token, role: r.role));
                    } on ApiException catch (e) {
                      erreur.value = e.message;
                    } catch (_) {
                      erreur.value = 'Erreur réseau.';
                    } finally {
                      occupe.value = false;
                    }
                  },
          ),
        ),
      ],
    );
    if (resultat == null) return null;
    if (resultat.token == authState.value.token) {
      if (context.mounted) YkSnack.success(context, 'Ce compte est déjà ouvert.');
      return null;
    }
    return resultat;
  } finally {
    ident.dispose();
    mdp.dispose();
    erreur.dispose();
    occupe.dispose();
  }
}

class _OptionAjout extends StatelessWidget {
  const _OptionAjout({required this.icon, required this.titre, required this.detail, required this.onTap});

  final IconData icon;
  final String titre;
  final String detail;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return YkCard(
      variant: YkCardVariant.outlined,
      onTap: onTap,
      child: Row(
        children: [
          YkIconTile(icon: icon, color: YkColors.accent(context)),
          SizedBox(width: YkSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(titre, style: YkTypography.label(context).copyWith(color: YkColors.textPrimary(context))),
                SizedBox(height: YkSpacing.xxs),
                Text(detail, style: YkTypography.caption(context).copyWith(color: YkColors.textSecondary(context))),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: YkColors.textTertiary(context)),
        ],
      ),
    );
  }
}

class _CarteCompte extends StatelessWidget {
  const _CarteCompte({required this.ligne, required this.enCours, this.onTap, this.onRetirer});

  final LigneCompte ligne;
  final bool enCours;
  final VoidCallback? onTap;
  final VoidCallback? onRetirer;

  @override
  Widget build(BuildContext context) {
    final details = ['@${ligne.username}', if (ligne.libelle.isNotEmpty) ligne.libelle].join(' · ');
    return YkCard(
      variant: ligne.actuel ? YkCardVariant.tinted : YkCardVariant.outlined,
      accentColor: ligne.actuel ? YkColors.accent(context) : null,
      onTap: onTap,
      semanticLabel: 'Compte ${ligne.username}${ligne.actuel ? ', ouvert' : ''}'
          '${ligne.enAttente ? ', en attente de validation' : ''}',
      child: Row(
        children: [
          YkAvatar(imageUrl: ligne.avatarUrl, fallbackText: ligne.nom, size: YkAvatarSize.md),
          SizedBox(width: YkSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  ligne.nom,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: YkTypography.label(context).copyWith(color: YkColors.textPrimary(context)),
                ),
                SizedBox(height: YkSpacing.xxs),
                Text(
                  details,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: YkTypography.caption(context).copyWith(color: YkColors.textSecondary(context)),
                ),
              ],
            ),
          ),
          if (enCours)
            const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2))
          else if (ligne.actuel)
            const YkBadge(label: 'Ouvert', variant: YkBadgeVariant.label)
          else if (ligne.enAttente)
            const YkBadge(label: 'En attente', variant: YkBadgeVariant.label),
          if (onRetirer != null && !enCours)
            YkIconButton(icon: Icons.close_rounded, label: 'Retirer de la liste', onPressed: onRetirer),
        ],
      ),
    );
  }
}
