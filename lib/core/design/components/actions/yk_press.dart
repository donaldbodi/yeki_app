import 'package:flutter/material.dart';

import '../../tokens/tokens.dart';

/// Léger enfoncement au toucher. N'intercepte aucun geste : se pose autour
/// de n'importe quel élément déjà cliquable.
class YkPress extends StatefulWidget {
  const YkPress({super.key, required this.child, this.actif = true, this.echelle = 0.97});

  final Widget child;
  final bool actif;
  final double echelle;

  @override
  State<YkPress> createState() => _YkPressState();
}

class _YkPressState extends State<YkPress> {
  bool _enfonce = false;

  void _regler(bool enfonce) {
    if (widget.actif && enfonce != _enfonce) setState(() => _enfonce = enfonce);
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) => _regler(true),
      onPointerUp: (_) => _regler(false),
      onPointerCancel: (_) => _regler(false),
      child: AnimatedScale(
        scale: _enfonce && widget.actif ? widget.echelle : 1,
        duration: YkMotion.duration(context, YkMotionSpeed.instant),
        curve: YkMotion.instantCurve,
        child: widget.child,
      ),
    );
  }
}
