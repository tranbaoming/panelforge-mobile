import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../design/pf_gallery_page.dart';
import '../providers/api_providers.dart';
import '../screens/auth/login_page.dart';
import '../screens/explore/explore_page.dart';
import '../screens/explore/search_page.dart';
import '../models/ranking_models.dart';
import '../screens/explore/genres_ranking_page.dart';
import '../screens/explore/schedule_page.dart';
import '../screens/library/library_page.dart';
import '../screens/notifications/notification_settings_page.dart';
import '../screens/notifications/notifications_page.dart';
import '../screens/shop/shop_page.dart';
import '../screens/wallet/purchased_page.dart';
import '../screens/wallet/wallet_history_page.dart';
import '../screens/profile/active_devices_page.dart';
import '../screens/profile/downloads_page.dart';
import '../screens/profile/profile_page.dart';
import '../screens/profile/legal_page.dart';
import '../screens/profile/settings_page.dart';
import '../screens/explore/series_detail_page.dart';
import '../screens/reader/comic_reader_page.dart';
import '../screens/review/preview_chapter_page.dart';
import 'read_guard.dart';
import 'scaffold_with_nav_bar.dart';

final GlobalKey<NavigatorState> _rootNavigatorKey = GlobalKey<NavigatorState>();
final GlobalKey<NavigatorState> _storiesNavigatorKey = GlobalKey<NavigatorState>();
final GlobalKey<NavigatorState> _libraryNavigatorKey = GlobalKey<NavigatorState>();
final GlobalKey<NavigatorState> _walletNavigatorKey = GlobalKey<NavigatorState>();
final GlobalKey<NavigatorState> _notificationsNavigatorKey = GlobalKey<NavigatorState>();
final GlobalKey<NavigatorState> _profileNavigatorKey = GlobalKey<NavigatorState>();

final appRouterConfigProvider = Provider<RouterConfig<RouteMatchList>>((ref) {
  final router = ref.watch(appRouterProvider);
  return RouterConfig(
    routeInformationProvider: router.routeInformationProvider,
    routeInformationParser: _ReaderRouteInformationParser(router.routeInformationParser),
    routerDelegate: router.routerDelegate,
    backButtonDispatcher: router.backButtonDispatcher,
  );
});

/// Let reader links reflect the visible chapter even when opened from the in-app stack.
class _ReaderRouteInformationParser extends RouteInformationParser<RouteMatchList> {
  const _ReaderRouteInformationParser(this.parser);

  final GoRouteInformationParser parser;

  @override
  Future<RouteMatchList> parseRouteInformationWithDependencies(
    RouteInformation routeInformation,
    BuildContext context,
  ) => parser.parseRouteInformationWithDependencies(routeInformation, context);

  @override
  RouteInformation? restoreRouteInformation(RouteMatchList configuration) {
    final information = parser.restoreRouteInformation(configuration);
    if (information == null) return null;

    for (final match in configuration.matches.reversed.whereType<ImperativeRouteMatch>()) {
      final uri = match.matches.uri;
      if (uri.pathSegments.length == 2 && uri.pathSegments.first == 'reader') {
        return RouteInformation(uri: uri, state: information.state);
      }
    }
    return information;
  }
}

