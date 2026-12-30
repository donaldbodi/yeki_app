/// Libellés des statistiques d'élèves, communs aux écrans des enseignants.
///
/// Apprenants : élèves rattachés au département (gratuits compris).
/// Inscrits : élèves ayant un abonnement en cours (voir
/// `apps/formation/statistiques.py` côté serveur).
String pluriel(num n, String singulier, [String? forme]) =>
    '$n ${n.abs() > 1 ? (forme ?? '${singulier}s') : singulier}';

/// « 12 apprenants · 4 inscrits ».
String libelleApprenantsInscrits(Object? apprenants, Object? inscrits) {
  final a = (apprenants is num ? apprenants : num.tryParse('${apprenants ?? 0}') ?? 0).toInt();
  final i = (inscrits is num ? inscrits : num.tryParse('${inscrits ?? 0}') ?? 0).toInt();
  return '${pluriel(a, 'apprenant')} · ${pluriel(i, 'inscrit')}';
}

/// Valeur entière d'un champ JSON numérique (0 si absent).
int entier(Object? valeur) => valeur is num ? valeur.toInt() : int.tryParse('${valeur ?? ''}') ?? 0;
