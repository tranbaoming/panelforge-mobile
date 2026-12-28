import 'package:flutter/material.dart';

/// Design tokens của phong cách "khung truyện in mực", khớp khu độc giả trên web.
///
/// Nguồn: `HUONG_DAN_UI_MOBILE.md` (28/12/2026), lấy từ `catalog-theme.css` và `v2.css` của web.
/// Màn hình mới chỉ dùng token ở đây (qua `context.pf`, `PfText`, `PfRadius`, `PfStroke`,
/// `PfSpace`, `PfMotion`).
/// Bảng tối [PfColors.dark] chốt ngày 28/12/2026: nền nâu đen, nét mực đổi thành kem dịu, nút cam chữ mực.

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
    required this.pen,
    required this.stageStart,
    required this.stageEnd,
  });

  final Brightness brightness;
  final Color primary;
  final Color onPrimary;
  final Color primaryContainer;
  final Color onPrimaryContainer;

  /// Nền của màn hình.
  final Color surface;

  /// Nền khung.
  final Color surfaceContainer;
  final Color surfaceContainerLow;
  final Color onSurface;
  final Color onSurfaceSecondary;
  final Color onSurfaceMeta;
  final Color onSurfaceInactive;

  /// Đường kẻ mảnh (hairline) và viền ô.
  final Color outline;
  final Color outlineStrong;

  /// Mực: viền khung, viền nút, bóng cứng.
  final Color pen;

  /// Gradient "charcoal stage" (hero, header chi tiết, thẻ số dư…).
  final Color stageStart;
  final Color stageEnd;

  // ── Màu không đổi theo chế độ ──────────────────────────────────────────
  /// Vạch tab và thanh tiến độ. Không đặt chữ trắng lên màu này (tương phản 2,8:1).
  static const Color accent = Color(0xFFF97316);
  static const Color tagNew = Color(0xFFC64709);
  static const Color star = Color(0xFFF59E0B);

  /// Giấy trắng và mực đen ở cả hai chế độ: nền mã QR, nền tranh, chữ dịch đặt trên trang truyện.
  static const Color paper = Color(0xFFFFFFFF);
  static const Color ink = Color(0xFF1A1A1A);
  static const Color success = Color(0xFF15803D);
  static const Color successContainer = Color(0xFFECFDF5);
  static const Color warning = Color(0xFF78350F);
  static const Color warningContainer = Color(0xFFFFFBEB);
  static const Color error = Color(0xFF9F1239);
  static const Color errorContainer = Color(0xFFFEF2F2);
  static const Color onStage = Color(0xFFFFFFFF);
  static const Color onStageMeta = Color(0xFFADAAA4);

  bool get isDark => brightness == Brightness.dark;

  // ── Màu trạng thái theo chế độ (M16): chữ/biểu tượng sáng hơn và nền trầm hơn ở chế độ tối ──
  Color get successFg => isDark ? const Color(0xFF7EE8C0) : success;
  Color get successBg => isDark ? const Color(0xFF132D22) : successContainer;
  Color get warningFg => isDark ? const Color(0xFFFFB26B) : warning;
  Color get warningBg => isDark ? const Color(0xFF3B2511) : warningContainer;
  Color get errorFg => isDark ? const Color(0xFFFF7D8C) : error;
  Color get errorBg => isDark ? const Color(0xFF3B191C) : errorContainer;

  // Biểu tượng và viền trạng thái. Chữ dùng *Fg ở trên vì màu chính của web chưa đủ tương phản cho chữ nhỏ.
  Color get successIcon => isDark ? successFg : const Color(0xFF119C72);
  Color get successBorder => isDark ? successFg.withValues(alpha: 0.45) : const Color(0xFF6EE7B7);
  Color get warningIcon => isDark ? warningFg : const Color(0xFFD6731E);
  Color get warningBorder => isDark ? warningFg.withValues(alpha: 0.45) : const Color(0xFFFCD34D);
  Color get errorIcon => isDark ? errorFg : const Color(0xFFD93A55);
  Color get errorBorder => isDark ? errorFg.withValues(alpha: 0.45) : const Color(0xFFFDA4AF);
  Color get infoFg => isDark ? const Color(0xFF60A5FA) : const Color(0xFF2563EB);
  Color get infoBg => isDark ? const Color(0xFF222C38) : const Color(0xFFEFF6FF);
  Color get infoBorder => isDark ? infoFg.withValues(alpha: 0.45) : const Color(0xFF93C5FD);

  // ── Vai trò suy ra ──
  /// Chữ mực đậm nhất: tab đang chọn, nút nền trắng.
  Color get penText => isDark ? onSurface : pen;

  /// Nhãn đặc màu mực (UP, số tập): chế độ tối đảo thành nền kem chữ mực.
  Color get inkTagBg => isDark ? onSurface : pen;
  Color get onInkTag => isDark ? onPrimary : Colors.white;

  /// Chữ và icon cam đang chọn, liên kết.
  Color get accentText => onPrimaryContainer;
  Color get primaryPressed => isDark ? accent : const Color(0xFFB23A0A);

  /// Vạch tab đang chọn.
  Color get marker => accent;
  Color get tagNewBg => isDark ? primary : tagNew;
  Color get onTagNew => onPrimary;

  LinearGradient get stageGradient =>
      LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [stageStart, stageEnd]);

  static const PfColors light = PfColors(
    brightness: Brightness.light,
    primary: Color(0xFFC64709),
    onPrimary: Color(0xFFFFFFFF),
    primaryContainer: Color(0xFFFFF4EC),
    onPrimaryContainer: Color(0xFFB23A0A),
    surface: Color(0xFFFFFFFF),
    surfaceContainer: Color(0xFFFFFFFF),
    surfaceContainerLow: Color(0xFFFFF4EC),
    onSurface: Color(0xFF20130A),
    onSurfaceSecondary: Color(0xFF65493A),
    onSurfaceMeta: Color(0xFF65493A),
    onSurfaceInactive: Color(0xFF7F7871),
    outline: Color(0xFFFBD5B8),
    outlineStrong: Color(0xFFD6CEC5),
    pen: Color(0xFF1A1A1A),
    stageStart: Color(0xFF141518),
    stageEnd: Color(0xFF24252A),
  );

  static const PfColors dark = PfColors(
    brightness: Brightness.dark,
    primary: Color(0xFFFB923C),
    onPrimary: Color(0xFF1C1917),
    primaryContainer: Color(0xFF33220F),
    onPrimaryContainer: Color(0xFFFDBA74),
    surface: Color(0xFF0F0D0B),
    surfaceContainer: Color(0xFF14110E),
    surfaceContainerLow: Color(0xFF261C13),
    onSurface: Color(0xFFF4F0E8),
    onSurfaceSecondary: Color(0xFFB5B2AB),
    onSurfaceMeta: Color(0xFF9F9B95),
    onSurfaceInactive: Color(0xFF8F8A83),
    outline: Color(0xFF33302D),
    outlineStrong: Color(0xFF534F4B),
    // Kem dịu hơn chữ: viền 3 px sáng như chữ sẽ chói khi đọc đêm.
    pen: Color(0xFFA39A8D),
    stageStart: Color(0xFF0C0A09),
    stageEnd: Color(0xFF14110E),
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
    pen: pen,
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
      pen: l(pen, other.pen),
      stageStart: l(stageStart, other.stageStart),
      stageEnd: l(stageEnd, other.stageEnd),
    );
  }
}

