// Page « Trouver un répétiteur » : la liste était toujours vide (mauvaise clé
// de réponse lue) et toute erreur du serveur passait pour une coupure réseau.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yeki/core/design/components/components.dart';
import 'package:yeki/core/network/api_client.dart';
import 'package:yeki/core/network/api_exception.dart';
import 'package:yeki/repositories/paiement_repository.dart';
import 'package:yeki/repositories/repetiteur_repository.dart';
import 'package:yeki/views/pages/apprenants/repetiteurs_page.dart';

class _ApiFactice implements ApiClient {
  _ApiFactice(this.repondre);

  final dynamic Function(Map<String, dynamic> query) repondre;
  final recherches = <Map<String, dynamic>>[];

  @override
  dynamic noSuchMethod(Invocation invocation) {
    final query = invocation.namedArguments[#query] as Map<String, dynamic>?;
    if (query == null) return Future<dynamic>.error(const ApiException(code: 'X', message: 'sans objet', fields: {}));
    recherches.add(query);
    return Future<dynamic>.sync(() => repondre(query));
  }
}

Map<String, dynamic> _reponse(List<Map<String, dynamic>> liste) =>
    {'matiere': 'Chimie', 'total': liste.length, 'repetiteurs': liste, 'tarif_mensuel': 7500};

const _jean = {'id': 7, 'nom': 'Jean Mbarga', 'matiere': 'Chimie', 'ville': 'Yaoundé', 'tarif': 9000};

Widget _page(_ApiFactice api) => MaterialApp(
  home: RepetiteursPage(
    coursId: '7',
    repetiteurRepository: RepetiteurRepository(apiClient: api),
    paiementRepository: PaiementRepository(apiClient: api),
  ),
);

void main() {
  testWidgets('affiche les répétiteurs renvoyés par le serveur', (tester) async {
    final api = _ApiFactice((_) => _reponse([_jean]));
    await tester.pumpWidget(_page(api));
    await tester.pumpAndSettle();

    expect(api.recherches, [
      {'cours_id': '7'},
    ]);
    expect(find.text('Jean Mbarga'), findsOneWidget);
    expect(find.text('9000 F/mois'), findsOneWidget);
  });

  testWidgets('affiche le message du serveur en cas d\'erreur', (tester) async {
    final api = _ApiFactice((_) => throw const ApiException(code: 'X', message: 'Cours introuvable.', fields: {}));
    await tester.pumpWidget(_page(api));
    await tester.pumpAndSettle();

    expect(find.text('Cours introuvable.'), findsOneWidget);
  });

  testWidgets('filtre par ville saisie sans accent, puis revient à toutes les villes', (tester) async {
    final api = _ApiFactice((q) => _reponse([if (q['ville'] == null) _jean]));
    await tester.pumpWidget(_page(api));
    await tester.pumpAndSettle();

    await tester.tap(find.byType(YkDropdown<String>));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'ngaoundere');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ngaoundéré').hitTestable().last);
    await tester.pumpAndSettle();

    expect(api.recherches.last, {'cours_id': '7', 'ville': 'Ngaoundéré'});
    expect(find.text('Aucun répétiteur à Ngaoundéré'), findsOneWidget);

    await tester.tap(find.widgetWithText(YkButton, 'Toutes les villes'));
    await tester.pumpAndSettle();

    expect(api.recherches.last, {'cours_id': '7'});
    expect(find.text('Jean Mbarga'), findsOneWidget);
  });
}
