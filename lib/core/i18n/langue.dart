// lib/core/i18n/langue.dart
//
// Langue de l'application (français / anglais), choisie dans Paramètres et
// mémorisée sur l'appareil ; par défaut, celle du téléphone.
//
// Traduction : `tr(context, 'Texte français')` renvoie l'anglais quand la
// langue est l'anglais (texte d'origine sinon). Elle est appliquée au cœur
// des composants du design system (navigation, titres, boutons, sections,
// champs, messages) : la plupart des écrans sont traduits sans toucher à
// chaque page. Un texte absent du dictionnaire reste en français.

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:yeki/core/i18n/dictionnaire_en.dart';

class LangueApp {
  LangueApp._();

  static const _cle = 'langue_app';
  static const codes = ['fr', 'en'];

  /// Langue en cours ('fr' ou 'en').
  static final ValueNotifier<String> courante = ValueNotifier('fr');

  static Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final enregistree = prefs.getString(_cle);
      if (enregistree != null && codes.contains(enregistree)) {
        courante.value = enregistree;
      } else {
        final systeme = WidgetsBinding.instance.platformDispatcher.locale.languageCode;
        courante.value = systeme == 'en' ? 'en' : 'fr';
      }
    } catch (_) {}
  }

  static Future<void> choisir(String code) async {
    if (!codes.contains(code)) return;
    courante.value = code;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_cle, code);
    } catch (_) {}
  }

  static String nom(String code) => code == 'en' ? 'English' : 'Français';
}

/// Traduit [fr] dans la langue de l'application. Dépend de la locale de
/// [context] : le widget se reconstruit quand la langue change.
String tr(BuildContext context, String fr) {
  // Dépendance à la locale : changer de langue reconstruit le widget. La
  // langue elle-même vient du choix de l'utilisateur (LangueApp).
  Localizations.maybeLocaleOf(context);
  return trSansContexte(fr);
}

/// Version sans contexte (textes construits hors d'un widget).
String trSansContexte(String fr) {
  if (LangueApp.courante.value != 'en' || fr.isEmpty) return fr;
  return _en[fr] ?? kDictionnaireEn[fr] ?? _Motifs.traduire(fr) ?? fr;
}

/// Textes construits avec des valeurs (« 3 cours », « Bonjour Awa ») :
/// chaque modèle de [kMotifsEn] remplace `{}` par n'importe quel texte ;
/// côté anglais, `{}` reprend les valeurs dans l'ordre et `{2}` la 2e.
class _Motifs {
  _Motifs._();

  static List<(String, RegExp, String)>? _compiles;
  static final Map<String, String?> _memo = {};
  static final _lettre = RegExp(r'\p{L}', unicode: true);

  static String? traduire(String fr) {
    if (!fr.contains(_lettre)) return null;
    if (_memo.containsKey(fr)) return _memo[fr];
    if (_memo.length > 4000) _memo.clear();
    String? resultat;
    for (final (prefixe, motif, en) in _compiles ??= _compiler()) {
      if (!fr.startsWith(prefixe)) continue;
      final m = motif.firstMatch(fr);
      if (m == null) continue;
      var n = 0;
      resultat = en.replaceAllMapped(RegExp(r'\{(\d*)\}'), (x) {
        final i = x.group(1)!.isEmpty ? ++n : int.parse(x.group(1)!);
        return i <= m.groupCount ? (m.group(i) ?? '') : '';
      });
      break;
    }
    return _memo[fr] = resultat;
  }

  static List<(String, RegExp, String)> _compiler() {
    final liste = <(String, RegExp, String)>[];
    for (final e in kMotifsEn.entries) {
      final morceaux = e.key.split('{}');
      final source = morceaux.map(RegExp.escape).join('(.+?)');
      liste.add((morceaux.first, RegExp('^$source\$', dotAll: true), e.value));
    }
    // Les modèles les plus précis (plus de texte fixe) d'abord.
    liste.sort((a, b) => b.$2.pattern.length.compareTo(a.$2.pattern.length));
    return liste;
  }
}

