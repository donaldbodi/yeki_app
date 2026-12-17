// lib/core/design/components/containers/yk_dashboard_hero_banner.dart
//
// Bannière héro dégradée — maquette « Espace Enseignant »
// (`docs/maquette/YEKI Espace Enseignant.dc.html:115-126`, dégradé
// `#12405D→#1A5276→#2C7DA8` + cercle décoratif translucide + bulles de
// stats). Extraite depuis `lib/views/pages/enseignants/dashboard_skeleton.dart`
// (où elle a été introduite pour les dashboards enseignant) vers le
// design system partagé : le même motif sert désormais aussi des écrans
// apprenant (Devoirs, Olympiades — aucune raison de le dupliquer, règle
// 1). `dashboard_skeleton.dart` ré-exporte ce fichier pour que les
// dashboards enseignant continuent de fonctionner sans changement.
import 'package:flutter/material.dart';

import '../../tokens/tokens.dart';
import '../feedback/yk_glow.dart';
import 'yk_card.dart';
import 'yk_glass_panel.dart';

class YkDashboardHeroBanner extends StatelessWidget {
  const YkDashboardHeroBanner({super.key, required this.title, required this.stats});

  final String title;

  /// 2 ou 3 couples (valeur, libellé) — même format que la maquette.
  final List<(String, String)> stats;

  // Pas de marge propre (contrairement à un premier essai) — le contexte
  // d'appel varie (liste déjà paddée pour `vue_globale_tab.dart`, sliver
  // nu pour `heroCard`) : chaque appelant applique la marge qui lui
  // convient, cette bannière ne gère que son propre contenu.
  @override
  Widget build(BuildContext context) {
    return YkCard(
      padding: EdgeInsets.zero,
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [YkColors.primary800, YkColors.primary700, YkColors.primary500],
        stops: const [0, 0.5, 1],
      ),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(top: -70, right: -50, child: YkRadialGlow(color: YkColors.primary200, alpha: 0.42, size: 220)),
          Positioned(bottom: -90, left: -60, child: YkRadialGlow(color: YkColors.primary400, alpha: 0.35, size: 220)),
          Padding(
            padding: EdgeInsets.all(YkSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title.toUpperCase(),
                  style: YkTypography.caption(
                    context,
                  ).copyWith(color: YkColors.textOnPrimary.withValues(alpha: 0.75), fontWeight: FontWeight.w800, letterSpacing: 1),
                ),
                SizedBox(height: YkSpacing.sm),
                Row(
                  children: [
                    for (var i = 0; i < stats.length; i++) ...[
                      if (i > 0) SizedBox(width: YkSpacing.sm),
                      Expanded(child: _bulle(context, stats[i].$1, stats[i].$2)),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _bulle(BuildContext context, String valeur, String label) {
    return YkGlassPanel(
      radius: BorderRadius.circular(YkRadius.md),
      ombre: YkElevation.e0,
      remplissage: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [YkColors.textOnPrimary.withValues(alpha: 0.22), YkColors.textOnPrimary.withValues(alpha: 0.08)],
      ),
      contour: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [YkColors.textOnPrimary.withValues(alpha: 0.45), YkColors.textOnPrimary.withValues(alpha: 0.10)],
      ),
      child: Padding(
        padding: EdgeInsets.all(YkSpacing.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              valeur,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: YkTypography.h2(context).copyWith(color: YkColors.textOnPrimary),
            ),
            SizedBox(height: 2),
            // « Départements » tient toujours sur une ligne.
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                label,
                style: YkTypography.caption(context).copyWith(color: YkColors.textOnPrimary.withValues(alpha: 0.88)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