/// Bo góc: khung, bìa, sheet đều vuông; chỉ nút và ô chọn bo 4.
abstract final class PfRadius {
  static const double cover = 0;
  static const double tile = 0;
  static const double card = 0;
  static const double sheet = 0;
  static const double control = 4;

  /// Chỉ cho avatar, nút lưu tròn trên bìa và nhãn trạng thái nhỏ.
  static const double full = 9999;

  static const BorderRadius coverAll = BorderRadius.all(Radius.circular(cover));
  static const BorderRadius tileAll = BorderRadius.all(Radius.circular(tile));
  static const BorderRadius cardAll = BorderRadius.all(Radius.circular(card));
  static const BorderRadius controlAll = BorderRadius.all(Radius.circular(control));
  static const BorderRadius pill = BorderRadius.all(Radius.circular(full));
  static const BorderRadius sheetTop = BorderRadius.vertical(top: Radius.circular(sheet));
}

/// Độ dày nét mực.
abstract final class PfStroke {
  /// Viền khung lớn, kẻ ngăn giữa các vùng trong khung.
  static const double panel = 3;

  /// Viền nút, bìa, ô nhập, hộp thoại.
  static const double control = 2;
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
  static const Duration stateChange = Duration(milliseconds: 160);

  /// Nút lún khi nhấn.
  static const Duration press = Duration(milliseconds: 140);
  static const Duration sheetEnter = Duration(milliseconds: 260);
  static const Duration sheetExit = Duration(milliseconds: 180);
  static const Curve stateChangeCurve = Curves.easeOut;
  static const Curve sheetEnterCurve = Cubic(0.2, 0, 0, 1);
  static const Curve sheetExitCurve = Cubic(0.3, 0, 1, 1);
}

