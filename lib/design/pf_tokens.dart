import 'package:flutter/material.dart';

/// Design tokens của bộ mockup "Mobile redesign" (M1–M18).
///
/// Nguồn: khối `tailwind-config` trong mỗi `code.html` của
/// `Mobile redesign/Mobile 1|2/stitch_panelforge_reader_mobile_prompts/*`.
/// Màn hình mới chỉ dùng token ở đây (qua `context.pf`, `PfText`, `PfRadius`,
/// `PfSpace`, `PfMotion`), không dùng `AppColors` / `ForgeColors` cũ.

/// Bảng màu theo chế độ sáng / tối, gắn vào [ThemeData] như một [ThemeExtension].
@immutable
class PfColors extends ThemeExtension<PfColors> {
  const PfColors({
    required this.brightness,
    required this.primary,
    required this.onPrimary,
    required this.primaryContainer,
    required this.onPrimaryContainer,
    required this.surface,
    required this.surfaceContainer,
    required this.surfaceContainerLow,
    required this.onSurface,
    required this.onSurfaceSecondary,
    required this.onSurfaceMeta,
    required this.onSurfaceInactive,
    required this.outline,
    required this.outlineStrong,
    required this.stageStart,
    required this.stageEnd,
  });

  final Brightness brightness;
  final Color primary;
  final Color onPrimary;
  final Color primaryContainer;
  final Color onPrimaryContainer;

  /// Nền "giấy" của màn hình.
  final Color surface;

  /// Thẻ trắng (sáng) / thẻ xám than (tối).
  final Color surfaceContainer;
  final Color surfaceContainerLow;
  final Color onSurface;
  final Color onSurfaceSecondary;
  final Color onSurfaceMeta;
  final Color onSurfaceInactive;

  /// Đường kẻ mảnh (hairline) và viền ô.
  final Color outline;
  final Color outlineStrong;

  /// Gradient "charcoal stage" (hero, header chi tiết, thẻ số dư…).
  final Color stageStart;
  final Color stageEnd;

  // ── Màu không đổi theo chế độ ──────────────────────────────────────────
  static const Color accent = Color(0xFF2F6BFF);
  static const Color tagNew = Color(0xFFFF4D5E);
  static const Color star = Color(0xFFF59E0B);
  static const Color success = Color(0xFF15803D);
  static const Color successContainer = Color(0xFFDCFCE7);
  static const Color warning = Color(0xFF78350F);
  static const Color warningContainer = Color(0xFFFEF3C7);
  static const Color error = Color(0xFF9F1239);
  static const Color errorContainer = Color(0xFFFFE4E6);
  static const Color onStage = Color(0xFFFFFFFF);
  static const Color onStageMeta = Color(0xFFADAAA4);

  bool get isDark => brightness == Brightness.dark;

  // ── Màu trạng thái theo chế độ (M16): chữ/biểu tượng sáng hơn và nền trầm hơn ở chế độ tối ──
  Color get successFg => isDark ? const Color(0xFF4ADE80) : success;
  Color get successBg => isDark ? const Color(0xFF12291B) : successContainer;
  Color get warningFg => isDark ? const Color(0xFFFBBF24) : warning;
  Color get warningBg => isDark ? const Color(0xFF2E2410) : warningContainer;
  Color get errorFg => isDark ? const Color(0xFFFB7185) : error;
  Color get errorBg => isDark ? const Color(0xFF2E1219) : errorContainer;

