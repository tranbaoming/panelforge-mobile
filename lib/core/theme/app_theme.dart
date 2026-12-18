import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../widgets/motion.dart';

class AppColors {
  // Brand / Accent
  static const Color primary = Color(0xFF255CEB); // = PfColors.accent (redesign)
  static const Color primaryLight = Color(0xFF5B85F0);
  static const Color primaryDark = Color(0xFF1B47BD);
  static const Color primarySubtle = Color(0x26255CEB); // 15% opacity

  // Light Theme (Paper Vellum)
  static const Color lightBg = Color(0xFFFCF9F2);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightCard = Color(0xFFF7F4EC);
  static const Color lightBorder = Color(0xFFE5E2DB);
  static const Color lightTextPrimary = Color(0xFF1E2024);
  static const Color lightTextSecondary = Color(0xFF6B7280);
  static const Color lightVintagePaper = Color(0xFFF4EEDD);

  // Dark Theme (Obsidian Glass)
  static const Color darkBg = Color(0xFF13161F); // Deep Obsidian Slate (dịu mắt hơn đen tuyền)
  static const Color darkSurface = Color(0xFF1E2330); // Thẻ, ô nhập, thanh điều hướng
  static const Color darkCard = Color(0xFF242A38); // Khối lồng trong thẻ / hộp thoại
  static const Color darkBorder = Color(0xFF282E3E); // Bề mặt nổi, đường kẻ 1px
  static const Color darkTextPrimary = Color(0xFFF3F4F6);
  static const Color darkTextSecondary = Color(0xFF9CA3AF);

  // Semantic
  static const Color mint = Color(0xFF10B981); // Còn hạn / Đã xong
  static const Color mintSubtle = Color(0x2610B981);
  static const Color rose = Color(0xFFEF4444); // Đã hết hạn / Cảnh báo
  static const Color roseSubtle = Color(0x26EF4444);
  static const Color amber = Color(0xFFF59E0B);
  static const Color blue = Color(0xFF3B82F6);

  // Tiền tệ / mở khóa chương (số dư Ví, thanh số chương)
  static const Color gold = Color(0xFFFBBF24);

  // Huy hiệu trạng thái
  static const Color badgeNewText = Color(0xFF255CEB); // chữ trên nền cam trong suốt [primarySubtle]
  static const Color badgeUp = Color(0xFF0EA5E9); // UP: xanh da trời
  static const Color badgeSale = Color(0xFFF43F5E); // SALE: hồng đỏ
}

class AppTheme {
  /// Thanh điều hướng Material 3 (NavigationBar): nền Obsidian, viên thuốc cam 15%, mục chưa chọn màu xám.
  static NavigationBarThemeData _navigationBarTheme({required bool dark}) => NavigationBarThemeData(
    backgroundColor: dark ? AppColors.darkBg : AppColors.lightSurface,
    indicatorColor: AppColors.primarySubtle,
    surfaceTintColor: Colors.transparent,
    height: 68,
    iconTheme: WidgetStateProperty.resolveWith(
      (s) => IconThemeData(
        color: s.contains(WidgetState.selected) ? AppColors.primary : AppColors.darkTextSecondary,
        size: 23,
      ),
    ),
    labelTextStyle: WidgetStateProperty.resolveWith(
      (s) => GoogleFonts.plusJakartaSans(
        fontSize: 11,
        fontWeight: s.contains(WidgetState.selected) ? FontWeight.w800 : FontWeight.w600,
        color: s.contains(WidgetState.selected) ? AppColors.primary : AppColors.darkTextSecondary,
      ),
    ),
  );

