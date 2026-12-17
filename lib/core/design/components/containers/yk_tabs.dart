import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../../tokens/tokens.dart';
import 'yk_glass_panel.dart';

/// Un onglet, avec badge optionnel.
class YkTabItem {
  const YkTabItem({required this.label, this.badge});
  final String label;
  final int? badge;
}

/// Onglets — CDC_DESIGN §5.3.3 : défilables si nécessaire, indicateur
/// animé, badge par onglet. Unifie les 2 implémentations concurrentes
/// trouvées (`cours_detail_page.dart`, `detail_cours_enseignant.dart`)
/// pour les mêmes 4 onglets Leçons/Exercices/Devoirs/Forum — écrans non
/// migrés dans ce ticket.
///
/// Le `TabController` reste possédé par l'appelant (comme
/// `GlobalKey<FormState>`/`TextEditingController` ailleurs dans le
/// projet), pour rester synchronisé avec un `TabBarView` externe.
class YkTabs extends StatelessWidget implements PreferredSizeWidget {
  const YkTabs({super.key, required this.controller, required this.tabs, this.activeColor});

  final TabController controller;
  final List<YkTabItem> tabs;

  /// Couleur du soulignement/libellé actif — `null` (défaut, comportement
  /// inchangé partout où ce paramètre n'est pas fourni) retombe sur
  /// `YkColors.accent(context)`. Introduit pour que `CoursDetailTabs`
  /// puisse teinter la barre d'onglets avec la couleur du cours consulté.
  final Color? activeColor;

  @override
  Size get preferredSize => const Size.fromHeight(48);

  @override
  Widget build(BuildContext context) {
    final couleur = activeColor ?? YkColors.accent(context);
    return LayoutBuilder(
      builder: (context, contraintes) {
        final defilant = tabs.length > 4 || _tropLarge(context, contraintes.maxWidth);
        return Container(
          height: preferredSize.height,
          alignment: Alignment.centerLeft,
          child: YkGlassPanel(
            radius: BorderRadius.circular(YkRadius.md),
            ombre: YkElevation.e1,
            child: _barre(context, couleur, defilant),
          ),
        );
      },
    );
  }

  /// Vrai si les libellés ne tiennent pas côte à côte : la barre défile
  /// alors au lieu de les couper (« Départements » sur un petit téléphone).
  bool _tropLarge(BuildContext context, double largeur) {
    final style = YkTypography.label(context);
    final echelle = MediaQuery.textScalerOf(context);
    var plusLarge = 0.0;
    for (final tab in tabs) {
      final texte = TextPainter(
        text: TextSpan(text: tab.label, style: style),
        textDirection: TextDirection.ltr,
        textScaler: echelle,
      )..layout();
      final l = texte.width + ((tab.badge ?? 0) > 0 ? 30 : 0);
      texte.dispose();
      if (l > plusLarge) plusLarge = l;
    }
    return (plusLarge + 2 * YkSpacing.xs) * tabs.length + 8 > largeur;
  }

  Widget _barre(BuildContext context, Color couleur, bool defilant) {
    return Material(
      type: MaterialType.transparency,
      child: TabBar(
        controller: controller,
        isScrollable: defilant,
        tabAlignment: defilant ? TabAlignment.start : TabAlignment.fill,
        padding: const EdgeInsets.all(4),
        labelPadding: EdgeInsets.symmetric(horizontal: defilant ? YkSpacing.sm : YkSpacing.xxs),
        dividerColor: Colors.transparent,
        splashBorderRadius: BorderRadius.circular(YkRadius.sm),
        // Onglet actif : pastille teintée, bien plus visible qu'un trait.
        indicator: BoxDecoration(
          color: couleur.withValues(alpha: 0.13),
          borderRadius: BorderRadius.circular(YkRadius.sm),
          border: Border.all(color: couleur.withValues(alpha: 0.22)),
        ),
        indicatorSize: TabBarIndicatorSize.tab,
        labelColor: couleur,
        unselectedLabelColor: YkColors.textSecondary(context),
        labelStyle: YkTypography.label(context),
        unselectedLabelStyle: YkTypography.label(context).copyWith(fontWeight: FontWeight.w600),
        tabs: [
          for (final tab in tabs)
            Tab(
              height: 40,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(tab.label),
                  if (tab.badge != null && tab.badge! > 0) ...[
                    SizedBox(width: YkSpacing.xxs),
                    Container(
                      padding: EdgeInsets.symmetric(horizontal: YkSpacing.xxs, vertical: 1),
                      decoration: BoxDecoration(
                        color: YkColors.error,
                        borderRadius: BorderRadius.circular(YkRadius.full),
                      ),
                      child: Text(
                        '${tab.badge}',
                        style: YkTypography.caption(context).copyWith(color: YkColors.textOnPrimary),
                      ),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Épingle un [child] à hauteur fixe dans le `headerSliverBuilder` d'un
/// `NestedScrollView` — pensé pour y loger un [YkTabs] au-dessus d'un
/// `TabBarView`. Extrait après 3 copies quasi identiques d'un
/// `_TabsHeaderDelegate` privé (`formation_detail_page.dart`,
/// `detail_departement_page.dart`, `detail_cours_enseignant.dart`, P11.2/
/// P11.3) — remplace ces 3 copies plutôt que d'en ajouter une 4e (P11.5).
class YkPinnedHeader extends SliverPersistentHeaderDelegate {
  const YkPinnedHeader({required this.child, this.height = 64});

  final Widget child;
  final double height;

  @override
  double get minExtent => height;
  @override
  double get maxExtent => height;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    // Au repos, rien ; dès que du contenu passe dessous, une vitre floutée.
    final couvre = overlapsContent || shrinkOffset > 0;
    return ClipRect(
      child: BackdropFilter(
        enabled: couvre,
        filter: ImageFilter.blur(sigmaX: YkGlass.flou, sigmaY: YkGlass.flou),
        child: ColoredBox(color: YkColors.surface(context).withValues(alpha: couvre ? 0.72 : 0), child: child),
      ),
    );
  }

  @override
  bool shouldRebuild(covariant YkPinnedHeader oldDelegate) =>
      oldDelegate.child != child || oldDelegate.height != height;
}