  LinearGradient get stageGradient =>
      LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [stageStart, stageEnd]);

  static const PfColors light = PfColors(
    brightness: Brightness.light,
    primary: Color(0xFF255CEB),
    onPrimary: Color(0xFFFFFFFF),
    primaryContainer: Color(0xFFEEF3FF),
    onPrimaryContainer: Color(0xFF00297A),
    surface: Color(0xFFF2F1EE),
    surfaceContainer: Color(0xFFFFFFFF),
    surfaceContainerLow: Color(0xFFF7F6F3),
    onSurface: Color(0xFF18181B),
    onSurfaceSecondary: Color(0xFF3B3A38),
    onSurfaceMeta: Color(0xFF5E5C58),
    onSurfaceInactive: Color(0xFF8C8984),
    outline: Color(0xFFE6E3DE),
    outlineStrong: Color(0xFFD6D3CD),
    stageStart: Color(0xFF141518),
    stageEnd: Color(0xFF24252A),
  );

  static const PfColors dark = PfColors(
    brightness: Brightness.dark,
    primary: Color(0xFF255CEB),
    onPrimary: Color(0xFFFFFFFF),
    primaryContainer: Color(0xFF162447),
    onPrimaryContainer: Color(0xFFB5C4FF),
    surface: Color(0xFF111214),
    surfaceContainer: Color(0xFF1C1D22),
    surfaceContainerLow: Color(0xFF16171B),
    onSurface: Color(0xFFF3F2EF),
    onSurfaceSecondary: Color(0xFFD6D3CD),
    onSurfaceMeta: Color(0xFFA09D97),
    onSurfaceInactive: Color(0xFF7A7772),
    outline: Color(0xFF2A2B31),
    outlineStrong: Color(0xFF3A3B42),
    // M16: stage tối hơn nền thẻ để vẫn tách lớp.
    stageStart: Color(0xFF0B0C0E),
    stageEnd: Color(0xFF1C1D22),
  );

  @override
  PfColors copyWith({Brightness? brightness, Color? primary, Color? surface, Color? surfaceContainer}) => PfColors(
    brightness: brightness ?? this.brightness,
    primary: primary ?? this.primary,
    onPrimary: onPrimary,
    primaryContainer: primaryContainer,
    onPrimaryContainer: onPrimaryContainer,
    surface: surface ?? this.surface,
    surfaceContainer: surfaceContainer ?? this.surfaceContainer,
    surfaceContainerLow: surfaceContainerLow,
    onSurface: onSurface,
    onSurfaceSecondary: onSurfaceSecondary,
    onSurfaceMeta: onSurfaceMeta,
    onSurfaceInactive: onSurfaceInactive,
    outline: outline,
    outlineStrong: outlineStrong,
    stageStart: stageStart,
    stageEnd: stageEnd,
  );

  @override
  PfColors lerp(ThemeExtension<PfColors>? other, double t) {
    if (other is! PfColors) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return PfColors(
      brightness: t < 0.5 ? brightness : other.brightness,
      primary: l(primary, other.primary),
      onPrimary: l(onPrimary, other.onPrimary),
      primaryContainer: l(primaryContainer, other.primaryContainer),
      onPrimaryContainer: l(onPrimaryContainer, other.onPrimaryContainer),
      surface: l(surface, other.surface),
      surfaceContainer: l(surfaceContainer, other.surfaceContainer),
      surfaceContainerLow: l(surfaceContainerLow, other.surfaceContainerLow),
      onSurface: l(onSurface, other.onSurface),
      onSurfaceSecondary: l(onSurfaceSecondary, other.onSurfaceSecondary),
      onSurfaceMeta: l(onSurfaceMeta, other.onSurfaceMeta),
      onSurfaceInactive: l(onSurfaceInactive, other.onSurfaceInactive),
      outline: l(outline, other.outline),
      outlineStrong: l(outlineStrong, other.outlineStrong),
      stageStart: l(stageStart, other.stageStart),
      stageEnd: l(stageEnd, other.stageEnd),
    );
  }
}

/// Bo góc.
abstract final class PfRadius {
  static const double logoTile = 8;
  static const double cover = 10;
  static const double tile = 14;
  static const double card = 18;
  static const double sheet = 24;
  static const double full = 9999;

  static const BorderRadius coverAll = BorderRadius.all(Radius.circular(cover));
  static const BorderRadius tileAll = BorderRadius.all(Radius.circular(tile));
  static const BorderRadius cardAll = BorderRadius.all(Radius.circular(card));
  static const BorderRadius pill = BorderRadius.all(Radius.circular(full));
  static const BorderRadius sheetTop = BorderRadius.vertical(top: Radius.circular(sheet));
}

/// Khoảng cách.
abstract final class PfSpace {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;
  static const double screenMargin = 16;
  static const double cardGap = 16;

