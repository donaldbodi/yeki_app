// lib/core/design/components/media/yk_brand_logo.dart
//
// Logo YEKI : l'icône d'origine dans son disque bleu
// (`assets/images/yeki_logo_disque.png`), suivie si demandé du nom « Yéki »
// dans la police du logo. Utilisé par l'en-tête, le démarrage, l'onboarding
// et l'inscription, pour que la marque soit identique partout.

import 'package:flutter/material.dart' hide Text;
import 'package:yeki/core/i18n/texte.dart';

import '../../tokens/tokens.dart';

class YkBrandLogo extends StatelessWidget {
  const YkBrandLogo({
    super.key,
    this.size = 32,
    this.showName = true,
    this.nameColor,
    this.nameSize,
    this.showDisc = true,
  });

  /// Diamètre du disque.
  final double size;
  final bool showName;

  /// `false` : le nom « Yéki » seul, sans le disque (en-têtes et barres
  /// latérales depuis la v1.1.1).
  final bool showDisc;

  /// Couleur du nom ; par défaut l'accent du thème.
  final Color? nameColor;

  /// Taille du nom ; par défaut proportionnelle au disque.
  final double? nameSize;

  static const String asset = 'assets/images/yeki_logo_disque.png';

  @override
  Widget build(BuildContext context) {
    final disque = Image.asset(
      asset,
      width: size,
      height: size,
      // Le fichier fait 1024 px : décodé à la taille affichée.
      cacheWidth: (size * MediaQuery.devicePixelRatioOf(context)).round(),
      filterQuality: FilterQuality.medium,
      semanticLabel: showName ? null : 'Yéki',
    );
    if (!showName) return disque;
    if (!showDisc) {
      return Semantics(
        label: 'Yéki',
        excludeSemantics: true,
        child: Text(
          'Yéki',
          style: YkTypography.brand(size: nameSize ?? size * 0.84, color: nameColor ?? YkColors.accent(context)),
        ),
      );
    }
    return Semantics(
      label: 'Yéki',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          disque,
          SizedBox(width: size * 0.3),
          Text(
            'Yéki',
            style: YkTypography.brand(
              size: nameSize ?? size * 0.84,
              color: nameColor ?? YkColors.accent(context),
            ),
          ),
        ],
      ),
    );
  }
}