  static ThemeData get lightTheme {
    final textTheme = GoogleFonts.plusJakartaSansTextTheme(ThemeData.light().textTheme);

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      pageTransitionsTheme: ForgeMotion.pageTransitions,
      scaffoldBackgroundColor: AppColors.lightBg,
      colorScheme: const ColorScheme.light(
        primary: AppColors.primary,
        onPrimary: Colors.white,
        secondary: AppColors.primaryDark,
        surface: AppColors.lightSurface,
        onSurface: AppColors.lightTextPrimary,
        error: AppColors.rose,
        outline: AppColors.lightBorder,
      ),
      textTheme: textTheme.copyWith(
        displayLarge: GoogleFonts.newsreader(
          fontSize: 32,
          fontWeight: FontWeight.w700,
          color: AppColors.lightTextPrimary,
          letterSpacing: -0.5,
        ),
        displayMedium: GoogleFonts.newsreader(
          fontSize: 26,
          fontWeight: FontWeight.w700,
          color: AppColors.lightTextPrimary,
        ),
        displaySmall: GoogleFonts.newsreader(
          fontSize: 22,
          fontWeight: FontWeight.w600,
          color: AppColors.lightTextPrimary,
        ),
        headlineMedium: GoogleFonts.newsreader(
          fontSize: 20,
          fontWeight: FontWeight.w600,
          color: AppColors.lightTextPrimary,
        ),
        titleLarge: GoogleFonts.plusJakartaSans(
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: AppColors.lightTextPrimary,
        ),
        titleMedium: GoogleFonts.plusJakartaSans(
          fontSize: 16,
          fontWeight: FontWeight.w600,
          color: AppColors.lightTextPrimary,
        ),
        bodyLarge: GoogleFonts.plusJakartaSans(
          fontSize: 15,
          fontWeight: FontWeight.w400,
          color: AppColors.lightTextPrimary,
          height: 1.5,
        ),
        bodyMedium: GoogleFonts.plusJakartaSans(
          fontSize: 13,
          fontWeight: FontWeight.w400,
          color: AppColors.lightTextSecondary,
          height: 1.4,
        ),
        labelLarge: GoogleFonts.plusJakartaSans(fontSize: 13, fontWeight: FontWeight.w600, letterSpacing: 0.2),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.lightBg.withValues(alpha: 0.95),
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        iconTheme: const IconThemeData(color: AppColors.lightTextPrimary),
        titleTextStyle: GoogleFonts.newsreader(
          fontSize: 22,
          fontWeight: FontWeight.w700,
          color: AppColors.lightTextPrimary,
        ),
      ),
      navigationBarTheme: _navigationBarTheme(dark: false),
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: AppColors.lightSurface,
        selectedItemColor: AppColors.primary,
        unselectedItemColor: AppColors.lightTextSecondary,
        elevation: 12,
        type: BottomNavigationBarType.fixed,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          textStyle: GoogleFonts.plusJakartaSans(fontSize: 14, fontWeight: FontWeight.w700),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.lightSurface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.lightBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.lightBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.primary, width: 2),
        ),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: AppColors.primary,
        inactiveTrackColor: AppColors.primary.withValues(alpha: 0.25),
        thumbColor: AppColors.primary,
        overlayColor: AppColors.primary.withValues(alpha: 0.2),
        trackHeight: 4,
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
      ),
    );
  }

  static ThemeData get darkTheme {
    final textTheme = GoogleFonts.plusJakartaSansTextTheme(ThemeData.dark().textTheme);

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      pageTransitionsTheme: ForgeMotion.pageTransitions,
      scaffoldBackgroundColor: AppColors.darkBg,
      colorScheme: const ColorScheme.dark(
        primary: AppColors.primary,
        onPrimary: Colors.white,
        secondary: AppColors.primaryLight,
        tertiary: AppColors.gold,
        surfaceContainerHighest: AppColors.darkBorder,
        onSurfaceVariant: AppColors.darkTextSecondary,
        surface: AppColors.darkSurface,
        onSurface: AppColors.darkTextPrimary,
        error: AppColors.rose,
        outline: AppColors.darkBorder,
      ),
      textTheme: textTheme.copyWith(
        displayLarge: GoogleFonts.newsreader(
          fontSize: 32,
          fontWeight: FontWeight.w700,
          color: AppColors.darkTextPrimary,
          letterSpacing: -0.5,
        ),
        displayMedium: GoogleFonts.newsreader(
          fontSize: 26,
          fontWeight: FontWeight.w700,
          color: AppColors.darkTextPrimary,
        ),
        displaySmall: GoogleFonts.newsreader(
          fontSize: 22,
          fontWeight: FontWeight.w600,
          color: AppColors.darkTextPrimary,
        ),
        headlineMedium: GoogleFonts.newsreader(
          fontSize: 20,
          fontWeight: FontWeight.w600,
          color: AppColors.darkTextPrimary,
        ),
        titleLarge: GoogleFonts.plusJakartaSans(
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: AppColors.darkTextPrimary,
        ),
        titleMedium: GoogleFonts.plusJakartaSans(
          fontSize: 16,
          fontWeight: FontWeight.w600,
          color: AppColors.darkTextPrimary,
        ),
        bodyLarge: GoogleFonts.plusJakartaSans(
          fontSize: 15,
          fontWeight: FontWeight.w400,
          color: AppColors.darkTextPrimary,
          height: 1.5,
        ),
        bodyMedium: GoogleFonts.plusJakartaSans(
          fontSize: 13,
          fontWeight: FontWeight.w400,
          color: AppColors.darkTextSecondary,
          height: 1.4,
        ),
        labelLarge: GoogleFonts.plusJakartaSans(fontSize: 13, fontWeight: FontWeight.w600, letterSpacing: 0.2),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.darkBg.withValues(alpha: 0.95),
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        iconTheme: const IconThemeData(color: AppColors.darkTextPrimary),
        titleTextStyle: GoogleFonts.newsreader(
          fontSize: 22,
          fontWeight: FontWeight.w700,
          color: AppColors.darkTextPrimary,
        ),
      ),
      navigationBarTheme: _navigationBarTheme(dark: true),
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: AppColors.darkSurface,
        selectedItemColor: AppColors.primary,
        unselectedItemColor: AppColors.darkTextSecondary,
        elevation: 12,
        type: BottomNavigationBarType.fixed,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          textStyle: GoogleFonts.plusJakartaSans(fontSize: 14, fontWeight: FontWeight.w700),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.darkSurface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.darkBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.darkBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.primary, width: 2),
        ),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: AppColors.primary,
        inactiveTrackColor: AppColors.primary.withValues(alpha: 0.25),
        thumbColor: AppColors.primary,
        overlayColor: AppColors.primary.withValues(alpha: 0.2),
        trackHeight: 4,
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
      ),
    );
  }
}

