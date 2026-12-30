import 'dart:typed_data';
import 'dart:ui' as ui;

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
    this.decoupe = true,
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

  /// Découpe le contenu à l'arrondi. À couper (`false`) quand la marge
  /// intérieure tient déjà le contenu loin des coins : une découpe arrondie
  /// par carte se paie à chaque image du défilement.
  final bool decoupe;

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
        // En sombre, une ombre bleu nuit sur fond bleu nuit ne se voit pas :
        // inutile de la calculer.
        boxShadow: YkColors.isDark(context) ? null : ombre,
      ),
      child: decoupe ? ClipRRect(borderRadius: radius, child: child) : child,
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

/// Fond ambiant de toutes les pages : des halos bleus très doux, sans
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

/// Peint le fond et ses halos en UNE passe.
///
/// Jusqu'à la v1.1.6, le fond était un aplat plus deux ou trois dégradés
/// radiaux, chacun sur tout l'écran. Sur Android, Flutter (Impeller) ne garde
/// aucun rendu en cache : ces trois ou quatre plein écran étaient recalculés à
/// chaque image, sur toutes les pages. Les mêmes couleurs sont désormais
/// calculées une fois, aux nœuds d'une grille, et la carte graphique n'a plus
/// qu'à les interpoler.
class _AmbiancePainter extends CustomPainter {
  const _AmbiancePainter(this.sombre);

  final bool sombre;

  static const int _colonnes = 16;
  static const int _lignes = 28;

  /// Grilles déjà calculées (une par taille d'écran et par thème).
  static final Map<(Size, bool), ui.Vertices> _grilles = {};

  static ui.Vertices _grille(Size size, bool sombre) {
    final cle = (size, sombre);
    final connue = _grilles[cle];
    if (connue != null) return connue;
    // Fenêtre redimensionnée en continu (web) : on ne garde que les dernières.
    if (_grilles.length >= 8) _grilles.clear();
    return _grilles[cle] = _calculer(size, sombre);
  }

  static ui.Vertices _calculer(Size size, bool sombre) {
    final zone = Offset.zero & size;
    final fond = sombre ? YkColors.fondSombre : YkColors.fondClair;
    final halos = sombre
        ? [
            (const Alignment(-1, -0.9), 0.55, YkColors.primary600, 0.34),
            (const Alignment(1.2, 0.35), 0.50, YkColors.primary700, 0.38),
          ]
        : [
            (const Alignment(-1.1, -0.9), 0.55, YkColors.primary300, 0.34),
            (const Alignment(1.2, 0.2), 0.50, YkColors.primary200, 0.55),
            (const Alignment(-0.8, 1.2), 0.45, YkColors.primary100, 0.75),
          ];

    Color couleurEn(Offset p) {
      var couleur = fond;
      for (final (centre, rayon, teinte, alpha) in halos) {
        final distance = (p - centre.withinRect(zone)).distance / (size.longestSide * rayon);
        if (distance < 1) {
          couleur = Color.alphaBlend(teinte.withValues(alpha: alpha * (1 - distance)), couleur);
        }
      }
      return couleur;
    }

    const parLigne = _colonnes + 1;
    final positions = Float32List(parLigne * (_lignes + 1) * 2);
    final couleurs = Int32List(parLigne * (_lignes + 1));
    for (var l = 0; l <= _lignes; l++) {
      for (var c = 0; c <= _colonnes; c++) {
        final i = l * parLigne + c;
        final p = Offset(size.width * c / _colonnes, size.height * l / _lignes);
        positions[2 * i] = p.dx;
        positions[2 * i + 1] = p.dy;
        couleurs[i] = couleurEn(p).toARGB32();
      }
    }
    final indices = Uint16List(_colonnes * _lignes * 6);
    var k = 0;
    for (var l = 0; l < _lignes; l++) {
      for (var c = 0; c < _colonnes; c++) {
        final a = l * parLigne + c;
        for (final i in [a, a + 1, a + parLigne, a + 1, a + parLigne + 1, a + parLigne]) {
          indices[k++] = i;
        }
      }
    }
    return ui.Vertices.raw(ui.VertexMode.triangles, positions, colors: couleurs, indices: indices);
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    canvas.drawVertices(_grille(size, sombre), BlendMode.dst, Paint());
  }

  @override
  bool shouldRepaint(_AmbiancePainter ancien) => ancien.sombre != sombre;
}
