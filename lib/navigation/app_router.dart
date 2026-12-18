import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../design/pf_gallery_page.dart';
import '../providers/api_providers.dart';
import '../screens/auth/login_page.dart';
import '../screens/explore/browse_page.dart';
import '../screens/explore/explore_page.dart';
import '../screens/explore/search_page.dart';
import '../screens/foryou/for_you_page.dart';
import '../screens/shop/shop_page.dart';
import '../screens/profile/active_devices_page.dart';
import '../screens/profile/activity_page.dart';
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
final GlobalKey<NavigatorState> _exploreNavigatorKey = GlobalKey<NavigatorState>();
final GlobalKey<NavigatorState> _shopNavigatorKey = GlobalKey<NavigatorState>();
final GlobalKey<NavigatorState> _forYouNavigatorKey = GlobalKey<NavigatorState>();
final GlobalKey<NavigatorState> _searchNavigatorKey = GlobalKey<NavigatorState>();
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
    routes: [
      // Màn hình Đăng nhập độc lập (Không có Bottom Navigation Bar)
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: '/login',
        builder: (context, state) => LoginPage(redirect: safeLoginRedirect(state.uri.queryParameters['redirect'])),
      ),

      // Bottom Navigation Stateful Shell Route
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return ScaffoldWithNavBar(navigationShell: navigationShell);
        },
        branches: [
          // Tab 1: Trang chủ
          StatefulShellBranch(
            navigatorKey: _exploreNavigatorKey,
            routes: [GoRoute(path: '/', builder: (context, state) => const ExplorePage())],
          ),

          // Tab 2: Dành cho bạn
          StatefulShellBranch(
            navigatorKey: _forYouNavigatorKey,
            routes: [GoRoute(path: '/for-you', builder: (context, state) => const ForYouPage())],
          ),

          // Tab 3: Tìm kiếm
          StatefulShellBranch(
            navigatorKey: _searchNavigatorKey,
            routes: [GoRoute(path: '/search', builder: (context, state) => const SearchPage())],
          ),

          // Tab 4: Cửa hàng (Nạp Ví).
          StatefulShellBranch(
            navigatorKey: _shopNavigatorKey,
            routes: [
              GoRoute(
                path: '/shop',
                builder: (context, state) => const ShopPage(),
              ),
            ],
          ),

          // Tab 5: Cá nhân
          StatefulShellBranch(
            navigatorKey: _profileNavigatorKey,
            routes: [GoRoute(path: '/profile', builder: (context, state) => const ProfilePage())],
          ),
        ],
      ),

      // Thông báo / Hoạt động — mở từ màn Cá nhân.
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: '/activity',
        builder: (context, state) => const ActivityPage(),
      ),

      // Truyện đã tải (offline) — mở từ Cài đặt.
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: '/downloads',
        builder: (context, state) => const DownloadsPage(),
      ),

      // Cài đặt — mở từ bánh răng ở tab Cá nhân.
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: '/settings',
        builder: (context, state) => const SettingsPage(),
      ),

      // Quản lý thiết bị đang đăng nhập (giới hạn tối đa 3 thiết bị).
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: '/settings/devices',
        builder: (context, state) => const ActiveDevicesPage(),
      ),

      // Văn bản: terms | privacy | copyright | faq.
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: '/legal/:id',
        builder: (context, state) => LegalPage(docId: state.pathParameters['id'] ?? ''),
      ),

      // Bản debug: gallery component redesign để so với mockup.
      if (kDebugMode)
        GoRoute(
          parentNavigatorKey: _rootNavigatorKey,
          path: '/debug/components',
          builder: (context, state) => const PfGalleryPage(),
        ),

      // Tất cả thể loại (lưới 2 cột) — mở từ khối Thể loại ở Trang chủ.
      GoRoute(parentNavigatorKey: _rootNavigatorKey, path: '/genres', builder: (context, state) => const BrowsePage()),

      // Pushable Sub-routes on Root Navigator:
      // 1. Series Detail Page: /series/:id
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: '/series/:id',
        builder: (context, state) {
          final seriesId = state.pathParameters['id'] ?? '';
          return SeriesDetailPage(seriesId: seriesId);
        },
      ),

      // F-22: Xem thử chương cho người duyệt bên ngoài (link mời từ Producer > Preview links).
      // Ngoài bottom nav, KHÔNG cần đăng nhập — redirect phía trên chỉ chặn `/reader/...`.
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: '/review/invite/:token',
        builder: (context, state) => PreviewChapterPage(
          key: ValueKey('preview-${state.pathParameters['token']}'),
          token: state.pathParameters['token'] ?? '',
        ),
      ),

      // 2. Comic Reader Page: /reader/:id?chapterId=...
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
