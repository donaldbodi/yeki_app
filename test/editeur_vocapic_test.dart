// Geste central du PicVoice : choisir une image, maintenir le micro, relâcher.
// Galerie, micro et dossier temporaire simulés par leurs canaux.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yeki/models/vocapic_models.dart';
import 'package:yeki/widgets/vocapic/editeur_vocapic.dart';

const _png =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==';

void main() {
  late Directory dossier;
  final appelsMicro = <String>[];

  setUp(() {
    dossier = Directory.systemTemp.createTempSync('vocapic');
    File('${dossier.path}/image.png').writeAsBytesSync(base64Decode(_png));
    File('${dossier.path}/voix.m4a').writeAsBytesSync([1, 2, 3, 4]);
    appelsMicro.clear();
    final canaux = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    canaux.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/image_picker'),
      (_) async => '${dossier.path}/image.png',
    );
    canaux.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => dossier.path,
    );
    canaux.setMockMethodCallHandler(const MethodChannel('com.llfbandit.record/messages'), (
      appel,
    ) async {
      appelsMicro.add(appel.method);
      return switch (appel.method) {
        'hasPermission' => true,
        'stop' => '${dossier.path}/voix.m4a',
        'getAmplitude' => {'current': -20.0, 'max': -5.0},
        _ => null,
      };
    });
  });

  tearDown(() => dossier.deleteSync(recursive: true));

  Future<ValueNotifier<List<SequenceVocapic>>> ouvrir(WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final sequences = ValueNotifier<List<SequenceVocapic>>(const []);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => ouvrirEditeurVocapic(context, sequences),
              child: const Text('Ouvrir'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Ouvrir'));
    await tester.pumpAndSettle();
    return sequences;
  }

  Future<void> laisserFaire(WidgetTester tester, [int ms = 150]) async {
    await tester.runAsync(() => Future<void>.delayed(Duration(milliseconds: ms)));
    await tester.pump(const Duration(milliseconds: 300));
  }

  /// Les lectures de fichiers réelles avancent d'une étape par cycle.
  Future<void> attendre(WidgetTester tester, bool Function() condition) async {
    for (var i = 0; i < 30 && !condition(); i++) {
      await laisserFaire(tester, 20);
    }
  }

  Future<void> choisirImage(WidgetTester tester) async {
    final consigne = find.text('Maintenez pour parler');
    await tester.tap(find.text('Galerie'));
    await attendre(tester, () => consigne.evaluate().isNotEmpty);
    expect(consigne, findsOneWidget);
  }

  testWidgets('maintenir enregistre, relâcher arrête et ajoute l\'image commentée', (tester) async {
    final sequences = await ouvrir(tester);
    for (var n = 1; n <= 2; n++) {
      await choisirImage(tester);
      final doigt = await tester.startGesture(tester.getCenter(find.byIcon(Icons.mic_rounded)));
      await laisserFaire(tester);
      expect(find.textContaining('Relâchez pour ajouter'), findsOneWidget);
      // Le doigt glisse hors du bouton : l'enregistrement continue.
      await doigt.moveBy(const Offset(0, 120));
      await laisserFaire(tester, 700);
      expect(sequences.value, hasLength(n - 1));

      await doigt.up();
      await attendre(tester, () => sequences.value.length == n);
      expect(sequences.value, hasLength(n));
      expect(sequences.value.last.audio, [1, 2, 3, 4]);
      expect(sequences.value.last.dureeMs, greaterThanOrEqualTo(700));
    }
    expect(appelsMicro.where((m) => m == 'start'), hasLength(2));
    expect(find.text('Terminer'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('un appui trop bref n\'ajoute rien et l\'explique', (tester) async {
    final sequences = await ouvrir(tester);
    await choisirImage(tester);
    final doigt = await tester.startGesture(tester.getCenter(find.byIcon(Icons.mic_rounded)));
    await laisserFaire(tester, 50);
    await doigt.up();
    await laisserFaire(tester);
    expect(sequences.value, isEmpty);
    expect(find.textContaining('Maintenez le bouton pendant que vous parlez'), findsOneWidget);
    expect(find.text('Maintenez pour parler'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  });
}
