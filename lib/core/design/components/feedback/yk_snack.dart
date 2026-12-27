import 'dart:async';

import 'package:flutter/material.dart' hide Text;
import 'package:yeki/core/i18n/texte.dart';
import 'package:yeki/core/i18n/langue.dart';

import '../../tokens/tokens.dart';
import '../containers/yk_glass_panel.dart';

/// Message bref (succès, erreur, information) — CDC_DESIGN §5.3.6.
///
/// Affiché en haut de l'écran dans l'`Overlay` racine, donc au-dessus des
/// formulaires modaux et du clavier. Un `SnackBar` appartient au `Scaffold`
/// de la page : il restait caché derrière la feuille ouverte.
class YkSnack {
  YkSnack._();

  static VoidCallback? _retirerCourant;

  static void success(
    BuildContext context,
    String message, {
    VoidCallback? onUndo,
    String undoLabel = 'Annuler',
  }) => _show(context, message, YkColors.success, Icons.check_circle_rounded, onUndo, undoLabel);

  static void error(
    BuildContext context,
    String message, {
    VoidCallback? onUndo,
    String undoLabel = 'Annuler',
  }) => _show(context, message, YkColors.error, Icons.error_rounded, onUndo, undoLabel);

  static void warning(
    BuildContext context,
    String message, {
    VoidCallback? onUndo,
    String undoLabel = 'Annuler',
  }) => _show(context, message, YkColors.warning, Icons.warning_rounded, onUndo, undoLabel);

  static void info(
    BuildContext context,
    String message, {
    VoidCallback? onUndo,
    String undoLabel = 'Annuler',
  }) => _show(context, message, YkColors.info, Icons.info_rounded, onUndo, undoLabel);

  static void _show(
    BuildContext context,
    String message,
    Color couleur,
    IconData icone,
    VoidCallback? onUndo,
    String undoLabel,
  ) {
    if (!context.mounted) return;
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;

    _retirerCourant?.call();
    late final OverlayEntry entree;
    var retiree = false;
    void retirer() {
      if (retiree) return;
      retiree = true;
      entree.remove();
      entree.dispose();
    }

    entree = OverlayEntry(
      builder: (_) => _MessageFlottant(
        message: message,
        couleur: couleur,
        icone: icone,
        onUndo: onUndo,
        undoLabel: undoLabel,
        onFerme: retirer,
      ),
    );
    _retirerCourant = retirer;
    overlay.insert(entree);
  }
}

class _MessageFlottant extends StatefulWidget {
  const _MessageFlottant({
    required this.message,
    required this.couleur,
    required this.icone,
    required this.onUndo,
    required this.undoLabel,
    required this.onFerme,
  });

  final String message;
  final Color couleur;
  final IconData icone;
  final VoidCallback? onUndo;
  final String undoLabel;
  final VoidCallback onFerme;

  @override
  State<_MessageFlottant> createState() => _MessageFlottantState();
}

class _MessageFlottantState extends State<_MessageFlottant> with SingleTickerProviderStateMixin {
  late final AnimationController _animation = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
  );
  late final CurvedAnimation _courbe = CurvedAnimation(
    parent: _animation,
    curve: Curves.easeOutCubic,
  );
  late final Timer _minuteur;

  @override
  void initState() {
    super.initState();
    _animation.forward();
    // Temps de lecture : 3 s, davantage pour un message long.
    final duree = (widget.message.length * 60).clamp(3000, 8000);
    _minuteur = Timer(Duration(milliseconds: duree), _fermer);
  }

  @override
  void dispose() {
    _minuteur.cancel();
    _courbe.dispose();
    _animation.dispose();
    super.dispose();
  }

  Future<void> _fermer() async {
    await _animation.reverse();
    if (mounted) widget.onFerme();
  }

  @override
  Widget build(BuildContext context) {
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: EdgeInsets.all(YkSpacing.sm),
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: SlideTransition(
                position: Tween(begin: const Offset(0, -0.4), end: Offset.zero).animate(_courbe),
                child: FadeTransition(
                  opacity: _courbe,
                  child: Dismissible(
                    key: const ValueKey('yk_snack'),
                    direction: DismissDirection.up,
                    onDismissed: (_) => widget.onFerme(),
                    child: Semantics(liveRegion: true, container: true, child: _carte(context)),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _carte(BuildContext context) {
    final texte = YkColors.textPrimary(context);
    return YkGlassPanel(
      radius: BorderRadius.circular(YkRadius.lg),
      remplissage: YkGlass.popup(context),
      contour: YkGlass.contour(context, accent: widget.couleur),
      ombre: YkElevation.e4,
      flou: true,
      child: Material(
        type: MaterialType.transparency,
        child: Padding(
        padding: EdgeInsets.only(left: YkSpacing.sm),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: YkGlass.plein(widget.couleur),
                boxShadow: YkGlass.halo(widget.couleur),
              ),
              child: Icon(widget.icone, color: YkColors.textOnPrimary, size: 20),
            ),
            SizedBox(width: YkSpacing.sm),
            Expanded(
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: YkSpacing.md),
                child: Text(
                  tr(context, widget.message),
                  maxLines: 6,
                  overflow: TextOverflow.ellipsis,
                  style: YkTypography.bodySm(
                    context,
                  ).copyWith(color: texte, fontWeight: FontWeight.w600),
                ),
              ),
            ),
            if (widget.onUndo != null)
              TextButton(
                style: TextButton.styleFrom(foregroundColor: YkColors.accent(context)),
                onPressed: () {
                  widget.onUndo!();
                  widget.onFerme();
                },
                child: Text(widget.undoLabel),
              ),
            IconButton(
              icon: const Icon(Icons.close_rounded, size: 18, semanticLabel: 'Fermer le message'),
              color: YkColors.textSecondary(context),
              onPressed: widget.onFerme,
            ),
          ],
        ),
      ),
      ),
    );
  }
}