/// Bảng màu giao diện đọc truyện (trang chủ, khám phá, chi tiết, DS Chương) cho cả chế độ Sáng và Tối.
/// `PanelForgeApp` gọi [apply] theo độ sáng hiệu lực của theme và dựng lại cây widget khi đổi chế độ.
class ForgeColors {
  ForgeColors._();
  static bool _dark = true;
  static bool get isDark => _dark;
  static void apply(Brightness brightness) => _dark = brightness == Brightness.dark;

  // Bảng màu cũ ánh xạ sang token của redesign (lib/design/pf_tokens.dart) để widget chưa viết lại
  // vẫn đúng màu ở cả chế độ sáng và tối (TASK-40.18).
  static const masthead = Color(0xFF141518);
  static const onMasthead = Color(0xFFFFFFFF);
  static const action = Color(0xFF255CEB);
  static Color get actionText => action;
  static Color get bg => _dark ? const Color(0xFF111214) : const Color(0xFFF2F1EE);
  static Color get surface => _dark ? const Color(0xFF1C1D22) : const Color(0xFFFFFFFF);
  static Color get card => surface;
  static Color get tile => surface;
  static Color get navBar => bg;
  static Color get bottomBar => bg;
  static Color get chip => _dark ? const Color(0xFF16171B) : const Color(0xFFF7F6F3);
  static Color get divider => _dark ? const Color(0xFF2A2B31) : const Color(0xFFE6E3DE);
  static Color get border => divider;
  static Color get searchBorder => _dark ? const Color(0xFF3A3B42) : const Color(0xFFD6D3CD);
  static Color get text => _dark ? const Color(0xFFF3F2EF) : const Color(0xFF18181B);
  static Color get textSoft => _dark ? const Color(0xFFD6D3CD) : const Color(0xFF3B3A38);

  /// Màu nhấn (= PfColors.accent) — chỉ dùng cho hành động chính.
  static const Color accent = Color(0xFF255CEB);
  static const Color accentSoft = Color(0x26255CEB);
  static const Color accentText = Color(0xFF5B85F0);

  /// Vàng hổ phách — tiền tệ Ví, thanh số chương / giá mở khóa.
  static const Color gold = Color(0xFFF59E0B);
  static const Color up = Color(0xFF0EA5E9);
  static const Color sale = Color(0xFFF43F5E);
  static const Color hot = Color(0xFFFF3D1F);
  static const Color muted = Color(0xFF8C8984);
  static const Color blue = Color(0xFF2B95FF);
  static const Color green = Color(0xFF15803D);
  static const Color danger = Color(0xFFBE123C);
}

/// Kiểu chữ số canh cột (giá, số dư, số chương, lượt đọc) — `FontFeature.tabularFigures()` giữ các chữ số
/// cùng độ rộng để giá trong danh sách thẳng hàng và số không "nhảy" khi cập nhật.
class ForgeText {
  ForgeText._();

  static const List<FontFeature> tabularFeatures = [FontFeature.tabularFigures()];

  static TextStyle heading({double size = 26, Color? color}) => GoogleFonts.newsreader(
    fontSize: size,
    fontWeight: FontWeight.w700,
    height: 1.05,
    color: color ?? ForgeColors.text,
  );

  /// Plus Jakarta Sans với chữ số canh cột.
  static TextStyle tabular({double fontSize = 14, FontWeight fontWeight = FontWeight.w800, Color? color}) =>
      GoogleFonts.plusJakartaSans(
        fontSize: fontSize,
        fontWeight: fontWeight,
        color: color ?? ForgeColors.text,
        fontFeatures: tabularFeatures,
      );
}
