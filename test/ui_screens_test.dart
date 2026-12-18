import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:panelforge/design/pf_ui.dart';
import 'package:panelforge/screens/explore/genres_ranking_page.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:panelforge/main.dart';
import 'package:panelforge/navigation/app_router.dart';
import 'package:panelforge/navigation/read_guard.dart';
import 'package:panelforge/providers/api_providers.dart';
import 'package:panelforge/screens/auth/login_page.dart';
import 'package:panelforge/screens/profile/legal_page.dart';
import 'package:panelforge/screens/profile/settings_page.dart';
import 'package:panelforge/screens/reader/comic_reader_page.dart';
import 'package:panelforge/services/preferences_service.dart';
import 'package:panelforge/theme/app_theme.dart';
import 'package:panelforge/widgets/forge_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await PreferencesService.init();
  });

  group('PanelForge App UI & Navigation Automated Tests', () {
    // Lazy Authentication: mở app vào thẳng Trang chủ, không qua màn Đăng nhập.
    Future<void> openApp(WidgetTester tester) async {
      await tester.pumpWidget(const ProviderScope(child: PanelForgeApp()));
      await tester.pumpAndSettle();
    }

    ProviderContainer containerOf(WidgetTester tester) =>
        ProviderScope.containerOf(tester.element(find.byType(PanelForgeApp)));

    void signInAsReader(WidgetTester tester) {
      containerOf(tester)
          .read(authStateProvider.notifier)
          .updateState(
            const AuthState(
              role: MobileAuthRole.reader,
              user: AuthUser(id: 'u1', email: 'reader@example.com', fullName: 'Reader', isActive: true),
            ),
          );
    }

    testWidgets('App opens straight to Truyện with the five redesign tabs when not signed in', (
      WidgetTester tester,
    ) async {
      await openApp(tester);

      expect(find.byType(LoginPage), findsNothing);
      expect(find.byType(PfBrandLogo), findsOneWidget);
      final nav = find.byType(PfBottomNavBar);
      for (final tab in ['Truyện', 'Thư viện', 'Ví', 'Thông báo', 'Hồ sơ']) {
        expect(find.descendant(of: nav, matching: find.byTooltip(tab)), findsOneWidget);
      }
    });

    testWidgets('every redesign route opens and old paths redirect to the new tabs', (WidgetTester tester) async {
      await openApp(tester);
      final router = containerOf(tester).read(appRouterProvider);

      for (final path in const [
        '/library',
        '/wallet',
        '/notifications',
        '/profile',
        '/search',
        '/genres',
        '/ranking',
        '/schedule',
        '/wallet/history',
        '/wallet/purchased',
        '/notifications/settings',
        '/downloads',
        '/series/s1',
        '/',
      ]) {
        router.go(path);
        await tester.pumpAndSettle();
        expect(router.state.uri.path, path, reason: path);
        expect(find.textContaining('Page Not Found'), findsNothing, reason: path);
        expect(tester.takeException(), isNull, reason: path);
      }

      for (final (legacy, target) in const [('/shop', '/wallet'), ('/activity', '/notifications'), ('/for-you', '/')]) {
        router.go(legacy);
        await tester.pumpAndSettle();
        expect(router.state.uri.path, target, reason: legacy);
      }
    });

    test('legacyRouteRedirect keeps the query string', () {
      expect(legacyRouteRedirect(Uri.parse('/shop?topup=1')), '/wallet?topup=1');
      expect(legacyRouteRedirect(Uri.parse('/series/abc')), isNull);
    });

    testWidgets('A chapter link opens the Reader for guests and can return to browsing', (WidgetTester tester) async {
      await openApp(tester);

      final router = containerOf(tester).read(appRouterProvider);
      router.push(readerPath('s1', 'c1'));
      await tester.pumpAndSettle();

      expect(find.byType(LoginPage), findsNothing);
      expect(find.byType(ComicReaderPage), findsOneWidget);

      router.pop();
      await tester.pumpAndSettle();
      expect(find.byType(LoginPage), findsNothing);
      expect(find.byTooltip('Truyện'), findsOneWidget);
    });

    testWidgets('After signing in with a Reader redirect, the requested chapter opens', (WidgetTester tester) async {
      await openApp(tester);

      final router = containerOf(tester).read(appRouterProvider);
      router.push(loginPathFor(readerPath('s1', 'c1')));
      await tester.pumpAndSettle();
      expect(find.byType(LoginPage), findsOneWidget);

      signInAsReader(tester);
      await tester.pump();
      // LoginPage rời màn hình sau frame kế tiếp (đợi GoRouter làm mới xong) rồi mới chạy hiệu ứng chuyển trang.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.byType(LoginPage), findsNothing);
      final reader = tester.widget<ComicReaderPage>(find.byType(ComicReaderPage));
      expect(reader.seriesId, 's1');
      expect(reader.chapterId, 'c1');
    });

    testWidgets('Home top bar shows the logo, search and notifications (no sign-in / theme buttons) and error state', (
      WidgetTester tester,
    ) async {
      await openApp(tester);

      final topBar = find.byType(PfRootTopBar);
      expect(find.descendant(of: topBar, matching: find.byType(PfBrandLogo)), findsOneWidget);
      expect(find.descendant(of: topBar, matching: find.byTooltip('Tìm kiếm')), findsOneWidget);
      expect(find.descendant(of: topBar, matching: find.byTooltip('Thông báo')), findsOneWidget);
      expect(find.text('Đăng nhập'), findsNothing);
      expect(find.byType(ThemeToggleButton), findsNothing);

      // Backend is unreachable in tests → clear error state with retry.
      expect(find.text('Không tải được dữ liệu'), findsOneWidget);
      expect(find.text('Thử lại'), findsOneWidget);
    });

    testWidgets('old For You link lands on Truyện without a VIP banner', (WidgetTester tester) async {
      await openApp(tester);

      final router = containerOf(tester).read(appRouterProvider)..go('/for-you');
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/');
      expect(find.text('VIP PANELFORGE'), findsNothing);
      expect(find.text('Không tải được dữ liệu'), findsOneWidget);
    });

    testWidgets('Shop tab shows the balance card and the top-up packages', (WidgetTester tester) async {
      await openApp(tester);

      await tester.tap(find.byTooltip('Ví'));
      await tester.pumpAndSettle();
      expect(find.text('Đăng nhập để xem số dư Ví và nạp tiền.'), findsOneWidget);
      expect(find.text('Số dư Ví'), findsOneWidget);
      expect(find.text('Nạp tiền vào Ví'), findsOneWidget);
      expect(find.text('GÓI VIP'), findsNothing);
      expect(find.text('20.000đ'), findsOneWidget);
    });

    testWidgets('/genres and /ranking open the M2 page in the matching mode', (WidgetTester tester) async {
      await openApp(tester);

      containerOf(tester).read(appRouterProvider).push('/genres?genre=Manga');
      await tester.pumpAndSettle();
      expect(find.byType(GenresRankingPage), findsOneWidget);
      expect(find.descendant(of: find.byType(PfPushedTopBar), matching: find.text('Thể loại')), findsOneWidget);

      containerOf(tester).read(appRouterProvider).push('/ranking?period=week');
      await tester.pumpAndSettle();
      expect(find.descendant(of: find.byType(PfPushedTopBar), matching: find.text('Xếp hạng')), findsOneWidget);
      expect(find.text('Tuần'), findsOneWidget);
    });

    testWidgets('Search tab responds to text input', (WidgetTester tester) async {
      await openApp(tester);

      containerOf(tester).read(appRouterProvider).push('/search');
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).first, 'Solo Leveling');
      await tester.pumpAndSettle();

      expect(find.text('Solo Leveling'), findsOneWidget);
    });

    // Cài đặt mở từ bánh răng (tooltip "Cài đặt") ở tab Cá nhân.
    Future<void> openSettings(WidgetTester tester) async {
      if (find.byType(SettingsPage).evaluate().isNotEmpty) return;
      await tester.tap(find.byTooltip('Hồ sơ'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Cài đặt'));
      await tester.pumpAndSettle();
    }

    Future<void> scrollTo(WidgetTester tester, Finder row) async {
      await tester.scrollUntilVisible(row, 200, scrollable: find.byType(Scrollable).last);
      await tester.pumpAndSettle();
    }

    testWidgets('Theme setting in Settings switches between dark and light and is remembered', (
      WidgetTester tester,
    ) async {
      await openApp(tester);
      expect(ForgeColors.isDark, isFalse);

      Future<void> pickTheme(String label) async {
        await openSettings(tester);
        await tester.tap(find.text('Giao diện'));
        await tester.pumpAndSettle();
        await tester.tap(find.text(label).last);
        await tester.pumpAndSettle();
      }

      await pickTheme('Sáng');
      expect(ForgeColors.isDark, isFalse);
      expect(PreferencesService.getAppThemeMode(), 'light');

      await pickTheme('Tối');
      expect(ForgeColors.isDark, isTrue);
      expect(PreferencesService.getAppThemeMode(), 'dark');
    });

    testWidgets('Profile tab shows the create-account card, my lists and History / Favorites tabs', (
      WidgetTester tester,
    ) async {
      await openApp(tester);
      await tester.tap(find.byTooltip('Hồ sơ'));
      await tester.pumpAndSettle();

      expect(find.text('Tạo tài khoản'), findsOneWidget);
      expect(find.text('Đăng nhập / Đăng ký'), findsOneWidget);
      for (final label in ['ĐỌC SAU', 'THEO DÕI', 'ĐÃ MỞ KHÓA', 'Lịch sử', 'Yêu thích']) {
        expect(find.text(label), findsOneWidget);
      }
      expect(find.text('Bạn chưa đọc truyện nào.'), findsOneWidget);

      await tester.tap(find.text('Yêu thích'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Chưa có truyện yêu thích'), findsOneWidget);
    });

    testWidgets('Settings lists account, app, help and legal sections (guest)', (WidgetTester tester) async {
      await openApp(tester);
      await openSettings(tester);

      for (final label in [
        'Tài khoản',
        'Đăng nhập / Đăng ký',
        'Cài đặt ứng dụng',
        'Ngôn ngữ',
        'Giao diện',
        'Giữ màn hình sáng khi đọc',
        'Thông báo',
        'Xoá lịch sử đọc',
        'Xoá bộ nhớ đệm',
        'Đồng bộ ngay',
        'Trợ giúp',
        'Câu hỏi thường gặp',
        'Liên hệ hỗ trợ',
        'Khác',
        'Điều khoản sử dụng',
        'Chính sách bảo mật',
        'Bản quyền',
        'Giấy phép mã nguồn mở',
        'Phiên bản',
      ]) {
        final row = find.text(label);
        await scrollTo(tester, row);
        expect(row, findsOneWidget, reason: label);
      }
      // Chưa đăng nhập: không có Đổi mật khẩu / Đăng xuất / Xoá tài khoản / Review.
      expect(find.text('Nhập mã Review'), findsNothing);
      expect(find.text('Đổi mật khẩu tài khoản'), findsNothing);
      expect(find.text('Bảo mật & phiên đăng nhập'), findsNothing);
      expect(find.text('Xoá tài khoản'), findsNothing);
      expect(find.text('Đăng xuất khỏi thiết bị này'), findsNothing);
    });

    testWidgets('Signed-in Settings shows password, trusted device, logout and delete account', (
      WidgetTester tester,
    ) async {
      await openApp(tester);
      signInAsReader(tester);
      await tester.pumpAndSettle();
      await openSettings(tester);

      for (final label in [
        'Hồ sơ của tôi',
        'Lịch sử giao dịch',
        'Bảo mật & phiên đăng nhập',
        'Xác Thực 2 Bước (2FA)',
        'Đổi mật khẩu tài khoản',
        'Thiết bị tin cậy',
        'Đăng xuất khỏi thiết bị này',
      ]) {
        final row = find.text(label);
        await scrollTo(tester, row);
        expect(row, findsOneWidget, reason: label);
      }
      final delete = find.text('Xoá tài khoản');
      await tester.scrollUntilVisible(delete, -200, scrollable: find.byType(Scrollable).last);
      await tester.pumpAndSettle();
      await tester.tap(delete);
      await tester.pumpAndSettle();
      // Hộp xác nhận nêu rõ hậu quả; Huỷ thì không làm gì.
      expect(find.textContaining('reader@example.com sẽ bị vô hiệu hóa'), findsOneWidget);
      await tester.tap(find.text('Huỷ'));
      await tester.pumpAndSettle();
      expect(find.byType(SettingsPage), findsOneWidget);
    });

    testWidgets('Terms of Service and FAQ open from Settings', (WidgetTester tester) async {
      await openApp(tester);
      await openSettings(tester);

      final terms = find.text('Điều khoản sử dụng');
      await scrollTo(tester, terms);
      await tester.tap(terms);
      await tester.pumpAndSettle();
      expect(find.byType(LegalPage), findsOneWidget);
      final wallet = find.text('4. Ví PanelForge và thanh toán');
      await scrollTo(tester, wallet);
      expect(wallet, findsOneWidget);

      await tester.tap(find.byTooltip('Quay lại'));
      await tester.pumpAndSettle();
      final faq = find.text('Câu hỏi thường gặp');
      await tester.scrollUntilVisible(faq, -200, scrollable: find.byType(Scrollable).last);
      await tester.pumpAndSettle();
      await tester.tap(faq);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mua bản Tiếng Việt có đọc được bản English không?'));
      await tester.pumpAndSettle();
      expect(find.textContaining('mua ngôn ngữ nào đọc ngôn ngữ đó'), findsOneWidget);
    });

    testWidgets('Keep-screen-on switch is saved to preferences', (WidgetTester tester) async {
      await openApp(tester);
      await openSettings(tester);

      final toggle = find.byType(Switch);
      await tester.ensureVisible(toggle);
      await tester.pumpAndSettle();
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(PreferencesService.getKeepScreenOn(), isTrue);
    });

    testWidgets('Thông báo tab shows the M12 feed without Review center', (WidgetTester tester) async {
      await openApp(tester);
      await tester.tap(find.byTooltip('Thông báo').last);
      await tester.pumpAndSettle();

      expect(find.text('Chỉ chưa đọc'), findsOneWidget);
      expect(find.byKey(const ValueKey('notices-settings')), findsOneWidget);
      expect(find.text('Trung tâm Review bản thảo'), findsNothing);
    });
  });
}
