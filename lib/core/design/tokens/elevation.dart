import 'package:flutter/painting.dart';

import 'colors.dart';

/// Élévation — CDC_DESIGN §3.5.
///
/// Ombres douces, jamais noires : la couleur d'ombre est [YkColors.primary900]
/// à faible opacité, ce qui donne une ombre teintée qui « appartient » à la
/// palette.
class YkElevation {
  YkElevation._();

  /// À plat (fond) — aucune ombre.
  static const List<BoxShadow> e0 = [];

  /// Carte au repos : une seule ombre courte. Le trait d'un pixel dessine
  /// déjà le bord ; deux ombres floues par carte ralentissaient le
  /// défilement (v1.1.7).
  static const List<BoxShadow> e1 = [
    BoxShadow(
      color: Color(0x140B2C41), // primary900 @ 8%
      offset: Offset(0, 3),
      blurRadius: 10,
      spreadRadius: -2,
    ),
  ];

  /// Carte survolée, barre d'app.
  static const List<BoxShadow> e2 = [
    BoxShadow(
      color: Color(0x140B2C41), // primary900 @ 8%
      offset: Offset(0, 4),
      blurRadius: 12,
    ),
  ];

  /// Bottom sheet, menu.
  static const List<BoxShadow> e3 = [
    BoxShadow(
      color: Color(0x1A0B2C41), // primary900 @ 10%
      offset: Offset(0, 8),
      blurRadius: 18,
    ),
  ];

  /// Dialog modal, FAB étendu.
  static const List<BoxShadow> e4 = [
    BoxShadow(
      color: Color(0x380B2C41), // primary900 @ 22%
      offset: Offset(0, 12),
      blurRadius: 28,
    ),
  ];
}
