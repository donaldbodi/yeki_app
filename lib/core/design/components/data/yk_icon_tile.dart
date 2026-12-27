import 'package:flutter/material.dart' hide Text;
import 'package:yeki/core/i18n/texte.dart';

import '../../tokens/tokens.dart';

/// Icône dans sa tuile teintée : cours, département, statistique…
class YkIconTile extends StatelessWidget {
  const YkIconTile({super.key, required this.icon, this.color, this.size = 44});

  final IconData icon;
  final Color? color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final couleur = color ?? YkColors.accent(context);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [couleur.withValues(alpha: 0.20), couleur.withValues(alpha: 0.09)],
        ),
        borderRadius: BorderRadius.circular(size * 0.32),
        border: Border.all(color: couleur.withValues(alpha: 0.18)),
      ),
      child: Icon(icon, color: couleur, size: size * 0.5),
    );
  }
}

/// Petite donnée « icône + texte » (« 12 leçons »), à aligner dans un [Wrap].
class YkMetric extends StatelessWidget {
  const YkMetric({super.key, required this.icon, required this.label, this.color});

  final IconData icon;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: color ?? YkColors.accent(context)),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            label,
            overflow: TextOverflow.ellipsis,
            style: YkTypography.caption(
              context,
            ).copyWith(color: YkColors.textSecondary(context), fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}
