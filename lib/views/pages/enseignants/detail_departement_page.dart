// lib/views/pages/enseignants/detail_departement_page.dart
//
// Refondu en P11.3 (rituel P5.0) : bascule vers `FormationRepository.
// detailEnseignantCadre()` (remplace l'appel `http` brut + token manuel
// lu depuis `SharedPreferences`) et les tokens/composants `Yk*` (plus de
// `YekiColors`/glassmorphism fait main).

import 'package:flutter/material.dart' hide Text;
import 'package:yeki/core/i18n/texte.dart';
import 'package:go_router/go_router.dart';

import 'package:yeki/core/design/components/components.dart';
import 'package:yeki/core/design/tokens/tokens.dart';
import 'package:yeki/core/network/api_client.dart';
import 'package:yeki/core/utils/libelles_stats.dart';
import 'package:yeki/core/utils/nom_court.dart';
import 'package:yeki/utils/cours_icons.dart';
import 'package:yeki/core/router/route_names.dart';
import 'package:yeki/repositories/formation_repository.dart';
import 'package:yeki/views/pages/enseignants/cours_cadre_actions.dart';
import 'package:yeki/views/pages/enseignants/departement_models.dart';
import 'package:yeki/widgets/creer_cours_sheet.dart';

class DetailDepartementPage extends StatefulWidget {
  const DetailDepartementPage({
    super.key,
    required this.departementId,
    required this.departementNom,
  });

  final int departementId;
  final String departementNom;

  @override
  State<DetailDepartementPage> createState() => _DetailDepartementPageState();
}

class _DetailDepartementPageState extends State<DetailDepartementPage> with SingleTickerProviderStateMixin {
  final _repo = FormationRepository();
  late final TabController _tabCtrl;

