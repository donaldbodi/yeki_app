// lib/features/import_epreuve/presentation/import_epreuve_controller.dart
//
// Brouillon d'une épreuve photographiée : photos → lecture par le serveur →
// relecture (énoncés, questions, forme de réponse, bonnes réponses) →
// enregistrement dans le devoir ou l'exercice.

import 'package:flutter/foundation.dart';

import 'package:yeki/core/network/api_exception.dart';

import '../data/import_epreuve_repository.dart';

enum CibleImport { devoir, exercice }

/// QCM (correction automatique) ou réponse directe : correction par
/// l'enseignant pour un devoir, réponse courte corrigée automatiquement pour
/// un exercice.
enum FormeReponse { qcm, directe }

enum EtapeImport { photos, analyse, relecture, enregistrement }

class ChoixBrouillon {
  ChoixBrouillon(this.texte);
  String texte;
}

class QuestionBrouillon {
  QuestionBrouillon({required this.html, required this.points, required List<String> choix})
    : choix = [for (final c in choix) ChoixBrouillon(c)];

  String html;
  double points;
  final List<ChoixBrouillon> choix;

  /// Index du bon choix (QCM).
  int? correcte;

  /// Réponse attendue (réponse directe).
  String reponse = '';
}

class EnonceBrouillon {
  EnonceBrouillon({required this.html, required this.questions});

  String html;
  final List<QuestionBrouillon> questions;
}

class ImportEpreuveController extends ChangeNotifier {
  ImportEpreuveController({required this.cible, required this.cibleId, ImportEpreuveRepository? repository})
    : _repo = repository ?? ImportEpreuveRepository();

  final CibleImport cible;
  final int cibleId;
  final ImportEpreuveRepository _repo;

  static const photosMax = 6;

  EtapeImport etape = EtapeImport.photos;
  final List<PhotoEpreuve> photos = [];
  String? erreur;
  String titre = '';
  bool exerciceUnique = false;
  int nbFigures = 0;
  final List<EnonceBrouillon> enonces = [];
  FormeReponse? forme;

  int get nbQuestions => enonces.fold(0, (n, e) => n + e.questions.length);

  void ajouterPhotos(List<PhotoEpreuve> nouvelles) {
    photos.addAll(nouvelles.take(photosMax - photos.length));
    erreur = null;
    notifyListeners();
  }

  void retirerPhoto(int index) {
    photos.removeAt(index);
    notifyListeners();
  }

  Future<void> analyser() async {
    if (photos.isEmpty) return;
    etape = EtapeImport.analyse;
    erreur = null;
    notifyListeners();
    try {
      final data = await _repo.analyser(photos);
      titre = data['titre'] as String? ?? '';
      exerciceUnique = data['type_document'] == 'exercice';
      nbFigures = (data['nb_figures'] as num?)?.toInt() ?? 0;
      enonces
        ..clear()
        ..addAll([
          for (final e in data['enonces'] as List? ?? const [])
            EnonceBrouillon(
              html: (e as Map)['contenu_html'] as String? ?? '',
              questions: [
                for (final q in e['questions'] as List? ?? const [])
                  QuestionBrouillon(
                    html: (q as Map)['texte_html'] as String? ?? '',
                    points: _points((q['points'] as num?)?.toDouble() ?? 0),
                    choix: [for (final c in q['choix'] as List? ?? const []) '$c'],
                  ),
              ],
            ),
        ]);
      // QCM proposé d'office si la feuille montre des propositions.
      final avecChoix = enonces.expand((e) => e.questions).where((q) => q.choix.length >= 2).length;
      forme = avecChoix > 0 && avecChoix == nbQuestions ? FormeReponse.qcm : null;
      etape = EtapeImport.relecture;
    } on ApiException catch (e) {
      erreur = e.message;
      etape = EtapeImport.photos;
    } catch (_) {
      erreur = "La lecture des photos n'a pas abouti. Vérifiez votre connexion et réessayez.";
      etape = EtapeImport.photos;
    }
    notifyListeners();
  }

  /// Barème au pas de 0,25 ; 1 point si la feuille n'en donne pas.
  static double _points(double brut) {
    final arrondi = (brut * 4).round() / 4;
    return arrondi <= 0 ? 1 : arrondi;
  }

  void choisirForme(FormeReponse f) {
    forme = f;
    notifyListeners();
  }

  void modifierEnonce(EnonceBrouillon e, String html) {
    e.html = html;
    notifyListeners();
  }

  void modifierQuestion(QuestionBrouillon q, String html) {
    q.html = html;
    notifyListeners();
  }

