import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../widgets/motion.dart';
import 'pf_tokens.dart';

/// ThemeData sáng / tối dựng từ token redesign.
abstract final class PfTheme {
  static ThemeData get light => _build(PfColors.light);
  static ThemeData get dark => _build(PfColors.dark);

  static ThemeData _build(PfColors c) {
    final scheme = ColorScheme(
      brightness: c.brightness,
      primary: c.primary,
      onPrimary: c.onPrimary,
      primaryContainer: c.primaryContainer,
      onPrimaryContainer: c.onPrimaryContainer,
      secondary: c.marker,
      onSecondary: Colors.white,
      tertiary: PfColors.star,
      onTertiary: Colors.black,
      error: c.errorFg,
      onError: Colors.white,
      errorContainer: c.errorBg,
      onErrorContainer: c.errorFg,
      surface: c.surface,
      onSurface: c.onSurface,
      onSurfaceVariant: c.onSurfaceMeta,
      surfaceContainerLowest: c.surfaceContainer,
      surfaceContainerLow: c.surfaceContainerLow,
      surfaceContainer: c.surfaceContainer,
      surfaceContainerHigh: c.surfaceContainer,
      surfaceContainerHighest: c.surfaceContainerLow,
      outline: c.outlineStrong,
      outlineVariant: c.outline,
      inverseSurface: c.onSurface,
      onInverseSurface: c.surface,
      shadow: Colors.black,
      scrim: Colors.black,
    );

    TextStyle t(TextStyle s, [Color? color]) => s.copyWith(color: color ?? c.onSurface);
    final textTheme = TextTheme(
      displayLarge: t(PfText.displayLg),
      displayMedium: t(PfText.displayMd),
      displaySmall: t(PfText.headlineLg),
      headlineLarge: t(PfText.displayMd),
      headlineMedium: t(PfText.headlineLg),
      headlineSmall: t(PfText.headlineLg),
      titleLarge: t(PfText.headlineLg),
      titleMedium: t(PfText.titleMd),
      titleSmall: t(PfText.bodySm),
      bodyLarge: t(PfText.bodyMd),
      bodyMedium: t(PfText.bodyMd.copyWith(fontSize: 14, height: 1.55), c.onSurfaceSecondary),
      bodySmall: t(PfText.labelMd, c.onSurfaceMeta),
      labelLarge: t(PfText.bodySm),
      labelMedium: t(PfText.labelMd, c.onSurfaceMeta),
      labelSmall: t(PfText.labelSm, c.onSurfaceMeta),
    );

    final inkSide = BorderSide(color: c.pen, width: PfStroke.control);
    final buttonShape = RoundedRectangleBorder(borderRadius: PfRadius.controlAll, side: inkSide);
    const buttonPadding = EdgeInsets.symmetric(horizontal: PfSpace.xl, vertical: 14);

    return ThemeData(
      useMaterial3: true,
      brightness: c.brightness,
      colorScheme: scheme,
      fontFamily: PfText.beVietnam,
      textTheme: textTheme,
      scaffoldBackgroundColor: c.surface,
      canvasColor: c.surface,
      dividerColor: c.outline,
      splashFactory: InkSparkle.splashFactory,
      extensions: [c],
      appBarTheme: AppBarTheme(
        backgroundColor: c.surfaceContainer,
        foregroundColor: c.onSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        toolbarHeight: PfSpace.topBar,
        titleTextStyle: t(PfText.titleMd),
        systemOverlayStyle: c.isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
        shape: Border(bottom: BorderSide(color: c.outline)),
      ),
      cardTheme: CardThemeData(
        color: c.surfaceContainer,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: c.pen, width: PfStroke.panel),
        ),
      ),
      dividerTheme: DividerThemeData(color: c.outline, thickness: 1, space: 1),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: c.primary,
          foregroundColor: c.onPrimary,
          disabledBackgroundColor: c.outlineStrong,
          disabledForegroundColor: c.onSurfaceInactive,
          shape: buttonShape,
          padding: buttonPadding,
          minimumSize: const Size(0, 48),
          textStyle: PfText.button,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: c.primary,
          foregroundColor: c.onPrimary,
          elevation: 0,
          shape: buttonShape,
          padding: buttonPadding,
          minimumSize: const Size(0, 48),
          textStyle: PfText.button,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: c.onSurface,
          side: inkSide,
          shape: buttonShape,
          padding: buttonPadding,
          minimumSize: const Size(0, 48),
          textStyle: PfText.button,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: c.accentText, textStyle: PfText.bodySm),
      ),
      iconTheme: IconThemeData(color: c.onSurface, size: 24),
      chipTheme: ChipThemeData(
        backgroundColor: c.surfaceContainer,
        selectedColor: c.surfaceContainerLow,
        disabledColor: c.surfaceContainer,
        showCheckmark: false,
        shape: const RoundedRectangleBorder(borderRadius: PfRadius.controlAll),
        side: WidgetStateBorderSide.resolveWith(
          (states) => BorderSide(
            color: states.contains(WidgetState.selected) ? (c.isDark ? c.primary : c.pen) : c.outlineStrong,
            width: PfStroke.control,
          ),
        ),
        labelStyle: t(PfText.labelMd, c.onSurface),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: c.isDark ? c.surfaceContainerLow : c.surfaceContainer,
        hintStyle: t(PfText.bodyMd, c.onSurfaceInactive),
        contentPadding: const EdgeInsets.symmetric(horizontal: PfSpace.lg, vertical: 14),
        border: OutlineInputBorder(borderRadius: PfRadius.tileAll, borderSide: inkSide),
        enabledBorder: OutlineInputBorder(borderRadius: PfRadius.tileAll, borderSide: inkSide),
        focusedBorder: OutlineInputBorder(
          borderRadius: PfRadius.tileAll,
          borderSide: BorderSide(color: c.primary, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: PfRadius.tileAll,
          borderSide: BorderSide(color: c.errorIcon, width: PfStroke.control),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: c.surfaceContainer,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: c.surfaceContainer,
        elevation: 0,
        modalElevation: 0,
        shape: Border(top: inkSide),
        showDragHandle: false,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: c.surfaceContainer,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(side: inkSide),
        titleTextStyle: t(PfText.headlineLg),
        contentTextStyle: t(PfText.bodyMd, c.onSurfaceSecondary),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        elevation: 0,
        backgroundColor: c.isDark ? c.surfaceContainerLow : c.surfaceContainer,
        contentTextStyle: t(PfText.bodySm),
        actionTextColor: c.onPrimaryContainer,
        shape: RoundedRectangleBorder(side: inkSide),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.all(Colors.white),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? c.primary : c.outlineStrong,
        ),
        trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: c.primary,
        inactiveTrackColor: c.outlineStrong,
        thumbColor: Colors.white,
        overlayColor: c.primary.withValues(alpha: 0.12),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: c.primary, linearTrackColor: c.outline),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: c.surfaceContainer,
        surfaceTintColor: Colors.transparent,
        indicatorColor: Colors.transparent,
        height: PfSpace.bottomBar,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (s) => PfText.labelSm.copyWith(color: s.contains(WidgetState.selected) ? c.accentText : c.onSurfaceInactive),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (s) => IconThemeData(color: s.contains(WidgetState.selected) ? c.accentText : c.onSurfaceInactive, size: 24),
        ),
      ),
      pageTransitionsTheme: ForgeMotion.pageTransitions,
    );
  }
}
