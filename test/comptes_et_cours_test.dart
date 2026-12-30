// Nom court des enseignants, badge « Nouveau » (3 jours), liste « Mes comptes ».
import 'package:flutter_test/flutter_test.dart';
import 'package:yeki/core/design/components/components.dart';
import 'package:yeki/core/utils/nom_court.dart';
import 'package:yeki/features/comptes/presentation/mes_comptes_sheet.dart';
import 'package:yeki/services/comptes_appareil.dart';
import 'package:yeki/services/update_service.dart';
import 'package:yeki/utils/cours_icons.dart';
import 'package:yeki/views/pages/apprenants/formations_models.dart';
import 'package:flutter/material.dart';

void main() {
  group('nomCourt', () {
    test('garde les deux premiers noms', () {
      expect(nomCourt('Ngono Mbarga Essomba Jean Pierre'), 'Ngono Mbarga');
      expect(nomCourt('  Awa   Bello '), 'Awa Bello');
      expect(nomCourt('Paul'), 'Paul');
      expect(nomCourt(null), '');
    });
  });

  group('CoursItem.estNouveau', () {
    test('nouveau pendant 3 jours après la création seulement', () {
      final cree = DateTime(2026, 12, 1, 10);
      final cours = CoursItem.fromJson({'id': 1, 'title': 'Maths', 'created_at': cree.toIso8601String()});
      expect(cours.estNouveau(cree.add(const Duration(days: 2, hours: 23))), isTrue);
      expect(cours.estNouveau(cree.add(const Duration(days: 3))), isFalse);
      expect(CoursItem.fromJson({'id': 2, 'title': 'Sans date'}).estNouveau(), isFalse);
    });

    test("l'icône choisie à la création est lue", () {
      final cours = CoursItem.fromJson({'id': 1, 'title': 'Maths', 'icon': 'calculate'});
      expect(iconePourNom(cours.icon), Icons.calculate);
    });
  });

  group('assemblerComptes', () {
    test('compte ouvert en tête, sans doublon, comptes liés masqués exclus', () {
      final lignes = assemblerComptes(
        actuel: {'id': 1, 'username': 'awa', 'nom': 'Awa Bello', 'role': 'apprenant', 'actuel': true},
        lies: [
          {'id': 2, 'username': 'awa_tc', 'role': 'apprenant'},
          {'id': 3, 'username': 'awa_td', 'role': 'apprenant'},
        ],
        appareil: const [
          CompteAppareil(id: 1, username: 'awa', nom: 'Awa Bello', role: 'apprenant'),
          CompteAppareil(id: 9, username: 'prof', nom: 'Prof X', role: 'enseignant'),
          CompteAppareil(id: 2, username: 'awa_tc', nom: 'Awa Bello', role: 'apprenant'),
        ],
        masques: {3},
      );
      expect([for (final l in lignes) l.id], [1, 9, 2]);
      expect(lignes.first.actuel, isTrue);
      expect(lignes[1].lie, isFalse);
      expect(lignes[2].lie, isTrue);
      expect(lignes[2].surAppareil, isTrue);
    });
  });

  testWidgets('YkPagination : flèches désactivées aux extrémités', (tester) async {
    var page = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: YkPagination(page: 1, nbPages: 3, total: 45, onPage: (p) => page = p)),
      ),
    );
    expect(find.text('Page 1 / 3'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.chevron_right_rounded));
    expect(page, 2);
    expect(YkPagination.pagesPour(45, 20), 3);
    expect(YkPagination.pagesPour(0, 20), 1);
  });

  test('mise à jour : nom du fichier APK et build relu pour le nettoyage', () {
    final info = UpdateInfo(
      latestVersion: 29,
      currentVersion: 28,
      versionName: 'v1.2.0',
      downloadUrl: 'https://exemple.test/yeki.apk',
      changelog: '',
      forceUpdate: false,
    );
    expect(UpdateService.nomFichier(info), 'yeki_1.2.0_29.apk');
    expect(UpdateService.buildDuFichier('yeki_1.2.0_29.apk'), 29);
    expect(UpdateService.buildDuFichier('yeki_1.2.0_29.apk.part'), isNull);
    expect(UpdateService.buildDuFichier('autre.txt'), isNull);
  });
}
