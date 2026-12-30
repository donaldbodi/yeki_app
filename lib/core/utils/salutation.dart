import 'dart:async';

import 'package:flutter/widgets.dart';

/// « Bonjour » jusqu'à midi, « Bon après-midi » jusqu'à 18 h, « Bonsoir » ensuite.
String salutationSelonHeure([DateTime? maintenant]) {
  final heure = (maintenant ?? DateTime.now()).hour;
  if (heure < 12) return 'Bonjour';
  if (heure < 18) return 'Bon après-midi';
  return 'Bonsoir';
}

/// Reconstruit [builder] quand la salutation change (à midi, à 18 h, à
/// minuit) : une page restée ouverte ne garde pas « Bonjour » le soir. Un
/// seul minuteur, armé sur le prochain changement, et seul ce widget est
/// redessiné.
class SalutationVivante extends StatefulWidget {
  const SalutationVivante({super.key, required this.builder});

  final Widget Function(BuildContext context, String salutation) builder;

  @override
  State<SalutationVivante> createState() => _SalutationVivanteState();
}

class _SalutationVivanteState extends State<SalutationVivante> with WidgetsBindingObserver {
  Timer? _minuteur;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _armer();
  }

  /// Retour dans l'app après une longue pause : le minuteur a pu être
  /// suspendu par le système.
  @override
  void didChangeAppLifecycleState(AppLifecycleState etat) {
    if (etat == AppLifecycleState.resumed && mounted) {
      setState(() {});
      _armer();
    }
  }

  void _armer() {
    _minuteur?.cancel();
    final maintenant = DateTime.now();
    final prochaine = [12, 18, 24]
        .map((h) => DateTime(maintenant.year, maintenant.month, maintenant.day, h))
        .firstWhere((d) => d.isAfter(maintenant));
    _minuteur = Timer(prochaine.difference(maintenant) + const Duration(seconds: 1), () {
      if (!mounted) return;
      setState(() {});
      _armer();
    });
  }

  @override
  void dispose() {
    _minuteur?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, salutationSelonHeure());
}
