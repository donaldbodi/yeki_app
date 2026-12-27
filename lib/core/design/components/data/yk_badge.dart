import 'package:flutter/material.dart' hide Text;
import 'package:yeki/core/i18n/texte.dart';

import '../../tokens/tokens.dart';

/// Variante de [YkBadge] — CDC_DESIGN §5.3.4.
enum YkBadgeVariant { numeric, dot, label }

/// Pastille — CDC_DESIGN §5.3.4 : numérique, point, ou étiquette.
class YkBadge extends StatelessWidget {
  const YkBadge({
    super.key,
    this.count,
    this.label,
    this.variant = YkBadgeVariant.numeric,
    this.color,
  }) : assert(
         variant != YkBadgeVariant.label || label != null,
         'YkBadge.label exige un libellé.',
       );

  final int? count;
  final String? label;
  final YkBadgeVariant variant;
  final Color? color;

  /// Teinte assombrie (ou éclaircie en mode sombre) : l'orange et le bleu
  /// clair étaient trop pâles pour un texte de 12 px.
  static Color _texte(BuildContext context, Color fond) {
    if (fond.computeLuminance() > 0.6) return fond;
    return YkColors.isDark(context)
        ? Color.lerp(fond, YkColors.textOnPrimary, 0.42)!
        : Color.lerp(fond, YkColors.primary900, 0.28)!;
  }

  @override
  Widget build(BuildContext context) {
    final bg = color ?? YkColors.error;

    switch (variant) {
      case YkBadgeVariant.numeric:
        if (count == null || count! <= 0) return const SizedBox.shrink();
        return Semantics(
          label: '$count',
          child: Container(
            padding: EdgeInsets.symmetric(horizontal: YkSpacing.xs, vertical: 2),
            constraints: const BoxConstraints(minWidth: 18),
            decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(YkRadius.full)),
            child: Text(
              count! > 99 ? '99+' : '$count',
              textAlign: TextAlign.center,
              style: YkTypography.caption(context).copyWith(color: YkColors.textOnPrimary),
            ),
          ),
        );
      case YkBadgeVariant.dot:
        return Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
        );
      case YkBadgeVariant.label:
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: bg.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(YkRadius.full),
            border: Border.all(color: bg.withValues(alpha: 0.22)),
          ),
          child: Text(
            label!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: YkTypography.caption(context).copyWith(color: _texte(context, bg), height: 1.2),
          ),
        );
    }
  }
}
