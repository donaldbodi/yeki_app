import 'package:flutter/material.dart' hide Text;
import 'package:yeki/core/i18n/texte.dart';

import '../../tokens/tokens.dart';
import '../actions/yk_icon_button.dart';

/// Pagination d'une liste : « ‹ Page 2 / 7 › » et le nombre d'éléments.
///
/// [page] commence à 1. Rien n'est affiché quand tout tient sur une page
/// (sauf le total, si [afficherTotal]).
class YkPagination extends StatelessWidget {
  const YkPagination({
    super.key,
    required this.page,
    required this.nbPages,
    required this.onPage,
    this.total,
    this.libelleElements = 'éléments',
    this.afficherTotal = true,
  });

  final int page;
  final int nbPages;
  final ValueChanged<int> onPage;

  /// Nombre total d'éléments (toutes pages).
  final int? total;
  final String libelleElements;
  final bool afficherTotal;

  /// Pages nécessaires pour [total] éléments par lots de [parPage].
  static int pagesPour(int total, int parPage) => total <= 0 ? 1 : ((total + parPage - 1) ~/ parPage);

  @override
  Widget build(BuildContext context) {
    final secondaire = YkColors.textSecondary(context);
    final texteTotal = total == null ? null : '$total $libelleElements';
    if (nbPages <= 1) {
      if (!afficherTotal || texteTotal == null) return const SizedBox.shrink();
      return Padding(
        padding: EdgeInsets.symmetric(vertical: YkSpacing.xs),
        child: Center(child: Text(texteTotal, style: YkTypography.caption(context).copyWith(color: secondaire))),
      );
    }
    return Padding(
      padding: EdgeInsets.symmetric(vertical: YkSpacing.xs),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          YkIconButton(
            icon: Icons.first_page_rounded,
            label: 'Première page',
            isEnabled: page > 1,
            onPressed: page > 1 ? () => onPage(1) : null,
          ),
          YkIconButton(
            icon: Icons.chevron_left_rounded,
            label: 'Page précédente',
            isEnabled: page > 1,
            onPressed: page > 1 ? () => onPage(page - 1) : null,
          ),
          Flexible(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Page $page / $nbPages',
                  style: YkTypography.label(context).copyWith(color: YkColors.textPrimary(context)),
                ),
                if (afficherTotal && texteTotal != null)
                  Text(texteTotal, style: YkTypography.caption(context).copyWith(color: secondaire)),
              ],
            ),
          ),
          YkIconButton(
            icon: Icons.chevron_right_rounded,
            label: 'Page suivante',
            isEnabled: page < nbPages,
            onPressed: page < nbPages ? () => onPage(page + 1) : null,
          ),
          YkIconButton(
            icon: Icons.last_page_rounded,
            label: 'Dernière page',
            isEnabled: page < nbPages,
            onPressed: page < nbPages ? () => onPage(nbPages) : null,
          ),
        ],
      ),
    );
  }
}