  void retirerQuestion(EnonceBrouillon e, QuestionBrouillon q) {
    e.questions.remove(q);
    if (e.questions.isEmpty && e.html.trim().isEmpty) enonces.remove(e);
    notifyListeners();
  }

  void retirerEnonce(EnonceBrouillon e) {
    enonces.remove(e);
    notifyListeners();
  }

  void modifierPoints(QuestionBrouillon q, String saisie) {
    final v = double.tryParse(saisie.replaceAll(',', '.'));
    if (v != null) q.points = _points(v);
  }

  void ajouterChoix(QuestionBrouillon q) {
    q.choix.add(ChoixBrouillon(''));
    notifyListeners();
  }

  void retirerChoix(QuestionBrouillon q, int index) {
    q.choix.removeAt(index);
    if (q.correcte == index) {
      q.correcte = null;
    } else if (q.correcte != null && q.correcte! > index) {
      q.correcte = q.correcte! - 1;
    }
    notifyListeners();
  }

  void marquerCorrecte(QuestionBrouillon q, int index) {
    q.correcte = index;
    notifyListeners();
  }

  /// La réponse attendue est facultative pour un devoir corrigé par
  /// l'enseignant (elle lui sert de repère), obligatoire sinon.
  bool get reponseDirecteObligatoire => cible == CibleImport.exercice;

  /// Message de la première question incomplète, ou `null`.
  String? verifier() {
    if (forme == null) return 'Choisissez la forme de réponse.';
    if (nbQuestions == 0) return 'Aucune question à enregistrer.';
    var n = 0;
    for (final e in enonces) {
      for (final q in e.questions) {
        n++;
        if (forme == FormeReponse.qcm) {
          final remplis = q.choix.where((c) => c.texte.trim().isNotEmpty).length;
          if (remplis < 2) return 'Question $n : au moins deux propositions.';
          if (q.correcte == null || q.choix[q.correcte!].texte.trim().isEmpty) {
            return 'Question $n : indiquez la bonne proposition.';
          }
        } else if (reponseDirecteObligatoire && q.reponse.trim().isEmpty) {
          return 'Question $n : indiquez la réponse attendue.';
        }
      }
    }
    return null;
  }

  List<Map<String, dynamic>> _choix(QuestionBrouillon q) => [
    for (final (i, c) in q.choix.indexed)
      if (c.texte.trim().isNotEmpty) {'texte': c.texte.trim(), 'est_correct': i == q.correcte},
  ];

  Map<String, dynamic> corpsDevoir() => {
    'type_correction': forme == FormeReponse.qcm ? 'auto' : 'manuel',
    'enonces': [
      for (final e in enonces)
        {
          'contenu': e.html,
          'questions': [
            for (final q in e.questions)
              {
                'enonce': q.html,
                'type_question': forme == FormeReponse.qcm ? 'qcm' : 'texte',
                'points': q.points,
                if (forme == FormeReponse.qcm) 'choix': _choix(q),
                if (forme == FormeReponse.directe) 'reponse_attendue': q.reponse.trim(),
              },
          ],
        },
    ],
  };

  Map<String, dynamic> corpsExercice() {
    final plusieurs = enonces.length > 1;
    final enonce = StringBuffer();
    for (final (i, e) in enonces.indexed) {
      if (plusieurs) enonce.write('<p><strong>Partie ${i + 1}</strong></p>');
      enonce.write(e.html);
    }
    return {
      'enonce': enonce.toString(),
      'questions': [
        for (final e in enonces)
          for (final q in e.questions)
            {
              'text': q.html,
              'type_question': forme == FormeReponse.qcm ? 'qcm' : 'texte',
              'points': q.points,
              'bonne_reponse': forme == FormeReponse.qcm ? q.choix[q.correcte!].texte.trim() : q.reponse.trim(),
              if (forme == FormeReponse.qcm) 'choix': _choix(q),
            },
      ],
    };
  }

  /// `null` si tout est enregistré, sinon le message à afficher.
  Future<String?> enregistrer() async {
    final probleme = verifier();
    if (probleme != null) return probleme;
    etape = EtapeImport.enregistrement;
    notifyListeners();
    try {
      if (cible == CibleImport.devoir) {
        await _repo.importerDevoir(cibleId, corpsDevoir());
      } else {
        await _repo.importerExercice(cibleId, corpsExercice());
      }
      return null;
    } on ApiException catch (e) {
      etape = EtapeImport.relecture;
      notifyListeners();
      return e.message;
    } catch (_) {
      etape = EtapeImport.relecture;
      notifyListeners();
      return "L'enregistrement n'a pas abouti. Réessayez.";
    }
  }
}
