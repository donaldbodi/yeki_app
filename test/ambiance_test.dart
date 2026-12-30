import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yeki/core/design/components/containers/yk_card.dart';
import 'package:yeki/core/design/components/containers/yk_glass_panel.dart';
import 'package:yeki/core/design/theme/yeki_theme.dart';
import 'package:yeki/core/design/tokens/tokens.dart';

/// Fluidité sur Android (v1.1.7) : le fond ambiant et les cartes sont peints
/// sur toutes les pages, à chaque image. Ces tests gardent leur rendu ET leur
/// légèreté.
void main() {
  const taille = Size(360, 780);

  /// Couleur de référence : aplat puis halos radiaux superposés.
  Color attendue(Offset p, bool sombre) {
    final zone = Offset.zero & taille;
    var c = sombre ? YkColors.fondSombre : YkColors.fondClair;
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
    for (final (a, r, teinte, alpha) in halos) {
      final d = (p - a.withinRect(zone)).distance / (taille.longestSide * r);
      if (d < 1) c = Color.alphaBlend(teinte.withValues(alpha: alpha * (1 - d)), c);
    }
    return c;
  }

  for (final sombre in [false, true]) {
    testWidgets('le fond ambiant garde ses couleurs (${sombre ? 'sombre' : 'clair'})', (tester) async {
      tester.view.physicalSize = taille;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final cle = GlobalKey();
      await tester.pumpWidget(
        MaterialApp(
          theme: sombre ? YekiTheme.dark() : YekiTheme.light(),
          home: RepaintBoundary(
            key: cle,
            child: const YkAmbiance(child: SizedBox.expand()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      late ByteData octets;
      await tester.runAsync(() async {
        final image = await (cle.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage();
        octets = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
      });
      for (var y = 4; y < taille.height; y += 31) {
        for (var x = 4; x < taille.width; x += 29) {
          final i = (y * taille.width.toInt() + x) * 4;
          final c = attendue(Offset(x + 0.5, y + 0.5), sombre);
          for (final (k, v) in [(0, c.r), (1, c.g), (2, c.b)]) {
            expect(octets.getUint8(i + k), closeTo(v * 255, 3), reason: 'pixel ($x, $y), canal $k');
          }
        }
      }
    });
  }

  testWidgets('une carte ordinaire ne découpe pas son contenu, une carte sans marge si', (tester) async {
    Future<void> monter(EdgeInsets? marge) => tester.pumpWidget(
      MaterialApp(
        theme: YekiTheme.light(),
        home: Scaffold(body: YkCard(padding: marge, child: const Text('Carte'))),
      ),
    );
    final decoupes = find.descendant(of: find.byType(YkCard), matching: find.byType(ClipRRect));
    await monter(null);
    expect(decoupes, findsNothing);
    await monter(EdgeInsets.zero);
    expect(decoupes, findsOneWidget);
  });

  testWidgets('une carte au repos ne porte qu\'une ombre, et aucune en sombre', (tester) async {
    expect(YkElevation.e1, hasLength(1));
    await tester.pumpWidget(
      MaterialApp(
        theme: YekiTheme.dark(),
        home: const Scaffold(body: YkCard(child: Text('Carte'))),
      ),
    );
    final boite = tester.widget<DecoratedBox>(
      find.descendant(of: find.byType(YkGlassPanel), matching: find.byType(DecoratedBox)).first,
    );
    expect((boite.decoration as BoxDecoration).boxShadow, isNull);
  });
}
