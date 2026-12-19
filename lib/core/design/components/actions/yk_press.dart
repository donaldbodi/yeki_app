import 'package:flutter/widgets.dart';

/// Ancien « enfoncement au toucher » : retiré pour la fluidité (demande
/// explicite : aucun effet au clic). Gardé comme simple passe-plat pour ne
/// pas toucher aux nombreux appelants.
class YkPress extends StatelessWidget {
  const YkPress({super.key, required this.child, this.actif = true, this.echelle = 0.97});

  final Widget child;
  final bool actif;
  final double echelle;

  @override
  Widget build(BuildContext context) => child;
}
