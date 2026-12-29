import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:panelforge/design/pf_theme.dart';
import 'package:panelforge/design/pf_tokens.dart';

void main() {
  test('light theme carries the web comic palette, dark palette is option B', () {
    final light = PfTheme.light;
    final dark = PfTheme.dark;

    expect(light.brightness, Brightness.light);
    expect(light.scaffoldBackgroundColor, const Color(0xFFFFFFFF));
    expect(light.extension<PfColors>(), same(PfColors.light));
    expect(light.colorScheme.primary, const Color(0xFFC64709));
    expect(PfColors.light.onSurface, const Color(0xFF20130A));
    expect(PfColors.light.pen, const Color(0xFF1A1A1A));
    expect(PfColors.light.outline, const Color(0xFFFBD5B8));
    expect(PfColors.accent, const Color(0xFFF97316));
    expect(PfColors.tagNew, const Color(0xFFC64709));

    expect(dark.brightness, Brightness.dark);
    expect(dark.scaffoldBackgroundColor, const Color(0xFF0F0D0B));
    expect(dark.extension<PfColors>()!.surfaceContainer, const Color(0xFF14110E));
    expect(dark.colorScheme.primary, const Color(0xFFFB923C));
    expect(dark.extension<PfColors>()!.stageStart, const Color(0xFF0C0A09));
  });

  test('typography uses Be Vietnam Pro, with Bangers for page and feature titles only', () {
    expect(PfText.displayLg.fontSize, 28);
    expect(PfText.displayLg.fontWeight, FontWeight.w800);
    expect(PfText.labelSm.fontSize, 12);
    expect(PfText.bodyMd.fontFamily, 'Be Vietnam Pro');
    expect(PfText.brandLogo.fontFamily, 'Be Vietnam Pro');
    expect(PfText.pageTitle.fontFamily, 'Bangers');
    expect(PfText.pageTitle.fontSize, 44);
    // Dưới 1,23 là cắt mất dấu tiếng Việt.
    expect(PfText.pageTitle.height, greaterThanOrEqualTo(1.23));
    expect(PfText.featureTitle.height, greaterThanOrEqualTo(1.23));
    expect(PfText.featureTitle.fontStyle, FontStyle.italic);
    expect(PfTheme.light.textTheme.bodyLarge!.fontFamily, 'Be Vietnam Pro');
  });

  test('radius, stroke, shadow, spacing and motion tokens match the web', () {
    expect([PfRadius.cover, PfRadius.tile, PfRadius.card, PfRadius.sheet], [0, 0, 0, 0]);
    expect(PfRadius.control, 4);
    expect([PfStroke.panel, PfStroke.control], [3, 2]);
    final shadow = PfShadow.hard(PfColors.light).single;
    expect(shadow.color, PfColors.light.pen);
    expect(shadow.offset, const Offset(2, 2));
    expect(shadow.blurRadius, 0);
    expect([PfSpace.xs, PfSpace.sm, PfSpace.md, PfSpace.lg, PfSpace.xl, PfSpace.xxl], [4, 8, 12, 16, 24, 32]);
    expect(PfMotion.press, const Duration(milliseconds: 140));
    expect(PfMotion.sheetEnter, const Duration(milliseconds: 260));
    expect(PfMotion.sheetExit, const Duration(milliseconds: 180));
  });

  test('dark palette text stays readable (WCAG AA)', () {
    const c = PfColors.dark;
    double contrast(Color a, Color b) {
      final x = a.computeLuminance() + 0.05, y = b.computeLuminance() + 0.05;
      return x > y ? x / y : y / x;
    }

    for (final bg in [c.surfaceContainer, c.surfaceContainerLow]) {
      for (final fg in [
        c.onSurface,
        c.onSurfaceSecondary,
        c.onSurfaceMeta,
        c.onSurfaceInactive,
        c.accentText,
        c.successFg,
        c.warningFg,
        c.errorFg,
        c.infoFg,
      ]) {
        expect(contrast(fg, bg), greaterThanOrEqualTo(4.5), reason: '$fg trên $bg');
      }
      expect(contrast(c.pen, bg), greaterThanOrEqualTo(3));
    }
    expect(contrast(c.onPrimary, c.primary), greaterThanOrEqualTo(4.5));
    expect(contrast(c.onInkTag, c.inkTagBg), greaterThanOrEqualTo(4.5));
  });

  testWidgets('context.pf follows the active theme brightness', (tester) async {
    late PfColors seen;
    Widget app(ThemeMode mode) => MaterialApp(
      theme: PfTheme.light,
      darkTheme: PfTheme.dark,
      themeMode: mode,
      home: Builder(
        builder: (context) {
          seen = context.pf;
          return const SizedBox();
        },
      ),
    );

    await tester.pumpWidget(app(ThemeMode.light));
    expect(seen.isDark, isFalse);
    await tester.pumpWidget(app(ThemeMode.dark));
    await tester.pumpAndSettle();
    expect(seen.isDark, isTrue);
  });
}
