import 'package:flutter/material.dart';

import '../../tokens/tokens.dart';

/// Panneau de verre : brique commune des cartes, popups et barres.
class YkGlassPanel extends StatelessWidget {
  const YkGlassPanel({
    super.key,
    required this.child,
    required this.radius,
    this.remplissage,
    this.contour,
    this.ombre = YkElevation.e1,
    this.flou = false,
  });

  final Widget child;
  final BorderRadius radius;

  /// Par défaut, celui d'une carte ([YkGlass.carte]).
  final Gradient? remplissage;

  /// Par défaut, le trait lumineux neutre ([YkGlass.contour]).
  final Gradient? contour;
  final List<BoxShadow> ombre;

  /// Conservé pour compatibilité. Le flou réel a été retiré (v1.1.1) : il
  /// recalculait tout ce qui passe dessous à chaque image et ralentissait
  /// l'app sur le web et les téléphones modestes. Un panneau « flottant »
  /// reçoit à la place un remplissage presque opaque ([YkGlass.barre],
  /// [YkGlass.popup]).
  final bool flou;

  @override
  Widget build(BuildContext context) {
    // Un seul décor, sans calque de peinture supplémentaire : remplissage,
    // trait d'un pixel (teinte prise dans le dégradé de contour) et ombre.
    final couleurs = (contour ?? YkGlass.contour(context)).colors;
    final trait = Color.lerp(couleurs.first, couleurs.last, 0.4)!;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: remplissage ?? YkGlass.carte(context),
        borderRadius: radius,
        border: Border.all(color: trait),
        boxShadow: ombre,
      ),
      child: ClipRRect(borderRadius: radius, child: child),
    );
  }
}

/// Trait d'un pixel en dégradé, net quel que soit l'arrondi.
class YkContourPainter extends CustomPainter {
  const YkContourPainter({required this.radius, required this.degrade});

  final BorderRadius radius;
  final Gradient degrade;

  @override
  void paint(Canvas canvas, Size size) {
    final zone = Offset.zero & size;
    canvas.drawRRect(
      radius.toRRect(zone).deflate(0.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..shader = degrade.createShader(zone),
    );
  }

  @override
  bool shouldRepaint(YkContourPainter ancien) => ancien.radius != radius || ancien.degrade != degrade;
}

/// Fond ambiant de toutes les pages : deux halos bleus très doux, sans
/// lesquels le verre n'aurait rien à laisser transparaître. Posé une seule
/// fois, par `YekiTheme` (transition de page).
class YkAmbiance extends StatelessWidget {
  const YkAmbiance({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.passthrough,
      children: [
        Positioned.fill(
          child: RepaintBoundary(child: CustomPaint(painter: _AmbiancePainter(YkColors.isDark(context)))),
        ),
        child,
      ],
    );
  }
}

class _AmbiancePainter extends CustomPainter {
  const _AmbiancePainter(this.sombre);

  final bool sombre;

  @override
  void paint(Canvas canvas, Size size) {
    final zone = Offset.zero & size;
    canvas.drawRect(zone, Paint()..color = sombre ? YkColors.fondSombre : YkColors.fondClair);

    void halo(Alignment centre, double rayon, Color couleur) {
      final c = centre.withinRect(zone);
      final r = size.longestSide * rayon;
      canvas.drawRect(
        zone,
        Paint()
          ..shader = RadialGradient(
            colors: [couleur, couleur.withValues(alpha: 0)],
          ).createShader(Rect.fromCircle(center: c, radius: r)),
      );
    }

    if (sombre) {
      halo(const Alignment(-1, -0.9), 0.55, YkColors.primary600.withValues(alpha: 0.34));
      halo(const Alignment(1.2, 0.35), 0.50, YkColors.primary700.withValues(alpha: 0.38));
    } else {
      halo(const Alignment(-1.1, -0.9), 0.55, YkColors.primary300.withValues(alpha: 0.34));
      halo(const Alignment(1.2, 0.2), 0.50, YkColors.primary200.withValues(alpha: 0.55));
      halo(const Alignment(-0.8, 1.2), 0.45, YkColors.primary100.withValues(alpha: 0.75));
    }
  }

  @override
  bool shouldRepaint(_AmbiancePainter ancien) => ancien.sombre != sombre;
}
