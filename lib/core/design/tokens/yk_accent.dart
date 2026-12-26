import 'package:flutter/widgets.dart';

/// Remplace la couleur d'accent pour tout le sous-arbre — ex. la couleur du
/// cours : `YkColors.accent`/`YkColors.onAccent` (donc tous les composants
/// `Yk*`) la lisent en priorité.
class YkAccent extends InheritedWidget {
  const YkAccent({super.key, required this.couleur, required super.child});

  final Color couleur;

  static Color? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<YkAccent>()?.couleur;

  @override
  bool updateShouldNotify(YkAccent oldWidget) => couleur != oldWidget.couleur;
}
