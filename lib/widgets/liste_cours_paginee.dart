// lib/widgets/liste_cours_paginee.dart
//
// Liste complète des cours visibles (`GET /cours/`), page par page, avec
// recherche, filtres (parcours, département, niveau), tri et statistiques
// réelles de chaque cours. Sert l'onglet « Tous les cours » de
// l'administration générale et celui du coordonnateur (enseignant admin) —
// la liste se limitait jusqu'ici aux 20 premiers cours.

import 'package:flutter/material.dart' hide Text;
import 'package:go_router/go_router.dart';
import 'package:yeki/core/i18n/texte.dart';

import 'package:yeki/core/design/components/components.dart';
import 'package:yeki/core/design/tokens/tokens.dart';
import 'package:yeki/core/network/api_client.dart';
import 'package:yeki/core/router/route_names.dart';
import 'package:yeki/core/utils/libelles_stats.dart';
import 'package:yeki/core/utils/nom_court.dart';
import 'package:yeki/repositories/formation_repository.dart';
import 'package:yeki/utils/color_utils.dart';
import 'package:yeki/utils/cours_icons.dart';

class ListeCoursPaginee extends StatefulWidget {
  const ListeCoursPaginee({super.key, this.parcoursId, this.estEnseignantPrincipal = false, this.parPage = 20});

  /// Limite la liste à un parcours (coordonnateur) ; sinon tout ce que le
  /// rôle connecté peut voir.
  final int? parcoursId;

  /// Valeur transmise à la page du cours (droits d'édition).
  final bool estEnseignantPrincipal;
  final int parPage;

  @override
  State<ListeCoursPaginee> createState() => _ListeCoursPagineeState();
}

class _ListeCoursPagineeState extends State<ListeCoursPaginee> {
  final _repo = FormationRepository();

  bool _chargement = true;
  bool _erreur = false;
  int _page = 1;
  int _total = 0;
  List<Map<String, dynamic>> _cours = const [];

  String _recherche = '';
  String? _niveau;
  int? _departementId;
  int? _parcoursId;
  bool _parTitre = false;

  // Choix des filtres, lus une fois (ensemble visible, avant recherche).
  List<String> _niveaux = const [];
  List<DepartementOption> _departements = const [];
  List<ParcoursOption> _parcours = const [];
  bool _filtresCharges = false;

  // Réponse la plus récente seulement (saisie rapide dans la recherche).
  int _requete = 0;

  @override
  void initState() {
    super.initState();
    _charger();
  }

  Future<void> _charger({int page = 1}) async {
    final numero = ++_requete;
    setState(() {
      _chargement = true;
      _erreur = false;
    });
    try {
      final resultat = await _repo.pageCours(
        page: page,
        parPage: widget.parPage,
        recherche: _recherche,
        niveau: _niveau,
        departementId: _departementId,
        parcoursId: widget.parcoursId ?? _parcoursId,
        parTitre: _parTitre,
        avecFiltres: !_filtresCharges,
      );
      if (!mounted || numero != _requete) return;
      setState(() {
        _page = page;
        _total = resultat.total;
        _cours = resultat.cours;
        if (!_filtresCharges) {
          _niveaux = resultat.niveaux ?? const [];
          _departements = resultat.departements ?? const [];
          _parcours = resultat.parcours ?? const [];
          _filtresCharges = true;
        }
      });
    } catch (_) {
      if (mounted && numero == _requete) setState(() => _erreur = true);
    } finally {
      if (mounted && numero == _requete) setState(() => _chargement = false);
    }
  }

  void _rechercher(String texte) {
    _recherche = texte;
    _charger();
  }

  bool get _filtreActif => _niveau != null || _departementId != null || _parcoursId != null;

  void _effacerFiltres() {
    setState(() {
      _niveau = null;
      _departementId = null;
      _parcoursId = null;
    });
    _charger();
  }