/// Bóng cứng, không nhoè.
abstract final class PfShadow {
  /// Nút lệch 2; bìa nghiêng 4; gói nổi bật 6.
  static List<BoxShadow> hard(PfColors c, [double offset = 2]) => [
    BoxShadow(color: c.pen, offset: Offset(offset, offset)),
  ];
}

/// Kiểu chữ: Be Vietnam Pro cho mọi thứ, Bangers chỉ cho tiêu đề trang và tên truyện nổi bật.
abstract final class PfText {
  static const String beVietnam = 'Be Vietnam Pro';
  static const String bangers = 'Bangers';

  /// Chữ "PanelForge" cạnh logo.
  static const TextStyle brandLogo = TextStyle(
    fontFamily: beVietnam,
    fontSize: 22,
    height: 1.3,
    letterSpacing: -0.66,
    fontWeight: FontWeight.w800,
  );

  /// Tiêu đề trang ("Thư viện", "Ví"). Giãn dòng dưới 1,23 sẽ cắt dấu tiếng Việt.
  static const TextStyle pageTitle = TextStyle(
    fontFamily: bangers,
    fontSize: 44,
    height: 1.23,
    fontWeight: FontWeight.w400,
  );

  /// Tên truyện trong khung nổi bật.
  static const TextStyle featureTitle = TextStyle(
    fontFamily: bangers,
    fontSize: 28,
    height: 1.25,
    fontWeight: FontWeight.w400,
    fontStyle: FontStyle.italic,
  );
  static const TextStyle displayLg = TextStyle(
    fontFamily: beVietnam,
    fontSize: 28,
    height: 1.3,
    fontWeight: FontWeight.w800,
  );
  static const TextStyle displayMd = TextStyle(
    fontFamily: beVietnam,
    fontSize: 24,
    height: 1.3,
    fontWeight: FontWeight.w800,
  );
  static const TextStyle headlineLg = TextStyle(
    fontFamily: beVietnam,
    fontSize: 20,
    height: 1.3,
    fontWeight: FontWeight.w800,
  );
  static const TextStyle panelTitle = TextStyle(
    fontFamily: beVietnam,
    fontSize: 18,
    height: 1.35,
    fontWeight: FontWeight.w800,
  );
  static const TextStyle titleMd = TextStyle(
    fontFamily: beVietnam,
    fontSize: 16,
    height: 1.4,
    fontWeight: FontWeight.w800,
  );
  static const TextStyle button = TextStyle(
    fontFamily: beVietnam,
    fontSize: 16,
    height: 1.35,
    fontWeight: FontWeight.w700,
  );
  static const TextStyle bodyMd = TextStyle(
    fontFamily: beVietnam,
    fontSize: 15,
    height: 1.55,
    fontWeight: FontWeight.w400,
  );
  static const TextStyle bodySm = TextStyle(
    fontFamily: beVietnam,
    fontSize: 14,
    height: 1.4,
    fontWeight: FontWeight.w700,
  );
  static const TextStyle labelMd = TextStyle(
    fontFamily: beVietnam,
    fontSize: 13,
    height: 1.4,
    fontWeight: FontWeight.w500,
  );
  static const TextStyle labelSm = TextStyle(
    fontFamily: beVietnam,
    fontSize: 12,
    height: 1.35,
    fontWeight: FontWeight.w600,
  );

  /// Số liệu (tiền, số trang) dùng chữ số bằng nhau.
  static const List<FontFeature> tabular = [FontFeature.tabularFigures()];
}

extension PfContext on BuildContext {
  /// Bảng màu redesign của theme hiện tại (mặc định bản sáng nếu theme chưa gắn).
  PfColors get pf => Theme.of(this).extension<PfColors>() ?? PfColors.light;
}
