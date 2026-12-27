import 'package:flutter/material.dart' hide Text;
import 'package:yeki/core/i18n/texte.dart';

import '../../tokens/tokens.dart';

/// Variante de [YkChip] — CDC_DESIGN §5.3.1.
enum YkChipVariant { filter, input, assist, suggestion }

/// Puce — CDC_DESIGN §5.3.1. `accentColor` (ex. couleur de cours) est
/// reçu de l'appelant, jamais lu depuis `YkCourseColors.palette`
/// directement.
class YkChip extends StatelessWidget {
  const YkChip({
    super.key,
    required this.label,
    this.variant = YkChipVariant.assist,
    this.selected = false,
    this.onSelected,
    this.onDeleted,
    this.onPressed,
    this.accentColor,
    this.avatar,
  });

  final String label;
  final YkChipVariant variant;

  /// Utilisé pour [YkChipVariant.filter].
  final bool selected;
  final ValueChanged<bool>? onSelected;

  /// Utilisé pour [YkChipVariant.input].
  final VoidCallback? onDeleted;

  /// Utilisé pour [YkChipVariant.assist]/[YkChipVariant.suggestion].
  final VoidCallback? onPressed;

  final Color? accentColor;
  final Widget? avatar;

  @override
  Widget build(BuildContext context) {
    final accent = accentColor ?? YkColors.accent(context);
    final labelStyle = YkTypography.bodySm(context);

    switch (variant) {
      case YkChipVariant.filter:
        return FilterChip(
          label: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: labelStyle.copyWith(
              color: selected ? accent : YkColors.textPrimary(context),
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
          selected: selected,
          // Bug corrigé : plusieurs écrans passent `onPressed` à une puce
          // filtre (type de formation, mode, placement des cycles…) — ignoré
          // jusqu'ici, la puce restait désactivée et impossible à choisir.
          onSelected: onSelected ?? (onPressed == null ? null : (_) => onPressed!()),
          // Le thème peint en blanc l'icône d'une puce choisie : illisible ici.
          avatar: avatar == null ? null : IconTheme.merge(data: IconThemeData(color: accent), child: avatar!),
          selectedColor: accent.withValues(alpha: 0.16),
          checkmarkColor: accent,
          // Avec une icône, la coche la recouvrirait d'un disque sombre.
          showCheckmark: avatar == null,
          side: BorderSide(color: selected ? accent.withValues(alpha: 0.55) : YkColors.border(context)),
          backgroundColor: YkColors.surface(context).withValues(alpha: 0.75),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(YkRadius.full)),
        );
      case YkChipVariant.input:
        return InputChip(
          label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: labelStyle),
          onDeleted: onDeleted,
          avatar: avatar,
          side: BorderSide(color: YkColors.border(context)),
          backgroundColor: YkColors.surface(context).withValues(alpha: 0.75),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(YkRadius.full)),
        );
      case YkChipVariant.assist:
        return ActionChip(
          label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: labelStyle.copyWith(color: accent)),
          onPressed: onPressed,
          avatar: avatar,
          side: BorderSide(color: accent.withValues(alpha: 0.4)),
          backgroundColor: accent.withValues(alpha: 0.08),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(YkRadius.full)),
        );
      case YkChipVariant.suggestion:
        return ActionChip(
          label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: labelStyle),
          onPressed: onPressed,
          avatar: avatar,
          side: BorderSide(color: YkColors.border(context)),
          backgroundColor: Colors.transparent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(YkRadius.full)),
        );
    }
  }
}
