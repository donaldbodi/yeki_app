import 'package:flutter/painting.dart';
import 'package:flutter/widgets.dart';

import 'colors.dart';

/// Matière « verre » YÉKI : surfaces translucides posées sur le fond
/// ambiant (`YkAmbiance`), bordées d'un trait lumineux d'un pixel.
///
/// Le flou réel (`BackdropFilter`) est coûteux : il est réservé aux éléments
/// uniques qui passent au-dessus d'un contenu (barre du bas, popups, en-têtes
/// épinglés). Les cartes, nombreuses dans les listes, n'utilisent que la
/// translucidité : même rendu sur un fond doux, sans ralentir les téléphones
/// modestes.
class YkGlass {
  YkGlass._();

  /// Intensité du flou des éléments flottants.
  static const double flou = 22;

  /// Remplissage d'une carte.
  static Gradient carte(BuildContext context) => _blanc(context, clair: (0.94, 0.72), sombre: (0.085, 0.04));

  /// Remplissage d'un popup : presque opaque, le texte doit rester net
  /// quel que soit ce qui se trouve derrière.
  static Gradient popup(BuildContext context) => YkColors.isDark(context)
      ? const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xF21A2932), Color(0xF2101A21)],
        )
      : _blanc(context, clair: (0.97, 0.90), sombre: (0, 0));

  /// Remplissage d'une barre flottante, floutée.
  static Gradient barre(BuildContext context) => YkColors.isDark(context)
      ? const LinearGradient(colors: [Color(0xCC16232B), Color(0xB3101A21)])
      : _blanc(context, clair: (0.86, 0.70), sombre: (0, 0));

  static Gradient _blanc(
    BuildContext context, {
    required (double, double) clair,
    required (double, double) sombre,
  }) {
    final (haut, bas) = YkColors.isDark(context) ? sombre : clair;
    const blanc = YkColors.textOnPrimary;
    return LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [blanc.withValues(alpha: haut), blanc.withValues(alpha: bas)],
    );
  }

  /// Trait de contour : lumière en haut à gauche, ombre bleutée en bas.
  static Gradient contour(BuildContext context, {Color? accent}) {
    const blanc = YkColors.textOnPrimary;
    if (accent != null) {
      return LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [accent.withValues(alpha: 0.55), accent.withValues(alpha: 0.18)],
      );
    }
    return LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: YkColors.isDark(context)
          ? [blanc.withValues(alpha: 0.18), blanc.withValues(alpha: 0.05)]
          : [blanc, YkColors.primary200.withValues(alpha: 0.55)],
    );
  }

  /// Dégradé plein d'une couleur d'action (bouton, tuile, en-tête).
  static Gradient plein(Color couleur) => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color.lerp(couleur, YkColors.textOnPrimary, 0.16)!,
      couleur,
      Color.lerp(couleur, YkColors.primary900, 0.18)!,
    ],
    stops: const [0, 0.55, 1],
  );

  /// Halo coloré sous un élément d'action.
  static List<BoxShadow> halo(Color couleur) => [
    BoxShadow(
      color: couleur.withValues(alpha: 0.30),
      blurRadius: 18,
      spreadRadius: -4,
      offset: const Offset(0, 8),
    ),
  ];
}
