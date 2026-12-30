// lib/views/pages/apprenants/mes_departements.dart
//
// « Mes formations » et « Mes prépas concours » : les onglets Formations et
// Prépa concours ouvrent directement la liste choisie par l'apprenant
// (`GET /apprenant/mes-departements/?type=`). Les deux concepts restent
// séparés : un `TypeDepartement` par onglet, jamais de liste commune.
//
// - Liste vide → bouton « Ajouter… » vers le catalogue du profil
//   (`CatalogueFormationsPage` / `CatalogueConcoursPage`).
// - Chaque élément : ouvrir (page des modules), Informations (fiche
//   complète existante), Masquer / Afficher (rien n'est perdu), Retirer
//   (perte des abonnements, confirmée).
// - Ouvrir une formation garde le flux d'accès existant (paiement,
//   demande d'accès pour une formation restreinte).

import 'dart:async';

import 'package:flutter/material.dart' hide Text;
import 'package:yeki/core/i18n/texte.dart';
import 'package:yeki/features/certificats/certificat_formation_carte.dart';
import 'package:yeki/core/network/api_client.dart';
import 'package:go_router/go_router.dart';

import 'package:yeki/core/design/components/components.dart';
import 'package:yeki/core/design/tokens/tokens.dart';
import 'package:yeki/core/network/api_exception.dart';
import 'package:yeki/core/router/route_names.dart';
import 'package:yeki/features/paiement/presentation/paiement_page.dart' show PaiementType;
import 'package:yeki/repositories/formation_repository.dart';
import 'package:yeki/views/pages/apprenants/carte_cours_apprenant.dart';
import 'package:yeki/views/pages/apprenants/formations_models.dart';
import 'package:yeki/views/pages/apprenants/sous_niveau_actions.dart';

/// Formation et prépa concours : deux réalités distinctes de l'application.
enum TypeDepartement {
  formation(
    api: 'formation',
    titreListe: 'Mes formations',
    libelleAjouter: 'Ajouter une formation',
    routeCatalogue: AppRoute.catalogueFormations,
    routeInfos: AppRoute.formationDetail,
    parametreInfos: 'formationId',
    icone: Icons.workspace_premium_rounded,
  ),
  prepa(
    api: 'prepa',
    titreListe: 'Mes prépas concours',
    libelleAjouter: 'Ajouter une prépa concours',
    routeCatalogue: AppRoute.catalogueConcours,
    routeInfos: AppRoute.concoursDetail,
    parametreInfos: 'concoursId',
    icone: Icons.emoji_events_rounded,
  );

  const TypeDepartement({
    required this.api,
    required this.titreListe,
    required this.libelleAjouter,
    required this.routeCatalogue,
    required this.routeInfos,
    required this.parametreInfos,
    required this.icone,
  });

  final String api;
  final String titreListe;
  final String libelleAjouter;
  final String routeCatalogue;
  final String routeInfos;
  final String parametreInfos;
  final IconData icone;

  static TypeDepartement depuis(String? valeur) => valeur == 'prepa' ? prepa : formation;

  bool get estPrepa => this == prepa;

  /// Titre affiché : pour une prépa, le nom du concours s'il existe.
  String titreDe(DepartementItem d) => estPrepa && d.nomConcours.isNotEmpty ? d.nomConcours : d.nom;

  /// Fiche complète existante (À propos / Programme, ou Infos / Débouchés).
  /// [onglet] : 0 = À propos / Infos, 2 = Programme / Débouchés.
  Future<void> ouvrirInfos(BuildContext context, DepartementItem d, {int onglet = 0}) {
    return context.pushNamed(
      routeInfos,
      pathParameters: {parametreInfos: d.id.toString()},
      queryParameters: {'onglet': onglet.toString()},
      extra: d,
    );
  }

  Future<void> ouvrirModules(BuildContext context, DepartementItem d) {
    return context.pushNamed(
      AppRoute.departementModules,
      pathParameters: {'departementId': d.id.toString()},
      queryParameters: {'type': api},
      extra: d,
    );
  }
}

Color couleurDepartement(BuildContext context, String hex) {
  try {
    return Color(int.parse(hex.replaceAll('#', 'FF'), radix: 16));
  } catch (_) {
    return YkColors.accent(context);
  }
}

