// lib/views/pages/enseignants/parcours_detail_page.dart
//
// Extrait de admin_general_page.dart en P9.6 (déplacement + imports
// corrigés uniquement — aucune refonte Yk*/repository ici, hors périmètre
// du ticket qui ne cible que AdminGeneralPage et son poids).
// Affiche les départements d'un parcours (administration générale).

import 'package:flutter/material.dart' hide Text;
import 'package:yeki/core/i18n/texte.dart';
import 'package:go_router/go_router.dart';
import 'package:yeki/core/design/components/components.dart';
import 'package:yeki/core/design/tokens/tokens.dart';
import 'package:yeki/core/network/api_client.dart';
import 'package:yeki/core/utils/libelles_stats.dart';
import 'package:yeki/core/router/route_names.dart';

class ParcoursDetailPage extends StatefulWidget {
  final int parcoursId;
  final String parcoursNom;
  final String parcoursType;

  const ParcoursDetailPage({
    super.key,
    required this.parcoursId,
    required this.parcoursNom,
    required this.parcoursType,
  });

  @override
  State<ParcoursDetailPage> createState() => _ParcoursDetailPageState();
}

class _ParcoursDetailPageState extends State<ParcoursDetailPage> {
  bool _loading = true;
  List<Map<String, dynamic>> _departements = [];
  Map<String, dynamic> _stats = {};

  @override
  void initState() {
    super.initState();
    _charger();
  }

  Future<void> _charger() async {
    if (!mounted) return;
    setState(() => _loading = true);

    try {
      final data = await ApiClient().get('/parcours/${widget.parcoursId}/departements/');
      // Bug corrigé : cet endpoint est paginé côté backend (`{count, next,
      // previous, results}`), pas un tableau brut — `data as List` levait
      // un TypeError avalé silencieusement ci-dessous, laissant
      // `_departements` vide en permanence (le clic « Parcours » n'affichait
      // donc plus jamais le détail des départements).
      final resultats = data is List ? data : (data as Map)['results'] as List? ?? [];
      if (mounted) {
        setState(() {
          _departements = List<Map<String, dynamic>>.from(resultats);
          // CORRECTION: utiliser fold<double> puis convertir en int
          _stats = {
            'nb_departements': _departements.length,
            'nb_cours': _departements.fold<double>(0, (sum, d) => sum + ((d['nb_cours'] ?? 0) as num).toDouble()).toInt(),
            'nb_apprenants': _departements.fold<double>(0, (sum, d) => sum + ((d['nb_apprenants'] ?? 0) as num).toDouble()).toInt(),
          };
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _ouvrirDetailDepartement(Map<String, dynamic> dept) {
    context.pushNamed(
      AppRoute.adminDepartementDetail,
      pathParameters: {'departementId': dept['id'].toString()},
      queryParameters: {
        'departementNom': dept['nom']?.toString() ?? '',
        'parcoursNom': widget.parcoursNom,
      },
      extra: dept,
    );
  }

  Color _getDeptColor(BuildContext context, Map<String, dynamic> dept) {
    final couleur = dept['couleur'] ?? '#2884A0';
    try {
      return Color(int.parse('FF${couleur.replaceAll('#', '')}', radix: 16));
    } catch (_) {
      return YkColors.accent(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final accent = YkColors.accent(context);
    return Scaffold(
      backgroundColor: YkColors.background(context),
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.parcoursNom,
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: YkColors.textPrimary(context)),
            ),
            Text(
              '${_stats['nb_departements']} départements',
              style: TextStyle(fontSize: 12, color: YkColors.textSecondary(context)),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: Icon(Icons.refresh, color: accent),
            onPressed: _charger,
          ),
        ],
      ),
      body: _loading
          ? Center(child: CircularProgressIndicator(color: accent))
          : RefreshIndicator(
              onRefresh: () => ApiClient.depuisReseau(_charger),
              color: accent,
              child: _departements.isEmpty
                  ? YkEmptyState(icon: Icons.domain_outlined, title: 'Aucun département', message: '')
                  : ListView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: _departements.length,
                      itemBuilder: (_, i) => _buildDepartementCard(context, _departements[i]),
                    ),
            ),
    );
  }

  Widget _buildDepartementCard(BuildContext context, Map<String, dynamic> dept) {
    final color = _getDeptColor(context, dept);
    final taux = (dept['taux_moyen'] as num?)?.toDouble() ?? 0.0;
    final nbCours = dept['nb_cours'] ?? 0;
    final nbApp = dept['nb_apprenants'] ?? 0;
    final typeDept = dept['type_departement'] ?? 'cursus';

    return Padding(
      padding: EdgeInsets.only(bottom: YkSpacing.sm),
      child: YkCard(
        accentColor: color,
        onTap: () => _ouvrirDetailDepartement(dept),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                YkIconTile(icon: _getTypeIcon(typeDept), color: color),
                SizedBox(width: YkSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        dept['nom'] ?? 'Département',
                        style: YkTypography.h4(context).copyWith(color: YkColors.textPrimary(context)),
                      ),
                      Text(_getTypeLabel(typeDept), style: YkTypography.caption(context).copyWith(color: color)),
                    ],
                  ),
                ),
                YkBadge(variant: YkBadgeVariant.label, label: '$nbCours cours', color: color),
              ],
            ),
            if (dept['description'] != null && dept['description'].toString().isNotEmpty) ...[
              SizedBox(height: YkSpacing.sm),
              Text(
                dept['description'],
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: YkTypography.bodySm(context).copyWith(color: YkColors.textSecondary(context)),
              ),
            ],
            SizedBox(height: YkSpacing.sm),
            Wrap(
              spacing: YkSpacing.md,
              runSpacing: YkSpacing.xs,
              children: [
                YkMetric(icon: Icons.people_rounded, color: color, label: libelleApprenantsInscrits(nbApp, dept['nb_inscrits'])),
                YkMetric(icon: Icons.book_rounded, color: color, label: '$nbCours cours'),
              ],
            ),
            SizedBox(height: YkSpacing.sm),
            Row(
              children: [
                Expanded(child: YkProgress(shape: YkProgressShape.linear, value: taux / 100, color: color)),
                SizedBox(width: YkSpacing.sm),
                Text('${taux.toStringAsFixed(0)}%', style: YkTypography.label(context).copyWith(color: color)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  IconData _getTypeIcon(String type) {
    switch (type) {
      case 'prepa_concours':
        return Icons.emoji_events_rounded;
      case 'formation_metier':
        return Icons.work_rounded;
      case 'formation_classique':
        return Icons.account_balance_rounded;
      default:
        return Icons.domain_rounded;
    }
  }

  String _getTypeLabel(String type) {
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