const Map<String, String> _en = {
  // Navigation
  'Accueil': 'Home',
  'Cursus': 'Curriculum',
  'Prépa': 'Prep',
  'Formations': 'Programmes',
  'Plus': 'More',
  'Devoirs': 'Homework',
  'Olympiades': 'Olympiads',
  'Notifications': 'Notifications',
  'Portefeuille': 'Wallet',
  'Historique': 'History',
  'Mes cours': 'My courses',
  'Mon département': 'My department',
  'Mon parcours': 'My track',
  'Tableau de bord': 'Dashboard',
  'Service Client': 'Customer service',
  'Administration générale': 'General administration',
  "Demandes d'accès": 'Access requests',
  'Apprentissage': 'Learning',
  'Activité': 'Activity',
  'Compte': 'Account',
  'Paramètres': 'Settings',
  'Déconnexion': 'Log out',
  'Apprenant': 'Learner',
  'Enseignant': 'Teacher',
  // Actions
  'Réessayer': 'Try again',
  'Supprimer': 'Delete',
  'Retour': 'Back',
  'Retirer': 'Remove',
  'Fermer': 'Close',
  'Modifier': 'Edit',
  'Enregistrer': 'Save',
  'Confirmer': 'Confirm',
  'Annuler': 'Cancel',
  'Actualiser': 'Refresh',
  'Télécharger': 'Download',
  'Terminer': 'Finish',
  'Publier': 'Publish',
  'Continuer': 'Continue',
  'Ajouter': 'Add',
  'Valider': 'Validate',
  'Suivant': 'Next',
  'Précédent': 'Previous',
  'Soumettre': 'Submit',
  'Refuser': 'Decline',
  'Accepter': 'Accept',
  'Rechercher': 'Search',
  'Rechercher…': 'Search…',
  'Rechercher un cours, un enseignant…': 'Search a course, a teacher…',
  'Quitter': 'Quit',
  'Ouvrir': 'Open',
  'Créer': 'Create',
  'Choisir': 'Choose',
  'Envoyer': 'Send',
  'Passer': 'Skip',
  'Commencer': 'Get started',
  'Tout voir': 'See all',
  'Voir tout': 'See all',
  'Se connecter': 'Log in',
  'Se déconnecter': 'Log out',
  "S'inscrire": 'Sign up',
  'Créer un compte': 'Create an account',
  'Mot de passe oublié ?': 'Forgot password?',
  'Poser une question': 'Ask a question',
  'Enregistrer les modifications': 'Save changes',
  'Recharger mon portefeuille': 'Top up my wallet',
  'Créer un cours': 'Create a course',
  'Créer un PicVoice': 'Create a PicVoice',
  'Joindre une image': 'Attach an image',
  // Contenus
  'Cours': 'Courses',
  'Leçons': 'Lessons',
  'Leçon': 'Lesson',
  'Module': 'Module',
  'Exercices': 'Exercises',
  'Forum': 'Forum',
  'Yéki IA': 'Yéki AI',
  'Département': 'Department',
  'Départements': 'Departments',
  'Mes départements': 'My departments',
  'Parcours': 'Track',
  'Niveau': 'Level',
  'Statistiques': 'Statistics',
  'Apprenants': 'Learners',
  'Enseignants': 'Teachers',
  'Description': 'Description',
  'Titre': 'Title',
  'Nom': 'Name',
  'Nom complet': 'Full name',
  'Email': 'Email',
  'Téléphone': 'Phone',
  'Mot de passe': 'Password',
  'Nouveau mot de passe': 'New password',
  'Confirmer le mot de passe': 'Confirm password',
  'Date de naissance': 'Date of birth',
  'Ville': 'City',
  'École': 'School',
  'À propos': 'About',
  'Statut': 'Status',
  'Type': 'Type',
  'Catégorie': 'Category',
  'Moyenne': 'Average',
  'Matière': 'Subject',
  'Points': 'Points',
  'En attente': 'Pending',
  'Présentiel': 'In person',
  'En ligne': 'Online',
  'Les deux': 'Both',
  'Mensuel': 'Monthly',
  'Informations': 'Information',
  'Erreur': 'Error',
  'Succès': 'Success',
  'Erreur de chargement': 'Loading error',
  'Aucun résultat': 'No results',
  'Aucune question': 'No questions',
  'Aucun cours': 'No courses',
  'Aucun cours disponible': 'No courses available',
  'Aucune transaction': 'No transactions',
  'Aucun département': 'No departments',
  'Cette action est irréversible.': 'This action cannot be undone.',
  'Votre réponse': 'Your answer',
  'Écrire une réponse…': 'Write an answer…',
  'Continuer la lecture': 'Continue reading',
  'Prochaines échéances': 'Upcoming deadlines',
  'Bonjour': 'Hello',
  'Bon après-midi': 'Good afternoon',
  'Bonsoir': 'Good evening',
  'Informations légales': 'Legal information',
  "Conditions d'utilisation": 'Terms of use',
  'Politique de confidentialité': 'Privacy policy',
  // Paramètres
  'Sécurité': 'Security',
  'Changer le mot de passe': 'Change password',
  'Ancien mot de passe': 'Current password',
  'Confirmer le nouveau': 'Confirm new password',
  'Mon cursus': 'My curriculum',
  'Mes départements du cursus': 'My curriculum departments',
  'Changer de niveau': 'Change level',
  'Changer de compte': 'Switch account',
  'Notifications push': 'Push notifications',
  "Recevoir les alertes de l'app": 'Receive app alerts',
  'Préférences': 'Preferences',
  'Langue': 'Language',
  'Biométrie': 'Biometrics',
  'Connexion par empreinte / Face ID': 'Fingerprint / Face ID login',
  "Revoir l'introduction": 'Replay the introduction',
  'Supprimer mon compte': 'Delete my account',
  'Supprimer le compte': 'Delete account',
  'Choisir la langue': 'Choose the language',
  // Introduction
  'Bienvenue sur Yéki': 'Welcome to Yéki',
  'Le réseau social éducatif : tous vos cours au même endroit, à votre rythme, où que vous soyez.':
      'The educational social network: all your courses in one place, at your own pace, wherever you are.',
  'Exercez-vous et progressez': 'Practise and progress',
  'Exercices corrigés, devoirs et olympiades : mesurez vos progrès et comparez-vous à votre département.':
      'Corrected exercises, homework and olympiads: track your progress and compare yourself with your department.',
  'Jamais seul pour apprendre': 'Never alone when learning',
  'Posez vos questions sur le forum, échangez avec vos enseignants et faites-vous aider par Yéki IA.':
      'Ask your questions on the forum, talk with your teachers and get help from Yéki AI.',
};