/// Ouvre un département de ma liste en respectant ses règles d'accès.
///
/// Formation : flux existant (repris tel quel de l'ancienne page
/// Formations) — accessible → modules ; payante → paiement ; restreinte →
/// vérification puis demande d'accès. Prépa concours : la page des modules
/// directement, comme l'ancienne fiche concours (les cours y portent
/// l'accès réel et le paiement reste proposé sur la page).
class AccesDepartement {
  AccesDepartement(this.repo);

  final FormationRepository repo;

  Future<void> ouvrir(BuildContext context, TypeDepartement type, DepartementItem dept) async {
    if (type.estPrepa || dept.estAccessible) {
      await type.ouvrirModules(context, dept);
      return;
    }
    if (dept.prix > 0) {
      await context.pushNamed(
        AppRoute.paiement,
        queryParameters: {
          'type': PaiementType.accesDepartement.name,
          'departementId': dept.id.toString(),
          'titre': dept.nom,
          'montant': dept.prix.toString(),
        },
      );
      return;
    }
    if (dept.accesRestreint != true) {
      await type.ouvrirModules(context, dept);
      return;
    }
    try {
      final acces = await repo.verifierAcces(dept.id);
      if (!context.mounted) return;
      if (acces['acces'] == true) {
        await type.ouvrirModules(context, dept);
      } else if (acces['statut'] == 'en_attente') {
        YkSnack.warning(context, "Votre demande d'accès est en attente de traitement.");
      } else if (acces['statut'] == 'refusee') {
        YkSnack.error(context, 'Accès refusé. Veuillez contacter le service client.');
      } else {
        _demanderAcces(context, dept);
      }
    } on ApiException catch (e) {
      if (context.mounted) YkSnack.error(context, e.message);
    } catch (_) {
      if (context.mounted) YkSnack.error(context, 'Erreur réseau.');
    }
  }

  void _demanderAcces(BuildContext context, DepartementItem dept) {
    final controleur = TextEditingController();
    YkSheet.show<void>(
      context: context,
      title: "Demander l'accès",
      bodyBuilder: (context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Cette formation est à accès restreint. Expliquez brièvement votre demande.',
            style: YkTypography.bodySm(context).copyWith(color: YkColors.textSecondary(context)),
          ),
          SizedBox(height: YkSpacing.md),
          YkTextField(
            controller: controleur,
            type: YkTextFieldType.multiline,
            maxLines: 4,
            hint: 'Expliquez pourquoi vous souhaitez accéder à cette formation…',
          ),
        ],
      ),
      actionsBuilder: (sheetContext) => [
        TextButton(onPressed: () => Navigator.of(sheetContext).pop(), child: const Text('Annuler')),
        YkButton(
          label: 'Envoyer la demande',
          onPressed: () {
            Navigator.of(sheetContext).pop();
            _envoyerDemande(context, dept.id, controleur.text.trim());
          },
        ),
      ],
    );
  }

  Future<void> _envoyerDemande(BuildContext context, int departementId, String message) async {
    try {
      await repo.demanderAcces(departementId, message);
      if (context.mounted) YkSnack.success(context, 'Votre demande a été envoyée au cadre.');
    } on ApiException catch (e) {
      if (context.mounted) YkSnack.error(context, e.message);
    } catch (_) {
      if (context.mounted) YkSnack.error(context, 'Erreur réseau.');
    }
  }
}

// ═══════════════════════════════════════════════════════════════════
// Ma liste
// ═══════════════════════════════════════════════════════════════════

enum _ActionListe { infos, masquer, retirer }

class MesDepartementsPage extends StatefulWidget {
  const MesDepartementsPage({super.key, required this.type});

  final TypeDepartement type;

  @override
  State<MesDepartementsPage> createState() => _MesDepartementsPageState();
}

class _MesDepartementsPageState extends State<MesDepartementsPage> {
  final _repo = FormationRepository();
  late final _acces = AccesDepartement(_repo);

  bool _loading = true;
  bool _enErreur = false;
  List<DepartementItem> _tous = const [];
  String _recherche = '';
  String _filtre = 'Tout';