  /// Chiều cao cố định trong mockup.
  static const double topBar = 56;
  static const double bottomBar = 64;
  static const double heroHeight = 260;
  static const double detailStageHeight = 340;
}

/// Thời lượng & đường cong chuyển động.
abstract final class PfMotion {
  static const Duration stateChange = Duration(milliseconds: 120);
  static const Duration sheetEnter = Duration(milliseconds: 260);
  static const Duration sheetExit = Duration(milliseconds: 180);
  static const Curve stateChangeCurve = Curves.easeOut;
  static const Curve sheetEnterCurve = Cubic(0.2, 0, 0, 1);
  static const Curve sheetExitCurve = Cubic(0.3, 0, 1, 1);
}

/// Đổ bóng dùng trong mockup.
abstract final class PfShadow {
  /// Thẻ trắng trên nền giấy.
  static const List<BoxShadow> card = [
    BoxShadow(color: Color(0x0F141416), offset: Offset(0, 1), blurRadius: 2),
    BoxShadow(color: Color(0x0F141416), offset: Offset(0, 8), blurRadius: 24),
  ];

  /// Ô bìa truyện.
  static const List<BoxShadow> cover = [BoxShadow(color: Color(0x1A141416), offset: Offset(0, 2), blurRadius: 8)];

  /// Nút xanh đặc chính.
  static const List<BoxShadow> primaryButton = [
    BoxShadow(color: Color(0x382F6BFF), offset: Offset(0, 6), blurRadius: 16),
  ];

  /// Bottom sheet.
  static const List<BoxShadow> sheet = [BoxShadow(color: Color(0x59000000), offset: Offset(0, -8), blurRadius: 32)];

  /// Ở chế độ tối bóng của thẻ gần như không thấy — bỏ để đỡ tốn vẽ.
  static List<BoxShadow> cardFor(PfColors c) => c.isDark ? const [] : card;
}

/// Kiểu chữ: Inter cho mọi thứ, Bebas Neue cho logo.
abstract final class PfText {
  static const String inter = 'Inter';
  static const String bebas = 'BebasNeue';

  static const TextStyle brandLogo = TextStyle(
    fontFamily: bebas,
    fontSize: 22,
    height: 24 / 22,
    letterSpacing: 1.2,
    fontWeight: FontWeight.w400,
  );
  static const TextStyle displayLg = TextStyle(
    fontFamily: inter,
    fontSize: 28,
    height: 34 / 28,
    letterSpacing: -0.5,
    fontWeight: FontWeight.w800,
  );
  static const TextStyle displayMd = TextStyle(
    fontFamily: inter,
    fontSize: 24,
    height: 30 / 24,
    letterSpacing: -0.3,
    fontWeight: FontWeight.w800,
  );
  static const TextStyle headlineLg = TextStyle(
    fontFamily: inter,
    fontSize: 20,
    height: 26 / 20,
    letterSpacing: -0.2,
    fontWeight: FontWeight.w800,
  );
  static const TextStyle titleMd = TextStyle(
    fontFamily: inter,
    fontSize: 16,
    height: 22 / 16,
    fontWeight: FontWeight.w700,
  );
  static const TextStyle bodyMd = TextStyle(
    fontFamily: inter,
    fontSize: 15,
    height: 22 / 15,
    fontWeight: FontWeight.w400,
  );
  static const TextStyle bodySm = TextStyle(
    fontFamily: inter,
    fontSize: 14,
    height: 20 / 14,
    fontWeight: FontWeight.w700,
  );
  static const TextStyle labelMd = TextStyle(
    fontFamily: inter,
    fontSize: 13,
    height: 18 / 13,
    fontWeight: FontWeight.w500,
  );
  static const TextStyle labelSm = TextStyle(
    fontFamily: inter,
    fontSize: 11,
    height: 14 / 11,
    fontWeight: FontWeight.w600,
  );

  /// Số liệu (tiền, số trang) dùng chữ số bằng nhau.
  static const List<FontFeature> tabular = [FontFeature.tabularFigures()];
}

extension PfContext on BuildContext {
  /// Bảng màu redesign của theme hiện tại (mặc định bản sáng nếu theme chưa gắn).
  PfColors get pf => Theme.of(this).extension<PfColors>() ?? PfColors.light;
}