  List<DepartementOption> get _departementsProposes {
    final p = widget.parcoursId ?? _parcoursId;
    if (p == null) return _departements;
    return _departements.where((d) => d.parcoursId == p).toList();
  }

  int get _nbPages => YkPagination.pagesPour(_total, widget.parPage);

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: () => ApiClient.depuisReseau(() => _charger(page: _page)),
      child: ListView(
        padding: EdgeInsets.fromLTRB(YkSpacing.md, YkSpacing.md, YkSpacing.md, 96),
        children: [
          YkSearchBar(hint: 'Rechercher un cours, un enseignant, un niveau…', onQueryChanged: _rechercher),
          SizedBox(height: YkSpacing.sm),
          _filtres(context),
          SizedBox(height: YkSpacing.sm),
          if (_chargement && _cours.isEmpty)
            const YkSkeleton.list(itemCount: 4)
          else if (_erreur && _cours.isEmpty)
            YkErrorState(
              message: 'Impossible de charger les cours.',
              cause: 'Vérifiez votre connexion internet.',
              onRetry: () => _charger(page: _page),
            )
          else if (_cours.isEmpty)
            YkEmptyState(
              icon: Icons.search_off_rounded,
              title: _recherche.isNotEmpty || _filtreActif ? 'Aucun cours trouvé' : 'Aucun cours créé',
              message: _recherche.isNotEmpty || _filtreActif ? 'Modifiez la recherche ou les filtres.' : '',
            )
          else ...[
            if (_chargement) const LinearProgressIndicator(minHeight: 2),
            for (final c in _cours) Padding(padding: EdgeInsets.only(bottom: YkSpacing.sm), child: _carte(context, c)),
          ],
          YkPagination(
            page: _page,
            nbPages: _nbPages,
            total: _cours.isEmpty ? null : _total,
            libelleElements: 'cours',
            onPage: (p) => _charger(page: p),
          ),
        ],
      ),
    );
  }

  Widget _filtres(BuildContext context) {
    final departements = _departementsProposes;
    final champs = <Widget>[
      if (widget.parcoursId == null && _parcours.length > 1)
        YkDropdown<int?>(
          key: ValueKey('parcours-$_parcoursId'),
          label: 'Parcours',
          value: _parcoursId,
          items: [
            const YkDropdownItem<int?>(value: null, label: 'Tous les parcours'),
            for (final p in _parcours) YkDropdownItem<int?>(value: p.id, label: p.nom),
          ],
          onChanged: (v) {
            setState(() {
              _parcoursId = v;
              if (_departementId != null && !_departementsProposes.any((d) => d.id == _departementId)) {
                _departementId = null;
              }
            });
            _charger();
          },
        ),
      if (departements.length > 1)
        YkDropdown<int?>(
          key: ValueKey('dept-$_departementId-$_parcoursId'),
          label: 'Département',
          value: _departementId,
          items: [
            const YkDropdownItem<int?>(value: null, label: 'Tous les départements'),
            for (final d in departements) YkDropdownItem<int?>(value: d.id, label: d.nom),
          ],
          onChanged: (v) {
            setState(() => _departementId = v);
            _charger();
          },
        ),
      if (_niveaux.length > 1)
        YkDropdown<String?>(
          key: ValueKey('niveau-$_niveau'),
          label: 'Niveau',
          value: _niveau,
          items: [
            const YkDropdownItem<String?>(value: null, label: 'Tous les niveaux'),
            for (final n in _niveaux) YkDropdownItem<String?>(value: n, label: n),
          ],
          onChanged: (v) {
            setState(() => _niveau = v);
            _charger();
          },
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, contraintes) {
            // Côte à côte sur grand écran, l'un sous l'autre sur téléphone.
            final colonnes = contraintes.maxWidth >= 720 ? champs.length.clamp(1, 3) : 1;
            if (colonnes == 1) {
              return Column(
                children: [
                  for (final c in champs) Padding(padding: EdgeInsets.only(bottom: YkSpacing.xs), child: c),
                ],
              );
            }
            return Row(
              children: [
                for (var i = 0; i < champs.length; i++) ...[
                  if (i > 0) SizedBox(width: YkSpacing.sm),
                  Expanded(child: champs[i]),
                ],
              ],
            );
          },
        ),
        Wrap(
          spacing: YkSpacing.xs,
          runSpacing: YkSpacing.xxs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            YkChip(
              label: 'Plus récents',
              variant: YkChipVariant.filter,
              selected: !_parTitre,
              onSelected: (_) {
                setState(() => _parTitre = false);
                _charger();
              },
            ),
            YkChip(
              label: 'A → Z',
              variant: YkChipVariant.filter,
              selected: _parTitre,
              onSelected: (_) {
                setState(() => _parTitre = true);
                _charger();
              },
            ),
            if (_filtreActif)
              YkChip(label: 'Effacer les filtres', variant: YkChipVariant.assist, onPressed: _effacerFiltres),
          ],
        ),
      ],
    );
  }

  Widget _carte(BuildContext context, Map<String, dynamic> c) {
    final couleur = couleurDepuisHex(c['color_code'] as String?, YkColors.accent(context));
    final taux = ((c['taux_completion'] as num?) ?? 0).toDouble();
    final titre = (c['titre'] as String?) ?? 'Sans titre';
    final niveau = (c['niveau'] as String?) ?? '';
    final sousNiveau = (c['sous_niveau'] as String?) ?? '';
    final lieu = [
      if (niveau.isNotEmpty) sousNiveau.isEmpty ? niveau : '$niveau · $sousNiveau',
      if ((c['departement_nom'] as String?)?.isNotEmpty == true) c['departement_nom'] as String,
    ].join(' · ');
    final enseignant = nomCourt(c['enseignant_principal_nom'] as String?);
    return YkCard(
      accentColor: couleur,
      onTap: () => context.pushNamed(
        AppRoute.coursDetailEnseignant,
        pathParameters: {'coursId': c['id'].toString()},
        queryParameters: {
          'titre': titre,
          'estEnseignantPrincipal': widget.estEnseignantPrincipal.toString(),
          'courseColor': couleur.toARGB32().toString(),
        },
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              YkIconTile(icon: iconePourNom(c['icon_name'] as String?), color: couleur),
              SizedBox(width: YkSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      titre,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: YkTypography.label(context).copyWith(color: YkColors.textPrimary(context)),
                    ),
                    if (lieu.isNotEmpty)
                      Text(
                        lieu,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: YkTypography.caption(context).copyWith(color: YkColors.textSecondary(context)),
                      ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: YkColors.textTertiary(context)),
            ],
          ),
          SizedBox(height: YkSpacing.sm),
          Wrap(
            spacing: YkSpacing.md,
            runSpacing: YkSpacing.xs,
            children: [
              YkMetric(
                icon: Icons.people_rounded,
                color: couleur,
                label: libelleApprenantsInscrits(c['nb_apprenants'], c['nb_inscrits']),
              ),
              YkMetric(icon: Icons.play_lesson_rounded, color: couleur, label: '${c['nb_lecons'] ?? 0} leçons'),
              YkMetric(icon: Icons.assignment_rounded, color: couleur, label: '${c['nb_devoirs'] ?? 0} devoirs'),
              if (enseignant.isNotEmpty) YkMetric(icon: Icons.person_rounded, color: couleur, label: enseignant),
            ],
          ),
          SizedBox(height: YkSpacing.sm),
          Row(
            children: [
              Expanded(child: YkProgress(shape: YkProgressShape.linear, value: taux / 100, color: couleur)),
              SizedBox(width: YkSpacing.sm),
              Text('${taux.toStringAsFixed(0)}%', style: YkTypography.label(context).copyWith(color: couleur)),
            ],
          ),
        ],
      ),
    );
  }
}
