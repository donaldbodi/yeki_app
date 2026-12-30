// lib/features/comptes/presentation/mon_cursus_page.dart
//
// « Mes départements du cursus » (Paramètres / Profil, apprenants) : un
// apprenant de cursus suit un ou plusieurs départements du MÊME parcours
// et en utilise un à la fois (celui dont les cours s'affichent).
//
// - Utiliser : change le département actif, puis reconnexion. Niveau,
//   abonnements et progression ne changent pas.
// - S'abonner : forfaits propres à chaque département (abonnement
//   conservé quand on passe à un autre département).
// - Retirer : l'apprenant perd tout dans ce département (abonnements
//   compris) — impossible pour le département actif.
// - Ajouter : un autre département du même parcours.

import 'package:flutter/material.dart' hide Text;
import 'package:yeki/core/i18n/texte.dart';
import 'package:yeki/core/network/api_client.dart';

import 'package:yeki/core/design/components/components.dart';
import 'package:yeki/core/design/tokens/tokens.dart';
import 'package:yeki/core/network/api_exception.dart';
import 'package:yeki/core/router/auth_state.dart';
import 'package:yeki/features/paiement/presentation/ouvrir_abonnement.dart';
import 'package:yeki/models/compte_lie.dart';
import 'package:yeki/repositories/formation_repository.dart';

class MonCursusPage extends StatefulWidget {
  const MonCursusPage({super.key});

  @override
  State<MonCursusPage> createState() => _MonCursusPageState();
}

class _MonCursusPageState extends State<MonCursusPage> {
  final _repo = FormationRepository();
  late final ValueNotifier<Future<MonCursus>> _donnees = ValueNotifier(_repo.monCursus());
  final ValueNotifier<int?> _enCours = ValueNotifier(null);

  @override
  void dispose() {
    _donnees.dispose();
    _enCours.dispose();
    super.dispose();
  }

  void _recharger() => _donnees.value = _repo.monCursus();

  Future<void> _action(int departementId, Future<void> Function() action, {String? succes}) async {
    _enCours.value = departementId;
    try {
      await action();
      if (succes != null && mounted) YkSnack.success(context, succes);
      _recharger();
    } on ApiException catch (e) {
      if (mounted) YkSnack.error(context, e.message);
    } catch (_) {
      if (mounted) YkSnack.error(context, 'Erreur réseau.');
    } finally {
      if (mounted) _enCours.value = null;
    }
  }

  Future<void> _utiliser(DepartementCursus dept) async {
    final confirme = await YkDialog.confirm(
      context: context,
      title: 'Utiliser « ${dept.nom} »',
      message: 'Seul le département change : votre niveau, vos abonnements et votre '
          'progression restent tels quels.\n\nL\'application va se relancer : '
          'reconnectez-vous pour appliquer le changement.',
      confirmLabel: 'Changer et me reconnecter',
    );
    if (confirme != true || !mounted) return;
    _enCours.value = dept.id;
    try {
      await _repo.activerDepartementCursus(dept.id);
      await authState.logout();
    } on ApiException catch (e) {
      if (mounted) YkSnack.error(context, e.message);
    } catch (_) {
      if (mounted) YkSnack.error(context, 'Erreur réseau.');
    } finally {
      if (mounted) _enCours.value = null;
    }
  }

