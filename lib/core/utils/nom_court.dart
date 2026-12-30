// lib/core/utils/nom_court.dart
//
// Nom affiché d'un enseignant dans les cartes de cours : seulement les deux
// premiers noms (« Ngono Mbarga Essomba Jean » → « Ngono Mbarga »), pour que
// le titre, le niveau, les leçons et le menu du cours restent visibles sur
// petit écran.

String nomCourt(String? nom, {int mots = 2}) {
  final morceaux = (nom ?? '').trim().split(RegExp(r'\s+')).where((m) => m.isNotEmpty).toList();
  if (morceaux.length <= mots) return morceaux.join(' ');
  return morceaux.take(mots).join(' ');
}
