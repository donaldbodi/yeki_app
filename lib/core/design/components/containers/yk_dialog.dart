import 'package:flutter/material.dart' hide Text;
import 'package:yeki/core/i18n/texte.dart';

import '../../tokens/tokens.dart';
import '../actions/yk_button.dart';
import 'yk_glass_panel.dart';

/// Variante de [YkDialog] — CDC_DESIGN §5.3.3.
enum YkDialogVariant { standard, destructive }

/// Boîtes de dialogue — CDC_DESIGN §5.3.3 : confirmation, alerte,
/// formulaire court.
class YkDialog {
  YkDialog._();

  static Future<bool?> confirm({
    required BuildContext context,
    required String title,
    required String message,
    String confirmLabel = 'Confirmer',
    String cancelLabel = 'Annuler',
    YkDialogVariant variant = YkDialogVariant.standard,
  }) {
    final destructif = variant == YkDialogVariant.destructive;
    return showDialog<bool>(
      context: context,
      builder: (ctx) {
        final annuler = YkButton(
          label: cancelLabel,
          variant: YkButtonVariant.secondary,
          onPressed: () => Navigator.of(ctx).pop(false),
        );
        final confirmer = YkButton(
          label: confirmLabel,
          variant: destructif ? YkButtonVariant.destructive : YkButtonVariant.primary,
          onPressed: () => Navigator.of(ctx).pop(true),
        );
        // Libellés longs : l'un sous l'autre, jamais tronqués.
        final empiles = confirmLabel.length > 13 || cancelLabel.length > 13;
        return _Cadre(
          icone: destructif ? Icons.warning_amber_rounded : Icons.help_outline_rounded,
          couleur: destructif ? YkColors.error : YkColors.accent(ctx),
          titre: title,
          message: message,
          pied: empiles
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [confirmer, SizedBox(height: YkSpacing.xs), annuler],
                )
              : Row(
                  children: [
                    Expanded(child: annuler),
                    SizedBox(width: YkSpacing.sm),
                    Expanded(child: confirmer),
                  ],
                ),
        );
      },
    );
  }

  static Future<void> alert({
    required BuildContext context,
    required String title,
    required String message,
    String dismissLabel = 'OK',
  }) {
    return showDialog<void>(
      context: context,
      builder: (ctx) => _Cadre(
        icone: Icons.info_outline_rounded,
        couleur: YkColors.accent(ctx),
        titre: title,
        message: message,
        pied: YkButton(label: dismissLabel, onPressed: () => Navigator.of(ctx).pop()),
      ),
    );
  }
}

class _Cadre extends StatelessWidget {
  const _Cadre({
    required this.icone,
    required this.couleur,
    required this.titre,
    required this.message,
    required this.pied,
  });

  final IconData icone;
  final Color couleur;
  final String titre;
  final String message;
  final Widget pied;

  @override
  Widget build(BuildContext context) {
    return _Panneau(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(child: YkHaloIcon(icon: icone, color: couleur, size: 64)),
          SizedBox(height: YkSpacing.md),
          Text(
            titre,
            textAlign: TextAlign.center,
            style: YkTypography.h3(context).copyWith(color: YkColors.textPrimary(context)),
          ),
          SizedBox(height: YkSpacing.xs),
          Flexible(
            child: SingleChildScrollView(
              child: Text(
                message,
                textAlign: TextAlign.center,
                style: YkTypography.bodyMd(context).copyWith(color: YkColors.textSecondary(context)),
              ),
            ),
          ),
          SizedBox(height: YkSpacing.lg),
          pied,
        ],
      ),
    );
  }
}

/// Boîte de dialogue à contenu libre : mêmes paramètres qu'`AlertDialog`,
/// dans la matière et les alignements de YÉKI.
class YkAlertDialog extends StatelessWidget {
  const YkAlertDialog({super.key, this.icon, this.title, this.content, this.actions = const []});

  final Widget? icon;
  final Widget? title;
  final Widget? content;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return _Panneau(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (icon != null) ...[Center(child: icon!), SizedBox(height: YkSpacing.md)],
          if (title != null) ...[
            DefaultTextStyle.merge(
              style: YkTypography.h3(context).copyWith(color: YkColors.textPrimary(context)),
              child: title!,
            ),
            SizedBox(height: YkSpacing.sm),
          ],
          if (content != null)
            Flexible(
              child: SingleChildScrollView(
                child: DefaultTextStyle.merge(
                  style: YkTypography.bodyMd(context).copyWith(color: YkColors.textSecondary(context)),
                  child: content!,
                ),
              ),
            ),
          if (actions.isNotEmpty) ...[
            SizedBox(height: YkSpacing.lg),
            OverflowBar(
              alignment: MainAxisAlignment.end,
              spacing: YkSpacing.xs,
              overflowSpacing: YkSpacing.xs,
              overflowAlignment: OverflowBarAlignment.center,
              children: actions,
            ),
          ],
        ],
      ),
    );
  }
}

class _Panneau extends StatelessWidget {
  const _Panneau({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: EdgeInsets.all(YkSpacing.lg),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: YkGlassPanel(
          radius: BorderRadius.circular(YkRadius.xxl),
          remplissage: YkGlass.popup(context),
          ombre: YkElevation.e4,
          flou: true,
          child: Material(
            type: MaterialType.transparency,
            child: Padding(padding: EdgeInsets.all(YkSpacing.lg), child: child),
          ),
        ),
      ),
    );
  }
}

/// Icône dans un double disque dégradé : popups, états vides et erreurs.
class YkHaloIcon extends StatelessWidget {
  const YkHaloIcon({super.key, required this.icon, required this.color, this.size = 88});

  final IconData icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    Widget disque(double diametre, double haut, double bas, Widget child) => Container(
      width: diametre,
      height: diametre,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [color.withValues(alpha: haut), color.withValues(alpha: bas)],
        ),
        border: Border.all(color: color.withValues(alpha: 0.14)),
      ),
      child: child,
    );
    return disque(
      size,
      0.12,
      0.04,
      disque(size * 0.7, 0.20, 0.09, Icon(icon, size: size * 0.36, color: color)),
    );
  }
}
