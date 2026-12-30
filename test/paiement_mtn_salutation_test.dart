// Instructions Orange / MTN du paiement manuel, salutation selon l'heure et
// règles du mode gratuit pour les exercices.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yeki/core/design/components/components.dart';
import 'package:yeki/core/utils/salutation.dart';
import 'package:yeki/features/exercices_cours/presentation/exercices_cours_page.dart';
import 'package:yeki/features/exercices_cours/presentation/widgets/exercice_card.dart';
import 'package:yeki/models/exercice_models.dart';

Future<void> _ouvrirInstructions(WidgetTester tester) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => YkButton(
            label: 'Ouvrir',
            onPressed: () => YkManualPaymentFlow.show(
              context,
              sens: YkPaiementSens.paiement,
              montant: 2500,
              titre: 'Abonnement',
              ussdOrange: '#150*1*1*690112233*{montant}*2*1#',
              ussdMtn: '*126#',
              numeroDepotOrange: '690112233',
              numeroDepotMtn: '677445566',
              nomAfficheDepot: 'Jean Dupont',
              whatsappServiceClient: '237600000000',
              delaiValidationMinutes: 60,
              onSoumettre: (_) async => {'id': 1, 'statut': 'en_attente'},
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Ouvrir'));
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.text('Suivant'));
  await tester.tap(find.text('Suivant'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Orange : code complet avec le montant saisi et le nom affiché', (tester) async {
    await _ouvrirInstructions(tester);
    expect(find.text('#150*1*1*690112233*2500*2*1#'), findsOneWidget);
    expect(find.text('Jean Dupont'), findsOneWidget);
  });

  testWidgets('MTN : *126# seul, puis les étapes avec le numéro à copier', (tester) async {
    await _ouvrirInstructions(tester);
    await tester.tap(find.text('MTN MoMo'));
    await tester.pumpAndSettle();
    expect(find.text('*126#'), findsOneWidget);
    expect(find.text('Tapez *126#.'), findsOneWidget);
    expect(find.text('Tapez 1.'), findsNWidgets(2));
    expect(find.text('677445566'), findsOneWidget);
    expect(find.text('Tapez 1 #, puis validez avec votre code PIN.'), findsOneWidget);
    expect(find.text('Jean Dupont'), findsOneWidget);
  });

  test('salutation selon l\'heure', () {
    expect(salutationSelonHeure(DateTime(2026, 12, 22, 8)), 'Bonjour');
    expect(salutationSelonHeure(DateTime(2026, 12, 22, 11, 59)), 'Bonjour');
    expect(salutationSelonHeure(DateTime(2026, 12, 22, 12)), 'Bon après-midi');
    expect(salutationSelonHeure(DateTime(2026, 12, 22, 18)), 'Bonsoir');
    expect(salutationSelonHeure(DateTime(2026, 12, 22, 23, 30)), 'Bonsoir');
  });

  ExerciceListItem exercice(int etoiles) => ExerciceListItem(
        id: etoiles,
        titre: 'Exercice $etoiles',
        enonce: '',
        etoiles: etoiles,
        dureeMinutes: 10,
        tentativesMax: 2,
        nbQuestions: 3,
        typeExercice: 'general',
        estEpreuve: false,
      );

  testWidgets('mode gratuit : exercice 2 étoiles visible mais à débloquer', (tester) async {
    var debloque = false;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ListView(children: [
          ExerciceCard(exercice: exercice(1), courseColor: const Color(0xFF2884A0), canEdit: false, onTraiter: () {}),
          ExerciceCard(
            exercice: exercice(2),
            courseColor: const Color(0xFF2884A0),
            canEdit: false,
            verrouille: true,
            onTraiter: () => debloque = true,
          ),
        ]),
      ),
    ));
    expect(find.text('Traiter'), findsOneWidget);
    expect(find.text('Débloquer'), findsOneWidget);
    await tester.tap(find.text('Débloquer'));
    expect(debloque, isTrue);
  });

  testWidgets("la page d'exercices s'ouvre en mode gratuit", (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: ExercicesCoursPage(coursId: '1', coursTitre: 'Cours', courseColor: Color(0xFF2884A0), modeGratuit: true),
      ),
    ));
    await tester.pump(const Duration(seconds: 2));
    expect(tester.takeException(), isNull);
  });
}