  bool _loading = true;
  DepartementCadreDetail? _dept;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 2, vsync: this);
    _charger();
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }

  /// Dernière liste connue affichée aussitôt, puis TOUJOURS relue sur le
  /// serveur : la copie gardée sur l'appareil pouvait montrer une liste de
  /// cours ancienne (cours créés depuis absents).
  Future<void> _charger() async {
    if (_dept == null) setState(() => _loading = true);
    try {
      final dept = await _repo.detailEnseignantCadre(widget.departementId);
      if (mounted) setState(() { _dept = dept; _loading = false; });
    } catch (_) {}
    await _rafraichir();
  }

  Future<void> _rafraichir() async {
    try {
      final frais = await ApiClient.depuisReseau(() => _repo.detailEnseignantCadre(widget.departementId));
      if (mounted) setState(() => _dept = frais);
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Color get _accentColor {
    try {
      return Color(int.parse((_dept?.colorHex ?? '#135F74').replaceAll('#', 'FF'), radix: 16));
    } catch (_) {
      return YkColors.accent(context);
    }
  }

  void _creerCours() {
    showModalBottomSheet(
      context: context,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => CreerCoursSheet(
        departementId: widget.departementId,
        departementNom: widget.departementNom,
        onSuccess: _charger,
        sousNiveaux: _dept?.sousNiveaux ?? const [],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Scaffold(
        backgroundColor: YkColors.background(context),
        body: Center(child: YkProgress(shape: YkProgressShape.circular)),
      );
    }
    if (_dept == null) {
      return Scaffold(
        backgroundColor: YkColors.background(context),
        body: YkEmptyState(
          icon: Icons.error_outline_rounded,
          title: 'Département introuvable',
          message: "Ce département n'existe plus ou est temporairement indisponible.",
          actionLabel: 'Retour',
          onAction: () => Navigator.pop(context),
        ),
      );
    }

    final dept = _dept!;
    final accent = _accentColor;

    return Scaffold(
      backgroundColor: YkColors.background(context),
      floatingActionButton: YkFab(icon: Icons.add_rounded, label: 'Créer un cours', onPressed: _creerCours, backgroundColor: accent),
      body: NestedScrollView(
        headerSliverBuilder: (_, _) => [
          _buildSliverAppBar(context, dept, accent),
          SliverToBoxAdapter(child: _buildInfoBar(context, dept, accent)),
          SliverPersistentHeader(
            pinned: true,
            delegate: YkPinnedHeader(
              child: Container(
                color: YkColors.background(context),
                padding: EdgeInsets.symmetric(horizontal: YkSpacing.md, vertical: YkSpacing.xs),
                child: YkTabs(
                  controller: _tabCtrl,
                  tabs: const [YkTabItem(label: 'Cours'), YkTabItem(label: 'Statistiques')],
                ),
              ),
            ),
          ),
        ],
        body: TabBarView(
          controller: _tabCtrl,
          children: [_tabCours(context, dept, accent), _tabStats(context, dept, accent)],
        ),
      ),
    );
  }

  Widget _buildSliverAppBar(BuildContext context, DepartementCadreDetail dept, Color accent) {
    return SliverAppBar(
      expandedHeight: 200,
      pinned: true,
      backgroundColor: accent,
      foregroundColor: Colors.white,
      actions: [IconButton(icon: const Icon(Icons.refresh_rounded), onPressed: _rafraichir)],
      flexibleSpace: FlexibleSpaceBar(
        background: Container(
          decoration: BoxDecoration(
            gradient: YkGlass.plein(accent),
          ),
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 50, 24, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  YkBadge(variant: YkBadgeVariant.label, label: _typeLabel(dept.typeDepartement), color: Colors.white),
                  SizedBox(height: YkSpacing.sm),
                  Text(
                    dept.nom.isEmpty ? widget.departementNom : dept.nom,
                    style: YkTypography.h2(context).copyWith(color: Colors.white),
                  ),
                  SizedBox(height: YkSpacing.xs),
                  Row(
                    children: [
                      _statBadge('${dept.cours.length} cours', Icons.book_rounded),
                      SizedBox(width: YkSpacing.sm),
                      _statBadge(libelleApprenantsInscrits(dept.nbApprenants, dept.nbInscrits), Icons.people_rounded),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _statBadge(String label, IconData icon) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: YkSpacing.sm, vertical: YkSpacing.xxs),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(YkRadius.full),
        border: Border.all(color: Colors.white.withValues(alpha: 0.28)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: Colors.white, size: 14),
          SizedBox(width: YkSpacing.xxs),
          Text(label, style: YkTypography.caption(context).copyWith(color: Colors.white, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  Widget _buildInfoBar(BuildContext context, DepartementCadreDetail dept, Color accent) {
    return Padding(
      padding: EdgeInsets.fromLTRB(YkSpacing.md, YkSpacing.md, YkSpacing.md, YkSpacing.xs),
      child: YkCard(
        child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _infoBarItem(context, Icons.route_rounded, dept.parcours.isNotEmpty ? dept.parcours : 'Non défini', 'Parcours', accent),
          _infoBarItem(
            context,
            dept.estGratuit ? Icons.lock_open_rounded : Icons.lock_rounded,
            dept.libellePrix,
            'Accès',
            accent,
          ),
          if (dept.ville.isNotEmpty) _infoBarItem(context, Icons.location_on_rounded, dept.ville, 'Localisation', accent),
        ],
        ),
      ),
    );
  }

  Widget _infoBarItem(BuildContext context, IconData icon, String value, String label, Color accent) {
    return Expanded(
      child: Column(
        children: [
          YkIconTile(icon: icon, color: accent, size: 36),
          SizedBox(height: YkSpacing.xs),
          Text(
            value,
            textAlign: TextAlign.center,
            style: YkTypography.label(context).copyWith(color: YkColors.textPrimary(context)),
          ),
          Text(label, style: YkTypography.caption(context).copyWith(color: YkColors.textSecondary(context))),
        ],
      ),
    );
  }

  // Recherche, filtre par niveau et pagination de la liste des cours.
  static const _coursParPage = 10;
  String _recherche = '';
  String? _niveauFiltre;
  int _page = 1;

  List<CoursCadreItem> _coursFiltres(DepartementCadreDetail dept) {
    final mots = _recherche.toLowerCase().split(RegExp(r'\s+')).where((m) => m.isNotEmpty).toList();
    return [
      for (final c in dept.cours)
        if ((_niveauFiltre == null || c.niveau == _niveauFiltre) &&
            mots.every((m) => '${c.titre} ${c.niveau} ${c.sousNiveau} ${c.enseignantPrincipalNom ?? ''}'
                .toLowerCase()
                .contains(m)))
          c,
    ];
  }

  Widget _tabCours(BuildContext context, DepartementCadreDetail dept, Color accent) {
    if (dept.cours.isEmpty) {
      return YkEmptyState(
        icon: Icons.book_outlined,
        title: 'Aucun cours',
        message: 'Créez votre premier cours dans ce département.',
        actionLabel: 'Créer un cours',
        onAction: _creerCours,
      );
    }
    final niveaux = <String>{for (final c in dept.cours) if (c.niveau.isNotEmpty) c.niveau}.toList();
    final filtres = _coursFiltres(dept);
    final nbPages = YkPagination.pagesPour(filtres.length, _coursParPage);
    final page = _page.clamp(1, nbPages);
    final debut = (page - 1) * _coursParPage;
    final visibles = filtres.sublist(debut, (debut + _coursParPage).clamp(0, filtres.length));
    return RefreshIndicator(
      onRefresh: _rafraichir,
      child: ListView(
        padding: EdgeInsets.fromLTRB(YkSpacing.md, YkSpacing.md, YkSpacing.md, 96),
        children: [
          YkSearchBar(
            hint: 'Rechercher un cours, un niveau, un enseignant…',
            onQueryChanged: (texte) => setState(() {
              _recherche = texte;
              _page = 1;
            }),
          ),
          if (niveaux.length > 1) ...[
            SizedBox(height: YkSpacing.sm),
            YkDropdown<String?>(
              key: ValueKey('niveau-$_niveauFiltre'),
              label: 'Niveau',
              value: _niveauFiltre,
              items: [
                const YkDropdownItem<String?>(value: null, label: 'Tous les niveaux'),
                for (final n in niveaux) YkDropdownItem<String?>(value: n, label: n),
              ],
              onChanged: (v) => setState(() {
                _niveauFiltre = v;
                _page = 1;
              }),
            ),
          ],
          SizedBox(height: YkSpacing.xs),
          if (filtres.isEmpty)
            const YkEmptyState(
              icon: Icons.search_off_rounded,
              title: 'Aucun cours trouvé',
              message: 'Modifiez la recherche ou le niveau.',
            )
          else
            ..._coursClasses(context, dept, visibles, accent),
          YkPagination(
            page: page,
            nbPages: nbPages,
            total: filtres.length,
            libelleElements: 'cours',
            onPage: (p) => setState(() => _page = p),
          ),
        ],
      ),
    );
  }

  /// Cours classés par niveau puis, si la formation en a, par sous-niveau.
  List<Widget> _coursClasses(BuildContext context, DepartementCadreDetail dept, List<CoursCadreItem> liste, Color accent) {
    final parNiveau = <String, List<CoursCadreItem>>{};
    for (final c in liste) {
      parNiveau.putIfAbsent(c.niveau.isEmpty ? 'Sans niveau' : c.niveau, () => []).add(c);
    }
    Widget entete(String texte, {bool secondaire = false}) => Padding(
          padding: EdgeInsets.only(top: YkSpacing.sm, bottom: YkSpacing.xs),
          child: Text(
            texte,
            style: (secondaire ? YkTypography.label(context) : YkTypography.h4(context))
                .copyWith(color: secondaire ? accent : YkColors.textPrimary(context)),
          ),
        );
    List<Widget> cartes(List<CoursCadreItem> liste) => [
          for (final c in liste) ...[_coursCard(context, c, accent), SizedBox(height: YkSpacing.sm)],
        ];
    final enfants = <Widget>[];
    for (final niveau in parNiveau.entries) {
      enfants.add(entete('${niveau.key} · ${niveau.value.length} cours'));
      if (dept.sousNiveaux.isEmpty) {
        enfants.addAll(cartes(niveau.value));
        continue;
      }
      final restants = List<CoursCadreItem>.of(niveau.value);
      for (final s in dept.sousNiveaux) {
        final groupe = restants.where((c) => c.sousNiveau.toLowerCase() == s.toLowerCase()).toList();
        if (groupe.isEmpty) continue;
        restants.removeWhere(groupe.contains);
        enfants.add(entete(s, secondaire: true));
        enfants.addAll(cartes(groupe));
      }
      if (restants.isNotEmpty) {
        enfants.add(entete('Tous les sous-niveaux', secondaire: true));
        enfants.addAll(cartes(restants));
      }
    }
    return enfants;
  }

  Widget _coursCard(BuildContext context, CoursCadreItem cours, Color accent) {
    Color couleur;
    try {
      couleur = Color(int.parse(cours.colorHex.replaceAll('#', 'FF'), radix: 16));
    } catch (_) {
      couleur = accent;
    }

    return YkCard(
      accentColor: couleur,
      onTap: () => context.pushNamed(
        AppRoute.coursDetailEnseignant,
        pathParameters: {'coursId': cours.id.toString()},
        queryParameters: {
          'titre': cours.titre,
          'estEnseignantPrincipal': 'true',
          'courseColor': couleur.toARGB32().toString(),
        },
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              YkIconTile(icon: iconePourNom(cours.iconName), color: couleur),
              SizedBox(width: YkSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      cours.titre,
                      style: YkTypography.label(context).copyWith(color: YkColors.textPrimary(context)),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      cours.sousNiveau.isEmpty ? cours.niveau : '${cours.niveau} · ${cours.sousNiveau}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: YkTypography.caption(context).copyWith(color: YkColors.textSecondary(context)),
                    ),
                  ],
                ),
              ),
              YkIconButton(
                icon: Icons.more_vert_rounded,
                label: 'Actions sur le cours',
                onPressed: () => ouvrirActionsCoursCadre(context, cours, onChange: _rafraichir),
              ),
            ],
          ),
          SizedBox(height: YkSpacing.sm),
          Wrap(
            spacing: YkSpacing.md,
            runSpacing: YkSpacing.xs,
            children: [
              YkMetric(icon: Icons.people_rounded, color: couleur, label: libelleApprenantsInscrits(cours.nbApprenants, cours.nbInscrits)),
              YkMetric(icon: Icons.play_lesson_rounded, color: couleur, label: '${cours.nbLecons} leçons'),
              YkMetric(icon: Icons.assignment_rounded, color: couleur, label: '${cours.nbDevoirs} devoirs'),
              // Deux noms seulement : un nom très long écrasait le titre et le
              // niveau, et poussait le menu du cours hors de l'écran.
              if (cours.enseignantPrincipalNom != null)
                YkMetric(icon: Icons.person_rounded, color: YkColors.success, label: nomCourt(cours.enseignantPrincipalNom)),
            ],
          ),
          SizedBox(height: YkSpacing.sm),
          Row(
            children: [
              Expanded(
                child: YkProgress(shape: YkProgressShape.linear, value: cours.tauxCompletion / 100, color: couleur),
              ),
              SizedBox(width: YkSpacing.sm),
              Text(
                '${cours.tauxCompletion.toStringAsFixed(0)}%',
                style: YkTypography.label(context).copyWith(color: couleur),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _tabStats(BuildContext context, DepartementCadreDetail dept, Color accent) {
    var totalLecons = 0;
    var totalDevoirs = 0;
    for (final c in dept.cours) {
      totalLecons += c.nbLecons;
      totalDevoirs += c.nbDevoirs;
    }

    return SingleChildScrollView(
      padding: EdgeInsets.all(YkSpacing.md),
      child: Column(
        children: [
          YkCard(
            variant: YkCardVariant.filled,
            accentColor: accent,
            child: Column(
              children: [
                Text(
                  'Taux de complétion moyen',
                  style: YkTypography.caption(context).copyWith(color: YkColors.textSecondary(context)),
                ),
                SizedBox(height: YkSpacing.xs),
                Text(
                  '${dept.tauxMoyen.toStringAsFixed(0)}%',
                  style: YkTypography.h1(context).copyWith(color: accent),
                ),
                SizedBox(height: YkSpacing.sm),
                YkProgress(shape: YkProgressShape.linear, value: dept.tauxMoyen / 100, color: accent),
              ],
            ),
          ),
          SizedBox(height: YkSpacing.md),
          Row(
            children: [
              Expanded(child: _statCard(context, 'Cours', '${dept.cours.length}', Icons.book_rounded, accent)),
              SizedBox(width: YkSpacing.sm),
              Expanded(child: _statCard(context, 'Leçons', '$totalLecons', Icons.play_lesson_rounded, accent)),
            ],
          ),
          SizedBox(height: YkSpacing.sm),
          Row(
            children: [
              Expanded(child: _statCard(context, 'Devoirs', '$totalDevoirs', Icons.assignment_rounded, accent)),
              SizedBox(width: YkSpacing.sm),
              Expanded(child: _statCard(context, 'Apprenants', '${dept.nbApprenants}', Icons.people_rounded, accent)),
              SizedBox(width: YkSpacing.sm),
              Expanded(child: _statCard(context, 'Inscrits', '${dept.nbInscrits}', Icons.how_to_reg_rounded, accent)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _statCard(BuildContext context, String label, String value, IconData icon, Color accent) {
    return YkCard(
      child: Column(
        children: [
          YkIconTile(icon: icon, color: accent),
          SizedBox(height: YkSpacing.sm),
          Text(value, style: YkTypography.h4(context).copyWith(color: YkColors.textPrimary(context))),
          Text(label, style: YkTypography.caption(context).copyWith(color: YkColors.textSecondary(context))),
        ],
      ),
    );
  }

  String _typeLabel(String type) {
    switch (type) {
      case 'prepa_concours':
        return 'Prépa Concours';
      case 'formation_metier':
        return 'Formation Métier';
      case 'formation_classique':
        return 'Formation Classique';
      default:
        return 'Département';
    }
  }
}

