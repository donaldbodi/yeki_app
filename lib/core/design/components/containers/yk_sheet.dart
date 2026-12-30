import 'package:flutter/material.dart' hide Text;
import 'package:yeki/core/i18n/texte.dart';

import '../../tokens/tokens.dart';
import '../actions/yk_icon_button.dart';
import 'yk_glass_panel.dart';

/// Feuille modale adaptative — CDC_DESIGN §5.3.3. Remplace tous les
/// `showModalBottomSheet` faits main : plein écran en `compact` (via
/// `YkBreakpoints`), dialog centré au-delà.
///
/// La feuille pose elle-même les marges du contenu et remonte au-dessus du
/// clavier : `bodyBuilder` ne s'occupe ni de l'un ni de l'autre.
class YkSheet {
  YkSheet._();

  static Future<T?> show<T>({
    required BuildContext context,
    required String title,
    required WidgetBuilder bodyBuilder,
    List<Widget> Function(BuildContext context)? actionsBuilder,
  }) {
    final compact = YkBreakpoints.of(context) == YkBreakpoint.compact;
    if (compact) {
      return showModalBottomSheet<T>(
        context: context,
        // Au-dessus de toute l'application, barre du bas comprise (comme le
        // `showDialog` des grands écrans).
        useRootNavigator: true,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: false,
        backgroundColor: Colors.transparent,
        elevation: 0,
        builder: (ctx) => _YkSheetContent(
          title: title,
          bodyBuilder: bodyBuilder,
          actionsBuilder: actionsBuilder,
          fullScreen: true,
        ),
      );
    }
    return showDialog<T>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560, maxHeight: 640),
          child: _YkSheetContent(
            title: title,
            bodyBuilder: bodyBuilder,
            actionsBuilder: actionsBuilder,
            fullScreen: false,
          ),
        ),
      ),
    );
  }

  /// Applique [changement] puis redessine TOUTE la feuille, boutons du bas
  /// compris. Le `setState` d'un `StatefulBuilder` placé dans le contenu ne
  /// redessine que celui-ci : un bouton « Confirmer » désactivé tant que rien
  /// n'est choisi le restait alors définitivement.
  ///
  /// Bug corrigé : le `ctx` reçu par `bodyBuilder`/`actionsBuilder` EST celui
  /// de la feuille ; seule une recherche parmi ses ancêtres était faite, qui
  /// ne la trouvait donc jamais — le bouton ne s'activait qu'au prochain
  /// redessin fortuit (un défilement, l'ouverture du clavier).
  static void modifier(BuildContext context, VoidCallback changement) {
    changement();
    final etat = context is StatefulElement && context.state is _YkSheetContentState
        ? context.state as _YkSheetContentState
        : context.findAncestorStateOfType<_YkSheetContentState>();
    etat?.redessiner();
  }
}

class _YkSheetContent extends StatefulWidget {
  const _YkSheetContent({
    required this.title,
    required this.bodyBuilder,
    required this.actionsBuilder,
    required this.fullScreen,
  });

  final String title;
  final WidgetBuilder bodyBuilder;
  final List<Widget> Function(BuildContext context)? actionsBuilder;
  final bool fullScreen;

  @override
  State<_YkSheetContent> createState() => _YkSheetContentState();
}

class _YkSheetContentState extends State<_YkSheetContent> {
  void redessiner() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final fullScreen = widget.fullScreen;
    final actions = widget.actionsBuilder?.call(context) ?? const <Widget>[];
    final clavier = fullScreen ? MediaQuery.viewInsetsOf(context).bottom : 0.0;
    final corps = SingleChildScrollView(
      padding: EdgeInsets.all(YkSpacing.md),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      child: SizedBox(width: double.infinity, child: widget.bodyBuilder(context)),
    );

    // La feuille prend la hauteur de son contenu, jusqu'à 90 % de l'écran.
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: fullScreen ? MediaQuery.sizeOf(context).height * 0.9 : double.infinity,
      ),
      child: YkGlassPanel(
        radius: fullScreen
            ? BorderRadius.vertical(top: Radius.circular(YkRadius.xxl))
            : BorderRadius.circular(YkRadius.xxl),
        remplissage: YkGlass.popup(context),
        ombre: YkElevation.e4,
        flou: true,
        child: Material(
          type: MaterialType.transparency,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: EdgeInsets.only(bottom: clavier),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (fullScreen) const YkPoignee(),
                  Padding(
                    padding: EdgeInsets.fromLTRB(YkSpacing.md, YkSpacing.xs, YkSpacing.xs, YkSpacing.xs),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            widget.title,
                            style: YkTypography.h3(
                              context,
                            ).copyWith(color: YkColors.textPrimary(context), letterSpacing: -0.2),
                          ),
                        ),
                        YkIconButton(
                          icon: Icons.close_rounded,
                          label: 'Fermer',
                          variant: YkIconButtonVariant.outlined,
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  Flexible(child: corps),
                  if (actions.isNotEmpty) ...[
                    const Divider(height: 1),
                    Padding(
                      padding: EdgeInsets.all(YkSpacing.md),
                      // Une seule action : pleine largeur, facile à atteindre.
                      child: actions.length == 1
                          ? SizedBox(width: double.infinity, child: actions.single)
                          : Row(mainAxisAlignment: MainAxisAlignment.end, children: actions),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Poignée en haut des feuilles modales.
class YkPoignee extends StatelessWidget {
  const YkPoignee({super.key});

  @override
  Widget build(BuildContext context) {
    return Center(
      heightFactor: 1,
      child: Container(
        width: 40,
        height: 5,
        margin: EdgeInsets.only(top: YkSpacing.sm),
        decoration: BoxDecoration(
          color: YkColors.textTertiary(context).withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(YkRadius.full),
        ),
      ),
    );
  }
}

/// Cadre de verre des feuilles qui gèrent elles-mêmes leur contenu
/// (`showModalBottomSheet`) : même matière, même poignée et mêmes marges
/// que [YkSheet], au-dessus du clavier.
class YkCadreFeuille extends StatelessWidget {
  const YkCadreFeuille({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return YkGlassPanel(
      radius: BorderRadius.vertical(top: Radius.circular(YkRadius.xxl)),
      remplissage: YkGlass.popup(context),
      ombre: YkElevation.e4,
      flou: true,
      child: Material(
        type: MaterialType.transparency,
        child: Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const YkPoignee(),
                Flexible(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(YkSpacing.lg, YkSpacing.md, YkSpacing.lg, YkSpacing.lg),
                    child: child,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
