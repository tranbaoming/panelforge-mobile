import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:panelforge/design/pf_theme.dart';
import 'package:panelforge/design/pf_tokens.dart';

void main() {
  test('light and dark themes carry the redesign palette', () {
    final light = PfTheme.light;
    final dark = PfTheme.dark;

    expect(light.brightness, Brightness.light);
    expect(light.scaffoldBackgroundColor, const Color(0xFFF2F1EE));
    expect(light.extension<PfColors>(), same(PfColors.light));
    expect(light.colorScheme.primary, const Color(0xFF255CEB));

    expect(dark.brightness, Brightness.dark);
    expect(dark.scaffoldBackgroundColor, const Color(0xFF111214));
    expect(dark.extension<PfColors>()!.surfaceContainer, const Color(0xFF1C1D22));
    expect(dark.extension<PfColors>()!.stageStart, const Color(0xFF0B0C0E));
  });

  test('typography uses Inter with the mockup scale and Bebas Neue for the logo', () {
    expect(PfText.displayLg.fontSize, 28);
    expect(PfText.displayLg.fontWeight, FontWeight.w800);
    expect(PfText.labelSm.fontSize, 11);
    expect(PfText.bodyMd.fontFamily, 'Inter');
    expect(PfText.brandLogo.fontFamily, 'BebasNeue');
    expect(PfTheme.light.textTheme.bodyLarge!.fontFamily, 'Inter');
  });

  test('radius, spacing and motion tokens match the mockup config', () {
    expect([PfRadius.cover, PfRadius.tile, PfRadius.card, PfRadius.sheet], [10, 14, 18, 24]);
    expect([PfSpace.xs, PfSpace.sm, PfSpace.md, PfSpace.lg, PfSpace.xl, PfSpace.xxl], [4, 8, 12, 16, 24, 32]);
    expect(PfMotion.sheetEnter, const Duration(milliseconds: 260));
    expect(PfMotion.sheetExit, const Duration(milliseconds: 180));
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
