// Brouillon d'une épreuve photographiée : forme de réponse, vérifications et
// corps envoyés au serveur (devoir ou exercice).
import 'package:flutter_test/flutter_test.dart';
import 'package:yeki/features/devoirs_cours/presentation/copie_eleve_pdf.dart';
import 'package:yeki/features/import_epreuve/presentation/import_epreuve_controller.dart';

ImportEpreuveController _brouillon(CibleImport cible) {
  final c = ImportEpreuveController(cible: cible, cibleId: 7);
  c.enonces.addAll([
    EnonceBrouillon(html: '<p>Exercice 1</p>', questions: [
      QuestionBrouillon(html: '<p>Q1</p>', points: 2, choix: ['uniforme', 'accéléré']),
      QuestionBrouillon(html: '<p>Q2</p>', points: 1, choix: []),
    ]),
    EnonceBrouillon(html: '<p>Exercice 2</p>', questions: [
      QuestionBrouillon(html: '<p>Q3</p>', points: 1.5, choix: []),
    ]),
  ]);
  return c;
}

void main() {
  test('devoir en réponse directe : correction manuelle, réponse attendue facultative', () {
    final c = _brouillon(CibleImport.devoir)..choisirForme(FormeReponse.directe);
    expect(c.verifier(), isNull);
    final corps = c.corpsDevoir();
    expect(corps['type_correction'], 'manuel');
    final enonces = corps['enonces'] as List;
    expect(enonces, hasLength(2));
    expect((enonces[0]['questions'] as List).first['type_question'], 'texte');
  });

  test('QCM : deux propositions et une bonne réponse exigées', () {
    final c = _brouillon(CibleImport.devoir)..choisirForme(FormeReponse.qcm);
    expect(c.verifier(), contains('Question 1'));
    final q1 = c.enonces[0].questions[0];
    c.marquerCorrecte(q1, 1);
    expect(c.verifier(), contains('Question 2'));
    for (final q in [c.enonces[0].questions[1], c.enonces[1].questions[0]]) {
      q.choix.addAll([ChoixBrouillon('oui'), ChoixBrouillon('non')]);
      c.marquerCorrecte(q, 0);
    }
    expect(c.verifier(), isNull);
    final choix = ((c.corpsDevoir()['enonces'] as List)[0]['questions'] as List)[0]['choix'] as List;
    expect(choix.where((x) => x['est_correct'] == true).single['texte'], 'accéléré');
    expect(c.corpsDevoir()['type_correction'], 'auto');
  });

  test('exercice : énoncés réunis, réponse courte obligatoire', () {
    final c = _brouillon(CibleImport.exercice)..choisirForme(FormeReponse.directe);
    expect(c.verifier(), contains('réponse attendue'));
    for (final q in c.enonces.expand((e) => e.questions)) {
      q.reponse = '42';
    }
    expect(c.verifier(), isNull);
    final corps = c.corpsExercice();
    expect(corps['enonce'], contains('Partie 2'));
    expect(corps['questions'] as List, hasLength(3));
    expect((corps['questions'] as List).first['bonne_reponse'], '42');
  });

  test('points arrondis au pas de 0,25', () {
    final c = _brouillon(CibleImport.devoir);
    final q = c.enonces[0].questions[0];
    c.modifierPoints(q, '1,3');
    expect(q.points, 1.25);
  });

  test('copie PDF : HTML de l\'éditeur ramené au texte, formules gardées', () {
    const html = '<p>Si <span class="yk-formula" data-latex="x^2">x^2</span> &amp; y</p><p><img class="yk-image" src="https://a/b.png" alt="f"></p>';
    expect(texteDepuisHtml(html), contains(r'$x^2$'));
    expect(texteDepuisHtml(html), contains('& y'));
    expect(imagesDepuisHtml(html), ['https://a/b.png']);
  });
}
