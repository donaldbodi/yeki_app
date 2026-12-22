import 'package:flutter/material.dart';

import '../components/containers/yk_glass_panel.dart';
import '../tokens/tokens.dart';

/// Thème Material construit DEPUIS les tokens — CDC_DESIGN §2/§3.7.
///
/// Remplace `YekiTheme` de `lib/core/theme/app_theme.dart` (supprimé) —
/// `theme:`/`darkTheme:` de `main.dart` pointent désormais ici. Les 13
/// sous-thèmes ci-dessous (boutons/inputs/cards/dialogs/etc.) sont un
/// port CONSCIENT de ceux de l'ancien fichier, pas une copie à
/// l'identique : les couleurs viennent de `YkColors` (ex. `primary700`
/// `#1A5276`, la couleur institutionnelle CDC) là où l'ancien fichier
/// utilisait des valeurs ad hoc jamais alignées sur cette couleur
/// officielle (ex. `#135F74`). Objet : rendre ce thème visuellement
/// ÉQUIVALENT à l'ancien pour les écrans qui dépendent encore du thème
/// hérité (`AppBar`/`PopupMenuButton`/`TabBar` non enveloppés dans leur
/// composant `Yk*`, ~30 fichiers recensés) sans avoir à les toucher un
/// par un — leur migration vers `YkAppBar`/`YkMenu`/`YkTabs` reste un
/// ticket séparé, non traité ici.
class YekiTheme {
  YekiTheme._();

  // Construits une seule fois : un `ThemeData` coûte plusieurs millisecondes.
  static final ThemeData _clair = _construireClair();
  static final ThemeData _sombre = _construireSombre();

  static ThemeData light() => _clair;

  static ThemeData dark() => _sombre;

  static ThemeData _construireClair() {
    final colorScheme = ColorScheme.light(
      primary: YkColors.primary700,
      onPrimary: YkColors.textOnPrimary,
      secondary: YkColors.primary500,
      onSecondary: YkColors.textOnPrimary,
      error: YkColors.error,
      onError: YkColors.textOnPrimary,
      surface: YkColors.surfaceLight,
      onSurface: YkColors.textPrimaryLight,
      surfaceContainerHighest: YkColors.surfaceVariantLight,
      onSurfaceVariant: YkColors.textSecondaryLight,
      outline: YkColors.borderLight,
    );
    return _themeFrom(
      colorScheme: colorScheme,
      background: YkColors.fondClair,
      textPrimary: YkColors.textPrimaryLight,
      brightness: Brightness.light,
    );
  }

  static ThemeData _construireSombre() {
    final colorScheme = ColorScheme.dark(
      // CDC §3.7 : en sombre, la primaire est primary300, PAS primary700
      // (1,6:1 de contraste sur le fond sombre contre 8,84:1 pour
      // primary300).
      primary: YkColors.primary300,
      onPrimary: YkColors.primary900,
      secondary: YkColors.primary300,
      onSecondary: YkColors.primary900,
      error: YkColors.error,
      onError: YkColors.textOnPrimary,
      surface: YkColors.surfaceDark,
      onSurface: YkColors.textPrimaryDark,
      surfaceContainerHighest: YkColors.surfaceVariantDark,
      onSurfaceVariant: YkColors.textSecondaryDark,
      outline: YkColors.borderDark,
    );
    return _themeFrom(
      colorScheme: colorScheme,
      background: YkColors.fondSombre,
      textPrimary: YkColors.textPrimaryDark,
      brightness: Brightness.dark,
    );
  }

