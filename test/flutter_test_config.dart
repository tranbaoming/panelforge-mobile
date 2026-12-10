import 'dart:async';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

/// The app bundles its Google Fonts under assets/fonts/, so google_fonts loads them from the asset bundle the
/// first time a widget asks for a variant. That load finishes asynchronously and announces a "fontsChange"
/// system message, which schedules a relayout frame after the test that triggered it has already ended
/// ("An animation is still running even after the widget tree was disposed"). Loading every bundled variant
/// once per test file, before any widget is pumped, means widget tests only ever hit google_fonts' cache.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    _preloadBundledFonts();
    await GoogleFonts.pendingFonts();
    // Let the queued "fontsChange" system messages drain while no render tree is listening.
    await Future<void>.delayed(Duration.zero);
  });
  await testMain();
}

/// Mirrors the files in assets/fonts/.
void _preloadBundledFonts() {
  const normal = FontStyle.normal;
  const italic = FontStyle.italic;
  for (final (weight, style) in const [
    (FontWeight.w400, normal),
    (FontWeight.w500, normal),
    (FontWeight.w600, normal),
    (FontWeight.w700, normal),
    (FontWeight.w800, normal),
    (FontWeight.w700, italic),
  ]) {
    GoogleFonts.plusJakartaSans(fontWeight: weight, fontStyle: style);
  }
  for (final (weight, style) in const [
    (FontWeight.w400, normal),
    (FontWeight.w600, normal),
    (FontWeight.w700, normal),
    (FontWeight.w600, italic),
    (FontWeight.w700, italic),
  ]) {
    GoogleFonts.newsreader(fontWeight: weight, fontStyle: style);
  }
  GoogleFonts.jetBrainsMono(fontWeight: FontWeight.w400);
  GoogleFonts.jetBrainsMono(fontWeight: FontWeight.w700);
  GoogleFonts.bebasNeue();
}