final appRouterProvider = Provider<GoRouter>((ref) {
  late final GoRouter router;
  router = GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: webPreviewInitialLocation(Uri.base) ?? '/',
    redirect: (context, state) => legacyRouteRedirect(state.uri),
    routes: [
      // M14 — Đăng nhập / Đăng ký (không có thanh tab).
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: '/login',
        builder: (context, state) => LoginPage(redirect: safeLoginRedirect(state.uri.queryParameters['redirect'])),
      ),

      // 5 tab: Truyện / Thư viện / Ví / Thông báo / Hồ sơ.
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) => ScaffoldWithNavBar(navigationShell: navigationShell),
        branches: [
          // M1 — Truyện (trang chủ, gồm cả "Dành cho bạn").
          StatefulShellBranch(
            navigatorKey: _storiesNavigatorKey,
            routes: [GoRoute(path: '/', builder: (context, state) => const ExplorePage())],
          ),
          // M7 — Thư viện.
          StatefulShellBranch(
            navigatorKey: _libraryNavigatorKey,
            routes: [GoRoute(path: '/library', builder: (context, state) => const LibraryPage())],
          ),
          // M8 — Ví.
          StatefulShellBranch(
            navigatorKey: _walletNavigatorKey,
            routes: [GoRoute(path: '/wallet', builder: (context, state) => const ShopPage())],
          ),
          // M12 — Thông báo.
          StatefulShellBranch(
            navigatorKey: _notificationsNavigatorKey,
            routes: [GoRoute(path: '/notifications', builder: (context, state) => const NotificationsPage())],
          ),
          // M13 — Hồ sơ.
          StatefulShellBranch(
            navigatorKey: _profileNavigatorKey,
            routes: [GoRoute(path: '/profile', builder: (context, state) => const ProfilePage())],
          ),
        ],
      ),

      // M3 — Tìm kiếm (push từ icon kính lúp).
      GoRoute(parentNavigatorKey: _rootNavigatorKey, path: '/search', builder: (context, state) => const SearchPage()),

      // M2 — Thể loại / Xếp hạng.
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: '/genres',
        builder: (context, state) => GenresRankingPage(initialGenre: state.uri.queryParameters['genre']),
      ),
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: '/ranking',
        builder: (context, state) => GenresRankingPage(
          initialMode: GenresRankingMode.ranking,
          initialPeriod: RankingPeriod.values.firstWhere(
            (p) => p.apiValue == state.uri.queryParameters['period'],
            orElse: () => RankingPeriod.day,
          ),
        ),
      ),

      // M17 — Lịch ra tập.
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: '/schedule',
        builder: (context, state) => const SchedulePage(),
      ),

      // M4 — Chi tiết truyện.
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: '/series/:id',
        builder: (context, state) {
          final seriesId = state.pathParameters['id'] ?? '';
          // Khóa theo id: đổi /series/a → /series/b (deep link, URL web) phải dựng lại trang, không giữ state truyện cũ.
          return SeriesDetailPage(key: ValueKey(seriesId), seriesId: seriesId);
        },
      ),

      // M5 — Trình đọc: /reader/:id?chapterId=...&lang=...
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: '/reader/:id',
        builder: (context, state) {
          final seriesId = state.pathParameters['id'] ?? '';
          final chapterId = state.uri.queryParameters['chapterId'];
          final language = state.uri.queryParameters['lang'];
          return ComicReaderPage(
            key: ValueKey((seriesId, chapterId, language)),
            seriesId: seriesId,
            chapterId: chapterId,
            language: language,
          );
        },
      ),

      // M10 — Lịch sử nạp; M11 — Truyện đã mua.
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: '/wallet/history',
        builder: (context, state) => const WalletHistoryPage(),
      ),
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: '/wallet/purchased',
        builder: (context, state) => const PurchasedPage(),
      ),

      // M18 — Cài đặt thông báo.
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: '/notifications/settings',
        builder: (context, state) => const NotificationSettingsPage(),
      ),

      // Cài đặt chi tiết (dần gộp vào M13 Hồ sơ).
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: '/settings',
        builder: (context, state) => const SettingsPage(),
      ),
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: '/settings/devices',
        builder: (context, state) => const ActiveDevicesPage(),
      ),

      // Truyện đã tải (offline).
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: '/downloads',
        builder: (context, state) => const DownloadsPage(),
      ),

      // Văn bản: terms | privacy | copyright | faq.
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: '/legal/:id',
        builder: (context, state) => LegalPage(docId: state.pathParameters['id'] ?? ''),
      ),

      // F-22: Xem thử chương cho người duyệt bên ngoài — không cần đăng nhập.
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: '/review/invite/:token',
        builder: (context, state) => PreviewChapterPage(
          key: ValueKey('preview-${state.pathParameters['token']}'),
          token: state.pathParameters['token'] ?? '',
        ),
      ),

      // Bản debug: gallery component redesign để so với mockup.
      if (kDebugMode)
        GoRoute(
          parentNavigatorKey: _rootNavigatorKey,
          path: '/debug/components',
          builder: (context, state) => const PfGalleryPage(),
        ),
    ],
  );

  AuthService.onSessionExpiredRedirect = () {
    final config = router.routerDelegate.currentConfiguration;
    String? currentRaw;
    if (config.isNotEmpty) {
      final last = config.last;
      if (last is ImperativeRouteMatch) {
        currentRaw = last.matches.uri.toString();
      } else {
        currentRaw = config.uri.toString();
      }
    }
    if (currentRaw != null && (currentRaw == '/login' || currentRaw.startsWith('/login?'))) {
      return;
    }
    final target = safeLoginRedirect(currentRaw);
    router.go(target != null ? loginPathFor(target) : '/login');
  };
  ref.onDispose(() {
    AuthService.onSessionExpiredRedirect = null;
  });

  return router;
});

/// Đường dẫn của bản giao diện cũ → đường dẫn mới (link đã lưu, thông báo cũ, deep link).
/// Trả `null` khi không cần đổi.
String? legacyRouteRedirect(Uri uri) {
  final target = switch (uri.path) {
    '/for-you' => '/',
    '/shop' => '/wallet',
    '/activity' => '/notifications',
    _ => null,
  };
  if (target == null) return null;
  return uri.hasQuery ? '$target?${uri.query}' : target;
}

/// Flutter web dùng hash URL (`/#/...`). Link mời người duyệt của web lại có dạng đường dẫn thật
/// `/review/invite/<token>`: khi trang web được mở thẳng bằng đường dẫn đó (không có `#/...`)
/// thì lấy nó làm vị trí đầu tiên của router.
String? webPreviewInitialLocation(Uri base) {
  if (!kIsWeb) return null;
  if (base.fragment.startsWith('/')) return null; // đã có hash route → GoRouter tự đọc
  final match = RegExp(r'^/review/invite/([^/]+)/?$').firstMatch(base.path);
  return match == null ? null : '/review/invite/${match.group(1)}';
}

/// Router dự phòng tương thích ngược nếu được gọi tĩnh
final GoRouter appRouter = GoRouter(
  navigatorKey: _rootNavigatorKey,
  initialLocation: '/login',
  routes: [
    GoRoute(path: '/login', builder: (context, state) => const LoginPage()),
    GoRoute(path: '/', builder: (context, state) => const ExplorePage()),
  ],
);
