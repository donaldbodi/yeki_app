import 'package:flutter/material.dart';

import '../../tokens/tokens.dart';
import '../actions/yk_press.dart';
import 'yk_glass_panel.dart';

/// Ton visuel de [YkCard] — CDC_DESIGN §5.3.3.
///
/// [tinted] : même rendu qu'[elevated] (fond/ombre/rayon identiques) mais
/// la bordure adopte `accentColor` au lieu de rester neutre — introduit
/// pour que la couleur d'un cours soit visible sur les cartes de contenu
/// de son « univers » (leçons/exercices/devoirs/forum) sans changer le
/// comportement par défaut d'[elevated], utilisé massivement ailleurs.
enum YkCardVariant { elevated, filled, outlined, glass, tinted }

/// Conteneur de carte — CDC_DESIGN §5.3.3.
///
/// Accepte une [accentColor] optionnelle (couleur de cours) : reçue depuis
/// l'API appelante, jamais lue depuis `YkCourseColors.palette` directement
/// (règle métier §3.3, actée en P4.1 — cette palette n'alimente que le
/// sélecteur de couleur des formulaires de création/modification de cours).
class YkCard extends StatelessWidget {
  const YkCard({
    super.key,
    required this.child,
    this.variant = YkCardVariant.elevated,
    this.onTap,
    this.padding,
    this.accentColor,
    this.semanticLabel,
    this.gradient,
  });

  final Widget child;
  final YkCardVariant variant;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry? padding;

  /// Couleur de cours en accent (bordure/fond teinté), reçue de l'appelant.
  final Color? accentColor;

  /// Libellé Semantics si la carte est cliquable ; sans objet sinon.
  final String? semanticLabel;

  /// Remplissage en dégradé (carte « héro », ex. reprise de lecture mise en
  /// avant) — uniquement pris en compte pour [YkCardVariant.elevated].
  /// Toujours construit à partir de tokens `YkColors` par l'appelant,
  /// jamais une valeur inventée.
  final Gradient? gradient;

  @override
  Widget build(BuildContext context) {
    // `YkRadius.lg` (20) — le rayon que le token lui-même documente pour
    // « grande carte » (`radius.dart`), pas `.md` (16, plutôt bouton/tuile
    // interne) : ce contraste de rayon entre la carte et son contenu
    // (icône, avatar) est ce que la maquette utilise systématiquement.
    final radius = BorderRadius.circular(YkRadius.lg);
    final content = Padding(padding: padding ?? EdgeInsets.all(YkSpacing.md), child: child);

    // Découpe arrondie seulement si le contenu peut toucher un coin (marge
    // nulle ou presque, héro à halos) : inutile, donc coûteuse, ailleurs.
    final marges = padding?.resolve(Directionality.of(context));
    final decoupe =
        gradient != null ||
        (marges != null && [marges.left, marges.top, marges.right, marges.bottom].any((m) => m < YkSpacing.xs));

    // L'encre du toucher est DANS la carte : posée derrière, elle restait
    // invisible sous un fond opaque.
    final interieur = onTap == null
        ? content
        : Material(
            type: MaterialType.transparency,
            child: InkWell(onTap: onTap, borderRadius: radius, child: content),
          );

    final accent = accentColor;
    final blanc = YkColors.textOnPrimary;
    final Widget card = switch (variant) {
      YkCardVariant.elevated || YkCardVariant.tinted => YkGlassPanel(
        radius: radius,
        remplissage: gradient,
        // `elevated` garde un trait neutre : la couleur du cours reste sur sa
        // tuile, ses pastilles et sa progression.
        contour: gradient != null
            ? LinearGradient(colors: [blanc.withValues(alpha: 0.35), blanc.withValues(alpha: 0.08)])
            : variant == YkCardVariant.tinted && accent != null
            ? YkGlass.contour(context, accent: accent)
            : null,
        ombre: gradient == null ? YkElevation.e1 : YkElevation.e3,
        decoupe: decoupe,
        child: interieur,
      ),
      YkCardVariant.filled => YkGlassPanel(
        radius: radius,
        ombre: YkElevation.e0,
        decoupe: decoupe,
        remplissage: accent == null
            ? LinearGradient(colors: [YkColors.surfaceVariant(context), YkColors.surfaceVariant(context)])
            : LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [accent.withValues(alpha: 0.13), accent.withValues(alpha: 0.06)],
              ),
        contour: accent == null ? null : YkGlass.contour(context, accent: accent.withValues(alpha: 0.5)),
        child: interieur,
      ),
      YkCardVariant.outlined => YkGlassPanel(
        radius: radius,
        ombre: YkElevation.e0,
        decoupe: decoupe,
        contour: accent != null
            ? YkGlass.contour(context, accent: accent)
            : LinearGradient(colors: [YkColors.border(context), YkColors.border(context)]),
        child: interieur,
      ),
      YkCardVariant.glass => YkGlassPanel(
        radius: radius,
        flou: true,
        remplissage: YkGlass.barre(context),
        contour: accent == null ? null : YkGlass.contour(context, accent: accent),
        ombre: YkElevation.e2,
        decoupe: decoupe,
        child: interieur,
      ),
    };

    if (onTap == null) return card;

    return Semantics(
      button: true,
      label: semanticLabel,
      excludeSemantics: semanticLabel != null,
      child: YkPress(echelle: 0.985, child: card),
    );
  }
}
