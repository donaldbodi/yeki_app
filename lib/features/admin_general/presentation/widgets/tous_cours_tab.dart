import 'package:flutter/material.dart';

import 'package:yeki/widgets/liste_cours_paginee.dart';

/// Onglet « Tous les cours » de l'administration générale : TOUS les cours
/// de la plateforme, page par page, avec recherche, filtres (parcours,
/// département, niveau), tri et statistiques réelles — `GET /cours/`
/// (voir `ListeCoursPaginee`). Se limitait jusqu'ici aux 20 premiers.
class TousCoursTab extends StatelessWidget {
  const TousCoursTab({super.key});

  @override
  Widget build(BuildContext context) => const ListeCoursPaginee();
}