  Future<void> _retirer(DepartementCursus dept) async {
    final confirme = await YkDialog.confirm(
      context: context,
      title: 'Retirer « ${dept.nom} »',
      message: 'Vous perdrez tout dans ce département, y compris vos abonnements. '
          'Cette action est irréversible.',
      confirmLabel: 'Retirer',
      variant: YkDialogVariant.destructive,
    );
    if (confirme != true) return;
    await _action(dept.id, () => _repo.retirerDeMaListe(dept.id), succes: 'Département retiré.');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: YkColors.background(context),
      appBar: const YkGradientAppBar(title: 'Mes départements'),
      body: ValueListenableBuilder<Future<MonCursus>>(
        valueListenable: _donnees,
        builder: (context, futur, _) => FutureBuilder<MonCursus>(
          future: futur,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snap.hasError || !snap.hasData) {
              final erreur = snap.error;
              return YkErrorState(
                message: erreur is ApiException ? erreur.message : 'Impossible de charger vos départements.',
                onRetry: _recharger,
              );
            }
            return ValueListenableBuilder<int?>(
              valueListenable: _enCours,
              builder: (context, enCours, _) => _contenu(context, snap.data!, enCours),
            );
          },
        ),
      ),
    );
  }

  Widget _contenu(BuildContext context, MonCursus cursus, int? enCours) {
    if (cursus.parcoursNom == null) {
      return const YkEmptyState(
        icon: Icons.account_tree_outlined,
        title: 'Aucun cursus',
        message: "Votre compte n'est rattaché à aucun cursus (secondaire, université…).",
      );
    }
    return RefreshIndicator(
      onRefresh: () => ApiClient.depuisReseau(() async {
        _recharger();
        await _donnees.value;
      }),
      child: ListView(
        padding: EdgeInsets.all(YkSpacing.md),
        children: [
          YkCard(
            variant: YkCardVariant.tinted,
            child: Row(
              children: [
                Icon(Icons.school_rounded, color: YkColors.accent(context)),
                SizedBox(width: YkSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(cursus.parcoursNom!, style: YkTypography.h4(context).copyWith(color: YkColors.textPrimary(context))),
                      Text(
                        'Niveau : ${cursus.niveau.isEmpty ? 'non défini' : cursus.niveau} — inchangé quand vous changez de département.',
                        style: YkTypography.caption(context).copyWith(color: YkColors.textSecondary(context)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          SizedBox(height: YkSpacing.lg),
          YkSection(
            title: 'Mes départements',
            subtitle: 'Chaque département a ses propres forfaits.',
            child: Column(
              children: [
                for (final dept in cursus.suivis) ...[
                  _carteSuivi(context, dept, enCours),
                  SizedBox(height: YkSpacing.sm),
                ],
              ],
            ),
          ),
          SizedBox(height: YkSpacing.lg),
          YkSection(
            title: 'Ajouter un département',
            subtitle: 'Autres départements de ${cursus.parcoursNom} à votre niveau.',
            child: cursus.disponibles.isEmpty
                ? Text(
                    'Aucun autre département disponible pour le moment.',
                    style: YkTypography.bodySm(context).copyWith(color: YkColors.textSecondary(context)),
                  )
                : Column(
                    children: [
                      for (final dept in cursus.disponibles) ...[
                        _carteDisponible(context, dept, enCours),
                        SizedBox(height: YkSpacing.sm),
                      ],
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _entete(BuildContext context, DepartementCursus dept, {List<Widget> badges = const []}) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(dept.nom, style: YkTypography.h4(context).copyWith(color: YkColors.textPrimary(context))),
              SizedBox(height: YkSpacing.xxs),
              Text(
                '${dept.nbCours} cours à votre niveau',
                style: YkTypography.caption(context).copyWith(color: YkColors.textSecondary(context)),
              ),
            ],
          ),
        ),
        ...badges,
      ],
    );
  }

  Widget _carteSuivi(BuildContext context, DepartementCursus dept, int? enCours) {
    final occupe = enCours != null;
    return YkCard(
      variant: dept.actif ? YkCardVariant.tinted : YkCardVariant.elevated,
      accentColor: dept.actif ? YkColors.accent(context) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _entete(context, dept, badges: [
            if (dept.premium) ...[
              const YkBadge(label: 'Premium', variant: YkBadgeVariant.label, color: YkColors.success),
              SizedBox(width: YkSpacing.xxs),
            ],
            if (dept.actif) const YkBadge(label: 'Actif', variant: YkBadgeVariant.label),
          ]),
          SizedBox(height: YkSpacing.sm),
          Wrap(
            spacing: YkSpacing.xs,
            runSpacing: YkSpacing.xs,
            children: [
              if (!dept.actif)
                YkButton(
                  label: 'Utiliser',
                  icon: Icons.swap_horiz_rounded,
                  size: YkButtonSize.sm,
                  isLoading: enCours == dept.id,
                  isEnabled: !occupe,
                  onPressed: () => _utiliser(dept),
                ),
              if (!dept.premium)
                YkButton(
                  label: "S'abonner",
                  icon: Icons.workspace_premium_rounded,
                  size: YkButtonSize.sm,
                  variant: YkButtonVariant.secondary,
                  isEnabled: !occupe,
                  onPressed: () => ouvrirAbonnementDepartement(context, departementId: dept.id, nom: dept.nom),
                ),
              if (!dept.actif)
                YkButton(
                  label: 'Retirer',
                  icon: Icons.delete_outline_rounded,
                  size: YkButtonSize.sm,
                  variant: YkButtonVariant.ghost,
                  color: YkColors.error,
                  isEnabled: !occupe,
                  onPressed: () => _retirer(dept),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _carteDisponible(BuildContext context, DepartementCursus dept, int? enCours) {
    return YkCard(
      variant: YkCardVariant.outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _entete(context, dept),
          if (dept.description.isNotEmpty) ...[
            SizedBox(height: YkSpacing.xs),
            Text(
              dept.description,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: YkTypography.bodySm(context).copyWith(color: YkColors.textSecondary(context)),
            ),
          ],
          SizedBox(height: YkSpacing.sm),
          Align(
            alignment: Alignment.centerLeft,
            child: YkButton(
              label: 'Ajouter',
              icon: Icons.add_rounded,
              size: YkButtonSize.sm,
              isLoading: enCours == dept.id,
              isEnabled: enCours == null,
              onPressed: () => _action(
                dept.id,
                () => _repo.ajouterDepartementCursus(dept.id),
                succes: '« ${dept.nom} » ajouté. Touchez « Utiliser » pour y passer.',
              ),
            ),
          ),
        ],
      ),
    );
  }
}