  static ThemeData _themeFrom({
    required ColorScheme colorScheme,
    required Color background,
    required Color textPrimary,
    required Brightness brightness,
  }) {
    final textSecondary = colorScheme.onSurfaceVariant;
    final buttonRadius = BorderRadius.circular(14);
    const titleStyle = TextStyle(
      fontFamily: 'Plus Jakarta Sans',
      fontSize: 18,
      fontWeight: FontWeight.w800,
      letterSpacing: -0.2,
    );
    // Voile bleu nuit derrière les popups, plus doux qu'un noir.
    final voile = YkColors.primary900.withValues(alpha: brightness == Brightness.dark ? 0.66 : 0.42);
    const buttonTextStyle = TextStyle(fontSize: 14, fontWeight: FontWeight.w700, letterSpacing: 0.3);

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: Colors.transparent,
      canvasColor: background,
      fontFamily: 'Plus Jakarta Sans',
      dividerColor: colorScheme.outline,
      // Aucun effet au toucher (ondulation, surbrillance) : demande
      // explicite de fluidité.
      splashFactory: NoSplash.splashFactory,
      splashColor: Colors.transparent,
      highlightColor: Colors.transparent,
      textTheme: ThemeData(brightness: brightness).textTheme.apply(
        fontFamily: 'Plus Jakarta Sans',
        bodyColor: textPrimary,
        displayColor: textPrimary,
      ),

      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: _PageSurAmbiance(_FonduMontant()),
          TargetPlatform.iOS: _PageSurAmbiance(CupertinoPageTransitionsBuilder()),
          TargetPlatform.macOS: _PageSurAmbiance(CupertinoPageTransitionsBuilder()),
          TargetPlatform.windows: _PageSurAmbiance(_FonduMontant()),
          TargetPlatform.linux: _PageSurAmbiance(_FonduMontant()),
          TargetPlatform.fuchsia: _PageSurAmbiance(_FonduMontant()),
        },
      ),

      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: colorScheme.surface,
        surfaceTintColor: Colors.transparent,
        modalBarrierColor: voile,
        dragHandleColor: textSecondary.withValues(alpha: 0.35),
        dragHandleSize: const Size(40, 5),
        clipBehavior: Clip.antiAlias,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(YkRadius.xxl)),
        ),
      ),

      floatingActionButtonTheme: FloatingActionButtonThemeData(
        elevation: 6,
        highlightElevation: 2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        extendedTextStyle: buttonTextStyle.copyWith(fontFamily: 'Plus Jakarta Sans'),
      ),

      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(YkRadius.sm)),
          ),
          side: WidgetStatePropertyAll(BorderSide(color: colorScheme.outline)),
          textStyle: const WidgetStatePropertyAll(buttonTextStyle),
          backgroundColor: WidgetStateProperty.resolveWith(
            (etats) => etats.contains(WidgetState.selected)
                ? colorScheme.primary.withValues(alpha: 0.14)
                : colorScheme.surface.withValues(alpha: 0.7),
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (etats) => etats.contains(WidgetState.selected) ? colorScheme.primary : textSecondary,
          ),
        ),
      ),

      navigationRailTheme: NavigationRailThemeData(
        indicatorColor: colorScheme.primary.withValues(alpha: 0.14),
        indicatorShape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        selectedIconTheme: IconThemeData(color: colorScheme.primary),
        unselectedIconTheme: IconThemeData(color: textSecondary),
        selectedLabelTextStyle: buttonTextStyle.copyWith(color: colorScheme.primary),
        unselectedLabelTextStyle: buttonTextStyle.copyWith(color: textSecondary),
      ),

      switchTheme: SwitchThemeData(
        trackOutlineColor: WidgetStateProperty.resolveWith(
          (etats) => etats.contains(WidgetState.selected) ? Colors.transparent : colorScheme.outline,
        ),
      ),

      checkboxTheme: CheckboxThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        side: BorderSide(color: textSecondary, width: 1.5),
      ),

      appBarTheme: AppBarTheme(
        backgroundColor: colorScheme.surface.withValues(alpha: 0.72),
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        shape: Border(bottom: BorderSide(color: colorScheme.outline.withValues(alpha: 0.7))),
        foregroundColor: textPrimary,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: titleStyle.copyWith(color: textPrimary),
      ),

      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: colorScheme.primary,
          foregroundColor: colorScheme.onPrimary,
          elevation: 0,
          padding: EdgeInsets.symmetric(horizontal: YkSpacing.md, vertical: YkSpacing.sm),
          shape: RoundedRectangleBorder(borderRadius: buttonRadius),
          textStyle: buttonTextStyle,
        ),
      ),

      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: colorScheme.primary,
          side: BorderSide(color: colorScheme.outline),
          padding: EdgeInsets.symmetric(horizontal: YkSpacing.md, vertical: YkSpacing.sm),
          shape: RoundedRectangleBorder(borderRadius: buttonRadius),
          textStyle: buttonTextStyle,
        ),
      ),

      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: colorScheme.primary,
          padding: EdgeInsets.symmetric(horizontal: YkSpacing.md, vertical: YkSpacing.sm),
          shape: RoundedRectangleBorder(borderRadius: buttonRadius),
          textStyle: buttonTextStyle,
        ),
      ),

      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colorScheme.surface.withValues(alpha: 0.82),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: colorScheme.outline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: colorScheme.outline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: colorScheme.primary, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: colorScheme.error),
        ),
        contentPadding: EdgeInsets.all(YkSpacing.md),
        labelStyle: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: textSecondary),
        hintStyle: TextStyle(fontSize: 13, fontWeight: FontWeight.w400, color: textSecondary),
        errorStyle: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: colorScheme.error),
      ),

      cardTheme: CardThemeData(
        color: colorScheme.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
      ),

      dialogTheme: DialogThemeData(
        backgroundColor: colorScheme.surface,
        surfaceTintColor: Colors.transparent,
        barrierColor: voile,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(YkRadius.xxl)),
        titleTextStyle: TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: textPrimary, height: 1.4),
        contentTextStyle: TextStyle(fontSize: 14, fontWeight: FontWeight.w400, color: textPrimary, height: 1.5),
      ),

      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: colorScheme.surfaceContainerHighest,
        contentTextStyle: TextStyle(color: textPrimary),
      ),

      tabBarTheme: TabBarThemeData(
        labelColor: colorScheme.primary,
        unselectedLabelColor: textSecondary,
        indicatorColor: colorScheme.primary,
        labelStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        unselectedLabelStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
      ),

      dividerTheme: DividerThemeData(color: colorScheme.outline, thickness: 1, space: 1),

      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: colorScheme.primary,
        linearTrackColor: colorScheme.outline,
      ),

      listTileTheme: ListTileThemeData(
        contentPadding: EdgeInsets.symmetric(horizontal: YkSpacing.md, vertical: YkSpacing.xxs),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(YkRadius.md)),
        dense: true,
      ),

      popupMenuTheme: PopupMenuThemeData(
        color: colorScheme.surface,
        surfaceTintColor: Colors.transparent,
        shadowColor: YkColors.primary900.withValues(alpha: 0.35),
        menuPadding: EdgeInsets.symmetric(vertical: YkSpacing.xs),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(YkRadius.lg),
          side: BorderSide(color: colorScheme.outline.withValues(alpha: 0.7)),
        ),
        elevation: 12,
      ),
    );
  }

  /// Bornage du facteur d'échelle système (`textScaler`) entre ×0,85 et
  /// ×1,60 — CDC_DESIGN §3.4 : au-delà, les mises en page à contrainte
  /// forte (tableaux de classement, grilles de dashboard) cassent. Fait
  /// une seule fois ici, dans le thème, pas écran par écran — branché sur
  /// `MaterialApp.router(builder:)`.
  static Widget clampedBuilder(BuildContext context, Widget? child) {
    final mediaQuery = MediaQuery.of(context);
    final clampedScaler = mediaQuery.textScaler.clamp(
      minScaleFactor: 0.85,
      maxScaleFactor: 1.60,
    );
    return MediaQuery(
      data: mediaQuery.copyWith(textScaler: clampedScaler),
      child: child ?? const SizedBox.shrink(),
    );
  }
}

/// Pose le fond ambiant sous chaque page, dans sa propre transition : une
/// page reste ainsi opaque pour celle qu'elle recouvre, alors que ses
/// `Scaffold` sont transparents.
class _PageSurAmbiance extends PageTransitionsBuilder {
  const _PageSurAmbiance(this.transition);

  final PageTransitionsBuilder transition;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => transition.buildTransitions(route, context, animation, secondaryAnimation, YkAmbiance(child: child));
}

/// La nouvelle page apparaît en fondu en montant légèrement (4 % de la
/// hauteur) ; la page quittée ne bouge pas. Plus doux que le
/// glissement latéral, sans le zoom plein écran d'origine (coûteux).
class _FonduMontant extends PageTransitionsBuilder {
  const _FonduMontant();

  static final Animatable<double> _courbe = CurveTween(curve: Curves.easeOutCubic);
  static final Animatable<Offset> _montee = Tween<Offset>(
    begin: const Offset(0, 0.04),
    end: Offset.zero,
  ).chain(_courbe);

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => FadeTransition(
    opacity: animation.drive(_courbe),
    child: SlideTransition(position: animation.drive(_montee), child: child),
  );
}
