import 'package:flutter/material.dart' hide Text;
import 'package:yeki/core/i18n/texte.dart';

import '../../tokens/tokens.dart';
import '../feedback/yk_skeleton.dart';

String _sansAccents(String texte) {
  const accents = 'àâäáãçéèêëíîïìñóôöòõúùûüÿ';
  const simples = 'aaaaaceeeeiiiinooooouuuuy';
  final s = texte.toLowerCase();
  return String.fromCharCodes([
    for (final c in s.codeUnits)
      switch (accents.indexOf(String.fromCharCode(c))) {
        -1 => c,
        final i => simples.codeUnitAt(i),
      },
  ]);
}

class YkDropdownItem<T> {
  const YkDropdownItem({required this.value, required this.label, this.icon});
  final T value;
  final String label;
  final IconData? icon;
}

/// Liste déroulante générique — CDC_DESIGN §5.3.2. Recherche intégrée
/// automatiquement au-delà de 10 items (`DropdownMenu.enableFilter`,
/// widget Material natif — pas de recherche/filtre réécrite à la main).
class YkDropdown<T> extends StatelessWidget {
  const YkDropdown({
    super.key,
    required this.items,
    required this.value,
    required this.onChanged,
    required this.label,
    this.hint,
    this.isLoading = false,
    this.emptyMessage = 'Aucun résultat',
  });

  final List<YkDropdownItem<T>> items;
  final T? value;
  final ValueChanged<T?> onChanged;
  final String label;
  final String? hint;
  final bool isLoading;
  final String emptyMessage;

  @override
  Widget build(BuildContext context) {
    if (isLoading) return const YkSkeleton.line(height: 56);

    if (items.isEmpty) {
      return InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          filled: true,
          fillColor: YkColors.surfaceVariant(context),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(YkRadius.sm)),
        ),
        child: Text(
          emptyMessage,
          style: YkTypography.bodyMd(context).copyWith(color: YkColors.textSecondary(context)),
        ),
      );
    }

    return DropdownMenu<T>(
      initialSelection: value,
      label: Text(label, maxLines: 1, softWrap: false, overflow: TextOverflow.ellipsis),
      textStyle: YkTypography.bodyMd(context).copyWith(color: YkColors.textPrimary(context)),
      trailingIcon: const Icon(Icons.keyboard_arrow_down_rounded, size: 22),
      selectedTrailingIcon: const Icon(Icons.keyboard_arrow_up_rounded, size: 22),
      menuStyle: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(YkColors.surface(context)),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        elevation: const WidgetStatePropertyAll(10),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(YkRadius.lg),
            side: BorderSide(color: YkColors.border(context)),
          ),
        ),
      ),
      hintText: hint,
      enableFilter: items.length > 10,
      // « yaounde » doit trouver « Yaoundé ».
      filterCallback: items.length > 10
          ? (entrees, saisie) {
              final cherche = _sansAccents(saisie.trim());
              return [
                for (final e in entrees)
                  if (_sansAccents(e.label).contains(cherche)) e,
              ];
            }
          : null,
      requestFocusOnTap: true,
      width: double.infinity,
      onSelected: (v) => onChanged(v),
      dropdownMenuEntries: [
        for (final item in items)
          DropdownMenuEntry<T>(
            value: item.value,
            label: item.label,
            leadingIcon: item.icon != null ? Icon(item.icon) : null,
          ),
      ],
      inputDecorationTheme: InputDecorationTheme(
        contentPadding: EdgeInsets.only(left: YkSpacing.sm),
        labelStyle: YkTypography.bodyMd(context).copyWith(color: YkColors.textSecondary(context)),
        filled: true,
        fillColor: YkColors.surface(context).withValues(alpha: 0.82),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: YkColors.border(context)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: YkColors.border(context)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: YkColors.accent(context), width: 1.6),
        ),
      ),
    );
  }
}
