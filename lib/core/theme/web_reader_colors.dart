import 'package:flutter/material.dart';

/// Reader catalog colors from the web catalog banner, independent of app mode.
abstract final class WebCatalogColors {
  static const night = Color(0xFF19171C);
  static const stage = Color(0xFF221C25);
  static const header = Color(0xFF30202A);
  static const paper = Color(0xFFF4EFED);
  static const panel = Color(0xFFFFFCFA);
  static const ink = Color(0xFF241E22);
  static const muted = Color(0xFF645961);
  static const onNight = Color(0xFFFFF9F6);
  static const onNightMuted = Color(0xFFD5CBD2);
  static const edge = Color(0xFFE9DFDC);
  static const edgeDark = Color(0xFF484049);
  static const primary = Color(0xFFBA3C0A);
  static const inset = Color(0xFFF2E7DD);
}

/// Palette used by the web Wallet and other Studio-themed Reader screens.
class WebStudioColors {
  const WebStudioColors(this.dark);
  static const paper = WebStudioColors(false);

  factory WebStudioColors.of(BuildContext context) =>
      WebStudioColors(Theme.of(context).brightness == Brightness.dark);

  final bool dark;
  Color get background =>
      dark ? const Color(0xFF141210) : const Color(0xFFFAF8F5);
  Color get panel => dark ? const Color(0xFF181512) : const Color(0xFFFCFBF8);
  Color get field => dark ? const Color(0xFF1C1917) : Colors.white;
  Color get header => dark ? const Color(0xFF2A231C) : const Color(0xFFFBF5EC);
  Color get border => dark ? const Color(0x24F4F0E8) : const Color(0xFFD8D2C5);
  Color get ink => dark ? const Color(0xFFF4F0E8) : const Color(0xFF1C1917);
  Color get muted => dark ? const Color(0xB8F4F0E8) : const Color(0xFF57534E);
  Color get action => dark ? const Color(0xFFF97316) : const Color(0xFFC2410C);
  Color get onAction => dark ? const Color(0xFF1C1917) : Colors.white;
}