  static const _filtres = ['Tout', 'En cours', 'Nouveaux', 'Terminés', 'Masqués'];

  TypeDepartement get _type => widget.type;

  @override
  void initState() {
    super.initState();
    _charger();
  }

  Future<void> _charger() async {
    setState(() {
      _loading = _tous.isEmpty;
      _enErreur = false;
    });
    try {
      final liste = await _repo.mesDepartements(_type.api);
      if (!mounted) return;
      setState(() {
        _tous = liste;
        _loading = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _enErreur = _tous.isEmpty;
          _loading = false;
        });
      }
    }
  }

  int get _nbMasques => _tous.where((d) => d.masque).length;

  /// Recherche « pointue » : nom, concours, organisme, domaine, ville,
  /// niveaux, mode… — tout ce que la fiche affiche.
  bool _correspond(DepartementItem d, String q) {
    if (q.isEmpty) return true;
    final champs = [
      d.nom,
      d.nomConcours,
      d.organismeConcours,
      d.niveauxCibles,
      d.domaine,
      d.ville,
      d.dureeFormation,
      d.modeFormationLabel,
      d.certificatDelivre,
      d.description,
      ...d.niveauxAccessibles,
    ];
    return champs.any((c) => c.toLowerCase().contains(q));
  }

  List<DepartementItem> get _affiches {
    final q = _recherche.trim().toLowerCase();
    return _tous.where((d) {
      final matchFiltre = switch (_filtre) {
        'Masqués' => d.masque,
        'En cours' => !d.masque && d.progressionMoyenne > 0 && d.progressionMoyenne < 100,
        'Nouveaux' => !d.masque && d.progressionMoyenne == 0,
        'Terminés' => !d.masque && d.progressionMoyenne >= 100,
        _ => !d.masque,
      };
      return matchFiltre && _correspond(d, q);
    }).toList();
  }

  Future<void> _ouvrirCatalogue() async {
    await context.pushNamed(_type.routeCatalogue);
    if (mounted) _charger();
  }

  Future<void> _ouvrir(DepartementItem dept) async {
    await _acces.ouvrir(context, _type, dept);
    if (mounted) _charger();
  }

  Future<void> _action(DepartementItem dept, _ActionListe action) async {
    switch (action) {
      case _ActionListe.infos:
        await _type.ouvrirInfos(context, dept);
        if (mounted) _charger();
      case _ActionListe.masquer:
        await _masquer(dept, !dept.masque);
      case _ActionListe.retirer:
        await _retirer(dept);
    }
  }

  Future<void> _masquer(DepartementItem dept, bool masque) async {
    try {
      await _repo.masquerDeMaListe(dept.id, masque: masque);
      if (!mounted) return;
      YkSnack.success(
        context,
        masque ? 'Masqué. Retrouvez-le dans le filtre « Masqués ».' : 'De nouveau affiché dans votre liste.',
      );
      _charger();
    } on ApiException catch (e) {
      if (mounted) YkSnack.error(context, e.message);
    }
  }

  Future<void> _retirer(DepartementItem dept) async {
    final confirme = await YkDialog.confirm(
      context: context,
      title: 'Retirer « ${_type.titreDe(dept)} » ?',
      message:
          'Vous perdrez tout ce qui vous lie à ${_type.estPrepa ? 'cette prépa' : 'cette formation'} : '
          'abonnements en cours, accès accordé et demandes d\'accès. '
          'Pour seulement le cacher sans rien perdre, choisissez plutôt « Masquer ».',
      confirmLabel: 'Retirer',
      variant: YkDialogVariant.destructive,
    );
    if (confirme != true) return;
    try {
      await _repo.retirerDeMaListe(dept.id);
      if (!mounted) return;
      YkSnack.success(context, 'Retiré de votre liste.');
      _charger();
    } on ApiException catch (e) {
      if (mounted) YkSnack.error(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: YkColors.background(context),
      body: SafeArea(
        child: _loading
            ? Padding(padding: EdgeInsets.all(YkSpacing.md), child: YkSkeleton.list(itemCount: 4, itemHeight: 110))
            : _enErreur
            ? YkEmptyState(
                icon: Icons.wifi_off_rounded,
                title: 'Impossible de charger votre liste',
                message: 'Vérifiez votre connexion puis réessayez.',
                actionLabel: 'Réessayer',
                onAction: _charger,
              )
            : RefreshIndicator(
                onRefresh: () => ApiClient.depuisReseau(_charger),
                child: ListView(
                  padding: EdgeInsets.all(YkSpacing.md),
                  children: _tous.isEmpty ? _contenuVide(context) : _contenuListe(context),
                ),
              ),
      ),
    );
  }

  Widget _enTete(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            _type.titreListe,
            style: YkTypography.h4(context).copyWith(color: YkColors.textPrimary(context)),
          ),
        ),
        if (_tous.isNotEmpty)
          YkBadge(
            variant: YkBadgeVariant.label,
            label: '${_tous.length - _nbMasques}',
            color: YkColors.accent(context),
          ),
        SizedBox(width: YkSpacing.xxs),
        // Bouton discret, toujours présent, vers le catalogue.
        YkIconButton(
          icon: Icons.add_rounded,
          label: _type.libelleAjouter,
          variant: YkIconButtonVariant.tonal,
          onPressed: _ouvrirCatalogue,
        ),
      ],
    );
  }

  List<Widget> _contenuVide(BuildContext context) {
    return [
      _enTete(context),
      SizedBox(height: YkSpacing.xl),
      YkEmptyState(
        icon: _type.icone,
        title: _type.estPrepa ? 'Aucune prépa concours pour le moment' : 'Aucune formation pour le moment',
        message: _type.estPrepa
            ? 'Ajoutez les concours que vous préparez : ils apparaîtront ici avec leurs modules.'
            : 'Ajoutez les formations qui vous intéressent : elles apparaîtront ici avec leurs modules.',
        actionLabel: _type.libelleAjouter,
        onAction: _ouvrirCatalogue,
      ),
    ];
  }

  List<Widget> _contenuListe(BuildContext context) {
    final affiches = _affiches;
    return [
      _enTete(context),
      SizedBox(height: YkSpacing.sm),
      YkTextField(
        type: YkTextFieldType.search,
        hint: _type.estPrepa ? 'Concours, école, niveau…' : 'Formation, domaine, ville, niveau…',
        onChanged: (v) => setState(() => _recherche = v),
      ),
      SizedBox(height: YkSpacing.sm),
      SizedBox(
        height: 36,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: _filtres.length,
          separatorBuilder: (_, _) => SizedBox(width: YkSpacing.xs),
          itemBuilder: (context, index) {
            final filtre = _filtres[index];
            if (filtre == 'Masqués' && _nbMasques == 0) return const SizedBox.shrink();
            return YkChip(
              label: filtre == 'Masqués' ? 'Masqués ($_nbMasques)' : filtre,
              variant: YkChipVariant.filter,
              selected: _filtre == filtre,
              onSelected: (_) => setState(() => _filtre = filtre),
            );
          },
        ),
      ),
      SizedBox(height: YkSpacing.md),
      if (affiches.isEmpty)
        YkEmptyState(
          icon: Icons.search_off_rounded,
          title: 'Aucun résultat',
          message: _filtre == 'Masqués' ? 'Aucun élément masqué.' : 'Ajustez votre recherche ou vos filtres.',
        )
      else
        for (final dept in affiches) _carte(context, dept),
    ];
  }

  Widget _carte(BuildContext context, DepartementItem dept) {
    final couleur = couleurDepartement(context, dept.couleur);
    final titre = _type.titreDe(dept);
    final progression = dept.progressionMoyenne.clamp(0, 100).toDouble();
    final details = <String>[
      if (_type.estPrepa && dept.nom != titre && dept.nom.isNotEmpty) dept.nom,
      if (!_type.estPrepa) dept.estFormationMetier ? 'Métier' : 'Classique',
      '${dept.nbCours} module${dept.nbCours > 1 ? 's' : ''}',
      if (_type.estPrepa && dept.dateExamen != null) 'Examen ${dept.dateExamen!.toString().substring(0, 10)}',
      if (!_type.estPrepa && dept.modeFormationLabel.isNotEmpty) dept.modeFormationLabel,
    ];
    return Padding(
      padding: EdgeInsets.only(bottom: YkSpacing.sm),
      child: Opacity(
        opacity: dept.masque ? 0.6 : 1,
        child: YkCard(
          accentColor: couleur,
          onTap: () => _ouvrir(dept),
          semanticLabel: 'Ouvrir les modules de $titre',
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(YkRadius.md),
                child: Container(
                  width: 44,
                  height: 44,
                  color: couleur.withValues(alpha: 0.12),
                  alignment: Alignment.center,
                  child: Icon(_type.icone, color: couleur, size: 22),
                ),
              ),
              SizedBox(width: YkSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      titre,
                      style: YkTypography.label(context).copyWith(color: YkColors.textPrimary(context)),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    SizedBox(height: YkSpacing.xxs),
                    Text(
                      details.join(' · '),
                      style: YkTypography.caption(context).copyWith(color: YkColors.textSecondary(context)),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (dept.masque || !dept.estAccessible) ...[
                      SizedBox(height: YkSpacing.xxs),
                      Wrap(
                        spacing: YkSpacing.xxs,
                        children: [
                          if (dept.masque)
                            YkBadge(
                              variant: YkBadgeVariant.label,
                              label: 'Masqué',
                              color: YkColors.textTertiary(context),
                            ),
                          if (!dept.estAccessible)
                            YkBadge(
                              variant: YkBadgeVariant.label,
                              label: dept.accesRestreint ? 'Sur demande' : dept.libellePrix,
                              color: YkColors.warning,
                            ),
                        ],
                      ),
                    ],
                    SizedBox(height: YkSpacing.xs),
                    Row(
                      children: [
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(YkRadius.full),
                            child: LinearProgressIndicator(
                              value: progression / 100,
                              minHeight: 5,
                              backgroundColor: YkColors.border(context),
                              valueColor: AlwaysStoppedAnimation(couleur),
                            ),
                          ),
                        ),
                        SizedBox(width: YkSpacing.xs),
                        Text(
                          '${progression.toStringAsFixed(0)}%',
                          style: YkTypography.caption(context).copyWith(color: YkColors.textSecondary(context)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              YkMenu<_ActionListe>(
                tooltip: 'Options',
                onSelected: (action) => _action(dept, action),
                items: [
                  const YkMenuItem(value: _ActionListe.infos, label: 'Informations', icon: Icons.info_outline_rounded),
                  YkMenuItem(
                    value: _ActionListe.masquer,
                    label: dept.masque ? 'Afficher' : 'Masquer',
                    icon: dept.masque ? Icons.visibility_rounded : Icons.visibility_off_rounded,
                  ),
                  const YkMenuItem(
                    value: _ActionListe.retirer,
                    label: 'Retirer de ma liste',
                    icon: Icons.remove_circle_outline_rounded,
                  ),
                ],
                child: Padding(
                  padding: EdgeInsets.all(YkSpacing.xs),
                  child: Icon(Icons.more_vert_rounded, color: YkColors.textSecondary(context)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// Modules d'une formation / d'une prépa concours
// ═══════════════════════════════════════════════════════════════════

/// Page des modules (même présentation que Cursus), avec un accès discret
/// à la fiche complète (bouton ⓘ et lien « Informations »).
class DepartementModulesPage extends StatefulWidget {
  const DepartementModulesPage({super.key, required this.departementId, required this.type, this.precharge});

  final int departementId;
  final TypeDepartement type;
  final DepartementItem? precharge;

  @override
  State<DepartementModulesPage> createState() => _DepartementModulesPageState();
}

class _DepartementModulesPageState extends State<DepartementModulesPage> {
  final _repo = FormationRepository();

  DepartementItem? _dept;
  bool _loading = true;
  bool _enErreur = false;
  String _recherche = '';

  TypeDepartement get _type => widget.type;

  @override
  void initState() {
    super.initState();
    _charger();
  }

  Future<void> _charger() async {
    setState(() {
      _loading = _dept == null;
      _enErreur = false;
    });
    try {
      // Les cours viennent du détail : ceux de CE département, selon son
      // contexte (formation : tous ; prépa : ceux du niveau de l'apprenant).
      final dept = await _repo.detailApprenant(widget.departementId);
      if (!mounted) return;
      setState(() {
        _dept = dept;
        _loading = false;
      });
      if (dept.doitChoisirSousNiveau && !_choixPropose) {
        _choixPropose = true;
        unawaited(_choisirSousNiveau());
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _enErreur = _dept == null;
          _loading = false;
        });
      }
    }
  }

  bool _choixPropose = false;

  Future<void> _choisirSousNiveau() async {
    final dept = _dept;
    if (dept == null) return;
    final change = await choisirSousNiveauFormation(
      context,
      departementId: dept.id,
      nomFormation: dept.nom,
      sousNiveaux: dept.sousNiveaux,
      actuel: dept.monSousNiveau,
    );
    if (change && mounted) await ApiClient.depuisReseau(_charger);
  }

  List<CoursItem> _coursFiltres(DepartementItem dept) {
    final q = _recherche.trim().toLowerCase();
    if (q.isEmpty) return dept.cours;
    return dept.cours
        .where((c) => c.title.toLowerCase().contains(q) || c.enseignantPrincipal.toLowerCase().contains(q))
        .toList();
  }

  Future<void> _ouvrirInfos({int onglet = 0}) async {
    final dept = _dept ?? widget.precharge;
    if (dept == null) return;
    await _type.ouvrirInfos(context, dept, onglet: onglet);
    if (mounted) _charger();
  }

  @override
  Widget build(BuildContext context) {
    final dept = _dept;
    final titre = dept != null
        ? _type.titreDe(dept)
        : (widget.precharge != null ? _type.titreDe(widget.precharge!) : 'Modules');
    return Scaffold(
      backgroundColor: YkColors.background(context),
      appBar: YkAppBar(
        title: titre,
        actions: [
          YkIconButton(
            icon: Icons.info_outline_rounded,
            label: _type.estPrepa ? 'Informations sur le concours' : 'Informations sur la formation',
            onPressed: _ouvrirInfos,
          ),
        ],
      ),
      body: SafeArea(
        child: _loading
            ? Padding(padding: EdgeInsets.all(YkSpacing.md), child: YkSkeleton.list(itemCount: 4, itemHeight: 120))
            : (_enErreur || dept == null)
            ? YkEmptyState(
                icon: Icons.wifi_off_rounded,
                title: 'Impossible de charger les modules',
                message: 'Vérifiez votre connexion puis réessayez.',
                actionLabel: 'Réessayer',
                onAction: _charger,
              )
            : RefreshIndicator(
                onRefresh: () => ApiClient.depuisReseau(_charger),
                child: ListView(
                  padding: EdgeInsets.all(YkSpacing.md),
                  children: [
                    _resume(context, dept),
                    if (!_type.estPrepa && dept.estCertifiante) CertificatFormationCarte(departementId: dept.id),
                    if (!dept.estAccessible && dept.prix > 0) ...[
                      SizedBox(height: YkSpacing.sm),
                      _bandeauDeblocage(context, dept),
                    ],
                    if (dept.cours.length > 5) ...[
                      SizedBox(height: YkSpacing.sm),
                      YkTextField(
                        type: YkTextFieldType.search,
                        hint: 'Rechercher un module, un enseignant…',
                        onChanged: (v) => setState(() => _recherche = v),
                      ),
                    ],
                    SizedBox(height: YkSpacing.md),
                    if (dept.sousNiveaux.isNotEmpty && !dept.doitChoisirSousNiveau) ...[
                      YkCard(
                        variant: YkCardVariant.filled,
                        child: Row(
                          children: [
                            Icon(Icons.layers_rounded, color: YkColors.accent(context)),
                            SizedBox(width: YkSpacing.sm),
                            Expanded(
                              child: Text(
                                'Sous-niveau : ${dept.monSousNiveau}',
                                style: YkTypography.label(context).copyWith(color: YkColors.textPrimary(context)),
                              ),
                            ),
                            YkButton(
                              label: 'Changer',
                              variant: YkButtonVariant.ghost,
                              size: YkButtonSize.sm,
                              onPressed: _choisirSousNiveau,
                            ),
                          ],
                        ),
                      ),
                      SizedBox(height: YkSpacing.sm),
                    ],
                    if (dept.doitChoisirSousNiveau)
                      YkEmptyState(
                        icon: Icons.layers_rounded,
                        title: 'Choisissez votre sous-niveau',
                        message: 'Cette formation est organisée en sous-niveaux. Choisissez le vôtre pour accéder à ses modules.',
                        actionLabel: 'Choisir mon sous-niveau',
                        onAction: _choisirSousNiveau,
                      )
                    else
                    if (dept.cours.isEmpty)
                      YkEmptyState(
                        icon: Icons.layers_outlined,
                        title: 'Aucun module pour le moment',
                        message: 'Les modules apparaîtront ici dès leur publication.',
                      )
                    else if (_coursFiltres(dept).isEmpty)
                      YkEmptyState(
                        icon: Icons.search_off_rounded,
                        title: 'Aucun module trouvé',
                        message: 'Aucun module ne correspond à « $_recherche ».',
                      )
                    else
                      for (final cours in _coursFiltres(dept))
                        CarteCoursApprenant(cours: cours, estAccessible: dept.estAccessible),
                  ],
                ),
              ),
      ),
    );
  }

  /// Résumé compact + liens discrets vers la fiche complète.
  Widget _resume(BuildContext context, DepartementItem dept) {
    final couleur = couleurDepartement(context, dept.couleur);
    final faits = <(IconData, String)>[
      (Icons.layers_rounded, '${dept.cours.length} module${dept.cours.length > 1 ? 's' : ''}'),
      if (_type.estPrepa) ...[
        if (dept.dateExamen != null) (Icons.calendar_month_rounded, dept.dateExamen!.toString().substring(0, 10)),
        if (dept.placesDisponibles != null) (Icons.event_seat_rounded, '${dept.placesDisponibles} places'),
      ] else ...[
        if (dept.dureeFormation.isNotEmpty) (Icons.schedule_rounded, dept.dureeFormation),
        if (dept.modeFormationLabel.isNotEmpty) (Icons.devices_rounded, dept.modeFormationLabel),
        if (dept.estCertifiante) (Icons.verified_rounded, 'Certifiante'),
      ],
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: YkSpacing.sm,
          runSpacing: YkSpacing.xxs,
          children: [
            for (final (icone, texte) in faits)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icone, size: 14, color: couleur),
                  SizedBox(width: YkSpacing.xxs),
                  Text(
                    texte,
                    style: YkTypography.caption(context).copyWith(color: YkColors.textSecondary(context)),
                  ),
                ],
              ),
          ],
        ),
        SizedBox(height: YkSpacing.xs),
        Wrap(
          spacing: YkSpacing.xs,
          runSpacing: YkSpacing.xxs,
          children: [
            YkChip(
              label: _type.estPrepa ? 'Infos concours' : 'À propos',
              avatar: Icon(Icons.info_outline_rounded, size: 16, color: couleur),
              onPressed: _ouvrirInfos,
            ),
            YkChip(
              label: _type.estPrepa ? 'Débouchés' : 'Programme',
              avatar: Icon(
                _type.estPrepa ? Icons.trending_up_rounded : Icons.list_alt_rounded,
                size: 16,
                color: couleur,
              ),
              onPressed: () => _ouvrirInfos(onglet: 2),
            ),
          ],
        ),
      ],
    );
  }

  Widget _bandeauDeblocage(BuildContext context, DepartementItem dept) {
    return YkCard(
      variant: YkCardVariant.outlined,
      child: Row(
        children: [
          Icon(Icons.lock_outline_rounded, color: YkColors.warning, size: 20),
          SizedBox(width: YkSpacing.sm),
          Expanded(
            child: Text(
              'Accès complet : ${dept.prix} FCFA',
              style: YkTypography.bodySm(context).copyWith(color: YkColors.textPrimary(context)),
            ),
          ),
          YkButton(
            label: 'Débloquer',
            size: YkButtonSize.sm,
            onPressed: () async {
              await context.pushNamed(
                AppRoute.paiement,
                queryParameters: {
                  'type': PaiementType.accesDepartement.name,
                  'departementId': dept.id.toString(),
                  'titre': dept.nom,
                  'montant': dept.prix.toString(),
                },
              );
              if (mounted) _charger();
            },
          ),
        ],
      ),
    );
  }
}
