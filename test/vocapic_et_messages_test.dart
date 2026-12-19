import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:yeki/core/design/components/components.dart';
import 'package:yeki/core/design/tokens/tokens.dart';
import 'package:yeki/core/router/route_guard_metadata.dart';
import 'package:yeki/core/router/route_names.dart';
import 'package:yeki/models/vocapic_models.dart';
import 'package:yeki/services/brouillons_preoccupation_service.dart';
import 'package:yeki/widgets/formulaire_preoccupation.dart';

SequenceVocapic _sequence(int ms) => SequenceVocapic.locale(
  image: Uint8List.fromList([1, 2, 3]),
  audio: Uint8List.fromList([4, 5]),
  extension: 'm4a',
  dureeMs: ms,
);

void main() {
  testWidgets('YkSnack reste cliquable au-dessus d\'un formulaire modal', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (page) => Scaffold(
            body: TextButton(
              onPressed: () => showModalBottomSheet<void>(
                context: page,
                isScrollControlled: true,
                builder: (feuille) => SizedBox(
                  height: 600,
                  child: TextButton(
                    onPressed: () => YkSnack.error(feuille, 'Champ requis'),
                    child: const Text('Valider'),
                  ),
                ),
              ),
              child: const Text('Ouvrir'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Ouvrir'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Valider'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    // `hitTestable` : visible ET au premier plan.
    expect(find.text('Champ requis').hitTestable(), findsOneWidget);

    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    expect(find.text('Champ requis'), findsNothing);
    expect(find.text('Valider'), findsOneWidget, reason: 'le formulaire reste ouvert');
  });

  testWidgets('YkAccent impose la couleur du cours aux composants', (tester) async {
    late Color accent;
    late Color texte;
    await tester.pumpWidget(
      MaterialApp(
        home: YkAccent(
          couleur: Colors.yellow,
          child: Builder(
            builder: (context) {
              accent = YkColors.accent(context);
              texte = YkColors.onAccent(context);
              return const SizedBox();
            },
          ),
        ),
      ),
    );
    expect(accent, Colors.yellow);
    expect(texte, isNot(YkColors.textOnPrimary), reason: 'blanc illisible sur jaune');
  });

  test('les leçons sont ouvertes à tous les rôles connectés', () {
    for (final route in [AppRoute.leconDetail, AppRoute.leconLecture]) {
      for (final role in ['apprenant', ...kEnseignantRoles]) {
        expect(routeAccessByName[route]!.allows(role), isTrue, reason: '$route / $role');
      }
      expect(routeAccessByName[route]!.allows(null), isFalse);
    }
  });

  test('Vocapic reçu du serveur : ordre conservé, entrées incomplètes ignorées', () {
    final liste = SequenceVocapic.listeDepuisJson([
      {'id': 1, 'image_url': 'https://x/a.jpg', 'audio_url': 'https://x/a.webm', 'duree_ms': 1500},
      {'id': 2, 'image_url': null, 'audio_url': 'https://x/b.m4a'},
      {'id': 3, 'image_url': 'https://x/c.jpg', 'audio_url': 'https://x/c.m4a', 'duree_ms': 61000},
    ]);
    expect(liste.map((s) => s.imageUrl), ['https://x/a.jpg', 'https://x/c.jpg']);
    expect(liste.map((s) => s.typeAudio), ['audio/webm', 'audio/mp4']);
    expect(resumeVocapic(liste), '2 images · 1:03');
    expect(SequenceVocapic.listeDepuisJson(null), isEmpty);
  });

  test('un brouillon complet survit au stockage Hive', () async {
    final dossier = Directory.systemTemp.createTempSync('yeki_hive');
    addTearDown(() async {
      await Hive.close();
      dossier.deleteSync(recursive: true);
    });
    Hive.init(dossier.path);
    var box = await Hive.openLazyBox<dynamic>('essai');
    final brouillon = BrouillonPreoccupation(
      id: 42,
      contexte: const ContextePreoccupation(
        source: 'lecon',
        leconId: 7,
        leconTitre: 'Optique',
        coursId: 3,
      ),
      texte: 'Bonjour',
      image: Uint8List.fromList([9, 8]),
      vocapic: [_sequence(1000), _sequence(2000)],
    );
    await box.put('1:42', brouillon.versMap());
    await box.close();
    box = await Hive.openLazyBox<dynamic>('essai');
    final relu = BrouillonPreoccupation.depuisMap(await box.get('1:42') as Map);
    expect(relu.texte, 'Bonjour');
    expect(relu.contexte.titreSource, 'Optique');
    expect(relu.image, [9, 8]);
    expect(relu.audio, isNull);
    expect(relu.vocapic.map((s) => s.dureeMs), [1000, 2000]);
    expect(relu.vocapic.first.audio, [4, 5]);
  });

  test('la saisie ne se garde que si elle a été modifiée', () {
    final saisie = SaisiePreoccupation(const ContextePreoccupation(), texteInitial: 'Prérempli');
    addTearDown(saisie.dispose);
    expect(saisie.aSauver, isFalse);
    saisie.vocapic.value = [_sequence(800)];
    expect(saisie.aSauver, isTrue);
    saisie.vider();
    expect(saisie.estVide, isTrue);
    expect(saisie.aSauver, isFalse);
  });
}
