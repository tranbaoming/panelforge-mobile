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

    // M13 Hồ sơ là tab cuối; "Cài đặt khác" mở từ nhóm Ứng dụng & Khác.
    Future<void> openProfile(WidgetTester tester) async {
      await tester.tap(find.byTooltip('Hồ sơ'));
      await tester.pumpAndSettle();
    }

    Future<void> scrollTo(WidgetTester tester, Finder row, {double delta = 200}) async {
      await tester.scrollUntilVisible(row, delta, scrollable: find.byType(Scrollable).last);
      await tester.pumpAndSettle();
    }

    Future<void> openMoreSettings(WidgetTester tester) async {
      if (find.byType(SettingsPage).evaluate().isNotEmpty) return;
      await openProfile(tester);
      final more = find.byKey(const ValueKey('app-more'));
      await scrollTo(tester, more);
      await tester.tap(more);
      await tester.pumpAndSettle();
    }

    testWidgets('Theme setting in Hồ sơ switches between dark and light and is remembered', (
      WidgetTester tester,
    ) async {
      await openApp(tester);
      expect(Theme.of(tester.element(find.byType(Scaffold).first)).brightness == Brightness.dark, isFalse);
      await openProfile(tester);

      Future<void> pickTheme(String label) async {
        final row = find.byKey(const ValueKey('app-theme'));
        await scrollTo(tester, row);
        await tester.tap(row);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(ValueKey('choice-$label')));
        await tester.pumpAndSettle();
      }

      await pickTheme('Sáng');
      expect(Theme.of(tester.element(find.byType(Scaffold).first)).brightness == Brightness.dark, isFalse);
      expect(PreferencesService.getAppThemeMode(), 'light');

      await pickTheme('Tối');
      expect(Theme.of(tester.element(find.byType(Scaffold).first)).brightness == Brightness.dark, isTrue);
      expect(PreferencesService.getAppThemeMode(), 'dark');
    });

    testWidgets('M13 for guests: sign-in card, no account group or logout', (WidgetTester tester) async {
      await openApp(tester);
      await openProfile(tester);

      expect(find.byKey(const ValueKey('profile-sign-in')), findsOneWidget);
      expect(find.text('Đăng nhập / Đăng ký'), findsOneWidget);
      for (final label in [
        'Đọc truyện',
        'Ngôn ngữ đọc mặc định',
        'Chế độ đọc mặc định',
        'Ứng dụng & Khác',
        'Phiên bản',
      ]) {
        final row = find.text(label);
        await scrollTo(tester, row);
        expect(row, findsOneWidget, reason: label);
      }
      expect(find.text('Thông tin cá nhân'), findsNothing);
      expect(find.text('Bảo mật hai lớp (2FA)'), findsNothing);
      expect(find.byKey(const ValueKey('profile-logout')), findsNothing);
    });

    testWidgets('M13 signed in: profile card with masked email and the account group', (WidgetTester tester) async {
      await openApp(tester);
      signInAsReader(tester);
      await tester.pumpAndSettle();
      await openProfile(tester);

      expect(find.text('Reader'), findsOneWidget);
      expect(find.text('rea***@example.com'), findsOneWidget);
      expect(find.textContaining('đang theo dõi'), findsOneWidget);
      for (final label in ['Thông tin cá nhân', 'Mật khẩu', 'Bảo mật hai lớp (2FA)', 'Thiết bị đăng nhập']) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      final logout = find.byKey(const ValueKey('profile-logout'));
      await scrollTo(tester, logout);
      expect(logout, findsOneWidget);
    });

    testWidgets('Cài đặt khác keeps data, help and account tools', (WidgetTester tester) async {
      await openApp(tester);
      signInAsReader(tester);
      await tester.pumpAndSettle();
      await openMoreSettings(tester);

      for (final label in [
        'Truyện đã tải',
        'Cỡ chữ',
        'Xoá lịch sử đọc',
        'Xoá bộ nhớ đệm',
        'Đồng bộ ngay',
        'Câu hỏi thường gặp',
        'Liên hệ hỗ trợ',
        'Nhật ký lỗi',
        'Giấy phép mã nguồn mở',
        'Thiết bị tin cậy',
      ]) {
        final row = find.text(label);
        await scrollTo(tester, row);
        expect(row, findsOneWidget, reason: label);
      }
      final delete = find.text('Xoá tài khoản');
      await scrollTo(tester, delete);
      await tester.tap(delete);
      await tester.pumpAndSettle();
      // Hộp xác nhận nêu rõ hậu quả; Huỷ thì không làm gì.
      expect(find.textContaining('reader@example.com sẽ bị vô hiệu hóa'), findsOneWidget);
      await tester.tap(find.text('Huỷ'));
      await tester.pumpAndSettle();
      expect(find.byType(SettingsPage), findsOneWidget);
    });

    testWidgets('Terms open from Hồ sơ, FAQ from Cài đặt khác', (WidgetTester tester) async {
      await openApp(tester);
      await openProfile(tester);

      final legal = find.byKey(const ValueKey('app-legal'));
      await scrollTo(tester, legal);
      await tester.tap(legal);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('legal-terms')));
      await tester.pumpAndSettle();
      expect(find.byType(LegalPage), findsOneWidget);
      final wallet = find.text('4. Ví PanelForge và thanh toán');
      await scrollTo(tester, wallet);
      expect(wallet, findsOneWidget);

      await tester.tap(find.byTooltip('Quay lại'));
      await tester.pumpAndSettle();
      await openMoreSettings(tester);
      await tester.tap(find.text('Câu hỏi thường gặp'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mua bản Tiếng Việt có đọc được bản English không?'));
      await tester.pumpAndSettle();
      expect(find.textContaining('mua ngôn ngữ nào đọc ngôn ngữ đó'), findsOneWidget);
    });

    testWidgets('M13 reading options are saved and the reader defaults follow them', (WidgetTester tester) async {
      await openApp(tester);
      await openProfile(tester);

      for (final key in ['pref-keep-awake', 'pref-night', 'pref-wifi-only', 'pref-auto-download']) {
        final toggle = find.byKey(ValueKey(key));
        await scrollTo(tester, toggle);
        await tester.tap(toggle);
        await tester.pumpAndSettle();
      }
      expect(PreferencesService.getKeepScreenOn(), isTrue);
      expect(PreferencesService.getDefaultNightMode(), isTrue);
      expect(PreferencesService.getDownloadWifiOnly(), isTrue);
      expect(PreferencesService.getAutoDownloadFollowed(), isTrue);
      // Bộ chưa chỉnh riêng mở với đọc ban đêm; bộ đã chỉnh riêng giữ cài đặt của nó.
      expect(PreferencesService.getReaderSeriesSettings('never-opened').nightMode, isTrue);

      final language = find.byKey(const ValueKey('pref-language'));
      await scrollTo(tester, language, delta: -200);
      await tester.tap(language);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('choice-EN · English')));
      await tester.pumpAndSettle();
      expect(PreferencesService.getContentLanguage(), 'en');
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
