import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:panelforge/models/comic_model.dart';
import 'package:panelforge/providers/api_providers.dart';
import 'package:panelforge/providers/catalog_providers.dart';
import 'package:panelforge/providers/notification_providers.dart';
import 'package:panelforge/models/api_dtos.dart';
import 'package:panelforge/models/notification_model.dart';
import 'package:panelforge/models/wallet_models.dart';
import 'package:panelforge/screens/notifications/notification_settings_page.dart';
import 'package:panelforge/screens/notifications/notifications_page.dart';
import 'package:panelforge/services/push_permission_service.dart';
import 'package:panelforge/widgets/vietqr_payment_panel.dart';
import 'package:panelforge/services/api_client.dart';
import 'package:panelforge/services/monetization_service.dart';
import 'package:panelforge/services/notification_service.dart';
import 'package:panelforge/services/preferences_service.dart';

/// Backend giả theo hợp đồng `NotificationsController` (.NET).
class _FakeNotificationsBackend {
  final List<Map<String, dynamic>> items = [
    {
      'id': 'n1',
      'type': 'ChapterPublished',
      'title': 'Chương 3 đã phát hành',
      'message': 'Mặc Kiếm Lục: chương 3 đã lên kệ.',
      'assignmentId': null,
      'chapterId': 'c3',
      'readAt': null,
      'createdAt': '2026-11-20T08:00:00Z',
    },
    {
      'id': 'n2',
      'type': 'AssignmentApproved',
      'title': 'Việc đã được duyệt',
      'message': '',
      'assignmentId': 'a1',
      'chapterId': null,
      'readAt': '2026-11-19T08:00:00Z',
      'createdAt': '2026-11-19T07:00:00Z',
    },
  ];
  final List<String> calls = [];
  bool failMarkRead = false;

  /// Tùy chọn trên máy chủ (TASK-43); null = máy chủ cũ (404).
  Map<String, dynamic>? serverPrefs;
  Map<String, dynamic>? lastPutPrefs;

  Dio createDio() {
    final dio = Dio();
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          calls.add('${options.method} ${options.path}');
          Response<dynamic> ok(dynamic data) => Response(requestOptions: options, statusCode: 200, data: data);
          final path = options.path;
          if (options.method == 'GET' && path == '/api/notifications') {
            return handler.resolve(
              ok({
                'items': items,
                'totalCount': items.length,
                'unreadCount': items.where((n) => n['readAt'] == null).length,
                'pageIndex': 1,
                'pageSize': 30,
              }),
            );
          }
          if (path == '/api/users/me/notification-preferences') {
            if (serverPrefs == null) {
              return handler.reject(
                DioException(
                  requestOptions: options,
                  type: DioExceptionType.badResponse,
                  response: Response(requestOptions: options, statusCode: 404),
                ),
              );
            }
            if (options.method == 'PUT') {
              lastPutPrefs = Map<String, dynamic>.from(options.data as Map);
              serverPrefs = lastPutPrefs;
            }
            return handler.resolve(ok(serverPrefs));
          }
          if (path.endsWith('/read') || path.endsWith('/read-all')) {
            if (failMarkRead) {
              return handler.reject(
                DioException(
                  requestOptions: options,
                  type: DioExceptionType.badResponse,
                  response: Response(requestOptions: options, statusCode: 500, data: {'message': 'Lỗi'}),
                ),
              );
            }
            for (final n in items) {
              if (path.endsWith('/read-all') || path.contains('/${n['id']}/')) {
                n['readAt'] ??= '2026-11-20T09:00:00Z';
              }
            }
            return handler.resolve(ok({'marked': 1}));
          }
          return handler.reject(DioException(requestOptions: options, message: 'unexpected $path'));
        },
      ),
    );
    return dio;
  }
}

class _Wallet extends MonetizationService {
  _Wallet([this.orders = const []]);
  final List<WalletOrder> orders;

  @override
  Future<UserWalletDto> getMyWallet() async => const UserWalletDto(balanceVnd: 0);

  @override
  Future<List<WalletOrder>> getMyOrders() async => orders;

  @override
  Future<TransactionStatusDto> getTransactionStatus(String orderCode) async =>
      TransactionStatusDto(orderCode: orderCode, status: 'Pending', isCompleted: false, amountVnd: 100000);
}

class _Permission extends PushPermissionService {
  const _Permission(this.enabled);
  final bool? enabled;

  @override
  Future<bool?> areNotificationsEnabled() async => enabled;
}

const _reader = AuthState(
  role: MobileAuthRole.reader,
  user: AuthUser(id: 'u1', email: 'reader@example.com', fullName: 'Reader', isActive: true),
);

void main() {
  followUpdateTests();
  group('TASK-43 reader notifications', readerNotificationTests);

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await PreferencesService.init();
  });

  ProviderContainer makeContainer(
    _FakeNotificationsBackend backend, {
    List<WalletOrder> orders = const [],
    List<SeriesItem> catalog = const [],
    bool? permission,
  }) => ProviderContainer(
    overrides: [
      notificationServiceProvider.overrideWithValue(NotificationService(ApiClient(customDio: backend.createDio()))),
      catalogSeriesProvider.overrideWith((ref) async => catalog),
      monetizationServiceProvider.overrideWithValue(_Wallet(orders)),
      pushPermissionServiceProvider.overrideWithValue(_Permission(permission)),
    ],
  );

  Widget app(ProviderContainer container) => UncontrolledProviderScope(
    container: container,
    child: MaterialApp.router(
      routerConfig: GoRouter(
        routes: [
          GoRoute(path: '/', builder: (_, _) => const NotificationsPage()),
          GoRoute(
            path: '/series/:id',
            builder: (_, _) => const Scaffold(body: Text('Series page')),
          ),
          GoRoute(
            path: '/wallet/history',
            builder: (_, _) => const Scaffold(body: Text('History page')),
          ),
          GoRoute(path: '/notifications/settings', builder: (_, _) => const NotificationSettingsPage()),
        ],
      ),
    ),
  );

  test('guests get no notifications and no API call', () async {
    final backend = _FakeNotificationsBackend();
    final container = makeContainer(backend);
    addTearDown(container.dispose);

    final page = await container.read(notificationsProvider.future);
    expect(page.items, isEmpty);
    expect(container.read(unreadNotificationCountProvider), 0);
    expect(backend.calls, isEmpty);
  });

  test('signed-in reader loads notifications and the unread count', () async {
    final backend = _FakeNotificationsBackend();
    final container = makeContainer(backend);
    addTearDown(container.dispose);
    container.read(authStateProvider.notifier).updateState(_reader);

    final page = await container.read(notificationsProvider.future);
    expect(page.items.map((n) => n.id), ['n1', 'n2']);
    expect(page.items.first.type, 'ChapterPublished');
    expect(page.items.first.isRead, isFalse);
    expect(page.items.last.isRead, isTrue);
    expect(container.read(unreadNotificationCountProvider), 1);
  });

  test('mark read failure restores the previous state', () async {
    final backend = _FakeNotificationsBackend()..failMarkRead = true;
    final container = makeContainer(backend);
    addTearDown(container.dispose);
    container.read(authStateProvider.notifier).updateState(_reader);
    await container.read(notificationsProvider.future);

    await expectLater(container.read(notificationsProvider.notifier).markRead('n1'), throwsA(isA<ApiException>()));
    expect(container.read(unreadNotificationCountProvider), 1);
  });

  testWidgets('M12 lists server notifications; tapping one marks it read', (tester) async {
    final backend = _FakeNotificationsBackend();
    final container = makeContainer(backend);
    addTearDown(container.dispose);
    container.read(authStateProvider.notifier).updateState(_reader);

    await tester.pumpWidget(app(container));
    await tester.pumpAndSettle();

    expect(find.text('Chương 3 đã phát hành — Mặc Kiếm Lục: chương 3 đã lên kệ.'), findsOneWidget);
    expect(find.text('Việc đã được duyệt'), findsOneWidget);
    expect(find.byKey(const ValueKey('notice-unread-server-n1')), findsOneWidget);
    expect(container.read(bellBadgeCountProvider), 1);

    await tester.tap(find.byKey(const ValueKey('notice-server-n1')));
    await tester.pumpAndSettle();

    expect(backend.calls, contains('POST /api/notifications/n1/read'));
    expect(find.byKey(const ValueKey('notice-unread-server-n1')), findsNothing);
    expect(container.read(unreadNotificationCountProvider), 0);
    expect(container.read(bellBadgeCountProvider), 0);
  });

  testWidgets('Đọc hết clears every unread dot', (tester) async {
    final backend = _FakeNotificationsBackend();
    backend.items.last['readAt'] = null;
    final container = makeContainer(backend);
    addTearDown(container.dispose);
    container.read(authStateProvider.notifier).updateState(_reader);

    await tester.pumpWidget(app(container));
    await tester.pumpAndSettle();
    expect(container.read(unreadNotificationCountProvider), 2);

    await tester.tap(find.byKey(const ValueKey('notices-read-all')));
    await tester.pumpAndSettle();

    expect(backend.calls, contains('POST /api/notifications/read-all'));
    expect(find.byKey(const ValueKey('notice-unread-server-n1')), findsNothing);
    expect(find.byKey(const ValueKey('notice-unread-server-n2')), findsNothing);
  });

  testWidgets('guests see a sign-in hint instead of notifications', (tester) async {
    final backend = _FakeNotificationsBackend();
    final container = makeContainer(backend);
    addTearDown(container.dispose);

    await tester.pumpWidget(app(container));
    await tester.pumpAndSettle();

    expect(find.text('Đăng nhập để nhận thông báo Ví và hệ thống.'), findsOneWidget);
    expect(backend.calls, isEmpty);
  });

  final now = DateTime.now();
  final orders = [
    WalletOrder(
      orderCode: 'PF-2612-8F3K',
      amountVnd: 100000,
      status: WalletOrderStatus.pending,
      channel: 'VietQR',
      createdAt: now.subtract(const Duration(hours: 1)).toUtc(),
      expiresAt: now.add(const Duration(minutes: 10)).toUtc(),
      qrCodeUrl: 'https://img.vietqr.io/image/970422-0123456789-compact2.png',
      transferContent: 'PF-2612-8F3K',
    ),
    WalletOrder(
      orderCode: 'RF-1',
      amountVnd: 20000,
      status: WalletOrderStatus.approved,
      channel: 'Admin',
      isRefund: true,
      rejectionReason: 'chuyển khoản trùng đơn',
      createdAt: now.subtract(const Duration(days: 1)).toUtc(),
    ),
  ];

  Future<ProviderContainer> feedContainer(WidgetTester tester) async {
    await PreferencesService.toggleFollow('s1');
    await PreferencesService.setFollowSeenAt('s1', now.subtract(const Duration(days: 2)));
    final backend = _FakeNotificationsBackend()..items.removeLast();
    backend.items.first['createdAt'] = now.subtract(const Duration(days: 3)).toUtc().toIso8601String();
    final container = makeContainer(
      backend,
      orders: orders,
      catalog: [_followed('s1', now.subtract(const Duration(minutes: 12)))],
    );
    addTearDown(container.dispose);
    container.read(authStateProvider.notifier).updateState(_reader);
    await tester.pumpWidget(app(container));
    await tester.pumpAndSettle();
    return container;
  }

  testWidgets('M12 merges new episodes, wallet orders and system notices with counts and day groups', (tester) async {
    final container = await feedContainer(tester);

    expect(find.text('Series s1 vừa ra tập mới.'), findsOneWidget);
    expect(find.text('Đơn nạp PF-2612-8F3K (100.000đ) đang chờ thanh toán.'), findsOneWidget);
    expect(find.text('Admin đã hoàn 20.000đ vào Ví · lý do: chuyển khoản trùng đơn.'), findsOneWidget);
    expect(find.text('HÔM NAY'), findsOneWidget);
    expect(find.text('HÔM QUA'), findsOneWidget);
    expect(find.text('12 phút trước'), findsOneWidget);
    expect(container.read(bellBadgeCountProvider), 4);

    await tester.tap(find.textContaining('Giao dịch'));
    await tester.pumpAndSettle();
    expect(find.text('Series s1 vừa ra tập mới.'), findsNothing);
    expect(find.textContaining('PF-2612-8F3K'), findsOneWidget);

    // Đọc một mục Ví → Chỉ chưa đọc ẩn mục đó.
    await tester.tap(find.byKey(const ValueKey('notice-wallet-RF-1:approved')));
    await tester.pumpAndSettle();
    expect(find.text('History page'), findsOneWidget);
    GoRouter.of(tester.element(find.text('History page'))).pop();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('notices-unread-only')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Admin đã hoàn'), findsNothing);
    expect(PreferencesService.getSeenWalletNotices(), contains('RF-1:approved'));
  });

  testWidgets('tapping a pending top-up notice reopens the VietQR sheet', (tester) async {
    await feedContainer(tester);
    await tester.tap(find.byKey(const ValueKey('notice-wallet-PF-2612-8F3K:pending')));
    await tester.pumpAndSettle();
    expect(find.byType(VietQrPaymentPanel), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('tapping a new episode notice opens the series and clears it', (tester) async {
    final container = await feedContainer(tester);
    await tester.tap(find.text('Series s1 vừa ra tập mới.'));
    await tester.pumpAndSettle();
    expect(find.text('Series page'), findsOneWidget);
    expect(container.read(followUpdatesProvider), isEmpty);
  });

  testWidgets('M18 toggles hide categories and mute single series (Nhắc tôi = theo dõi)', (tester) async {
    final container = await feedContainer(tester);
    await tester.tap(find.byKey(const ValueKey('notices-settings')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('push-permission-off')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('pref-wallet')));
    await tester.pumpAndSettle();
    expect(container.read(noticeFeedProvider).where((n) => n.category == NoticeCategory.transaction), isEmpty);

    await tester.scrollUntilVisible(find.byKey(const ValueKey('pref-series-s1')), 200);
    await tester.pumpAndSettle();
    final mute = find.widgetWithIcon(IconButton, Icons.notifications_active_rounded);
    await tester.ensureVisible(mute);
    await tester.pumpAndSettle();
    await tester.tap(mute);
    await tester.pumpAndSettle();
    expect(container.read(followUpdatesProvider), isEmpty);
    expect(container.read(noticeFeedProvider).where((n) => n.category == NoticeCategory.newEpisode), isEmpty);

    await tester.ensureVisible(find.byKey(const ValueKey('pref-quiet')));
    await tester.tap(find.byKey(const ValueKey('pref-quiet')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('pref-quiet-start')), findsOneWidget);

    final saved = PreferencesService.getNotificationPrefs();
    expect(saved.walletTransactions, isFalse);
    expect(saved.mutedSeriesIds, {'s1'});
    expect(saved.quietHours, isTrue);
    expect(saved.isQuietAt(DateTime(2026, 1, 1, 23)), isTrue);
    expect(saved.isQuietAt(DateTime(2026, 1, 1, 12)), isFalse);
  });

  testWidgets('M18 warns when the OS blocks notifications', (tester) async {
    final container = makeContainer(_FakeNotificationsBackend(), permission: false);
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: NotificationSettingsPage()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Thông báo đẩy đang tắt trong cài đặt máy'), findsOneWidget);
    expect(find.text('Mở cài đặt'), findsOneWidget);
  });

  test('NotificationPrefs round-trips through JSON', () {
    const prefs = NotificationPrefs(system: false, quietHours: true, quietStartMinute: 60, mutedSeriesIds: {'x'});
    final back = NotificationPrefs.fromJson(prefs.toJson());
    expect(back.system, isFalse);
    expect(back.quietStartMinute, 60);
    expect(back.mutedSeriesIds, {'x'});
    expect(back.isQuietAt(DateTime(2026, 1, 1, 3)), isTrue);
  });
}

void readerNotificationTests() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await PreferencesService.init();
  });

  ProviderContainer container(
    _FakeNotificationsBackend backend, {
    List<SeriesItem> catalog = const [],
    List<WalletOrder> orders = const [],
  }) {
    final c = ProviderContainer(
      overrides: [
        notificationServiceProvider.overrideWithValue(NotificationService(ApiClient(customDio: backend.createDio()))),
        catalogSeriesProvider.overrideWith((ref) async => catalog),
        monetizationServiceProvider.overrideWithValue(_Wallet(orders)),
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  test('server reader notifications land in Tập mới / Giao dịch and replace the derived items', () async {
    final now = DateTime.now();
    final backend = _FakeNotificationsBackend()
      ..items.clear()
      ..items.addAll([
        {
          'id': 'e1',
          'type': 'NewEpisode',
          'title': 'Series s1',
          'message': 'Tập 4 đã lên.',
          'seriesId': 's1',
          'chapterId': 'c4',
          'language': 'vi',
          'readAt': null,
          'createdAt': now.toUtc().toIso8601String(),
        },
        {
          'id': 'w1',
          'type': 'WalletTopupApproved',
          'title': 'Nạp Ví thành công',
          'message': 'Đã cộng 100.000đ vào Ví (đơn PF-1).',
          'orderCode': 'PF-1',
          'amountVnd': 100000,
          'readAt': null,
          'createdAt': now.toUtc().toIso8601String(),
        },
        {
          'id': 's1',
          'type': 'SystemAnnouncement',
          'title': 'Bảo trì',
          'message': '22:00 tối nay',
          'readAt': null,
          'createdAt': now.toUtc().toIso8601String(),
        },
      ]);
    await PreferencesService.toggleFollow('s1');
    final c = container(
      backend,
      catalog: [_followed('s1', now.subtract(const Duration(minutes: 5)))],
      orders: [
        WalletOrder(
          orderCode: 'PF-1',
          channel: 'VietQR',
          status: WalletOrderStatus.approved,
          amountVnd: 100000,
          createdAt: now,
        ),
      ],
    );
    c.read(authStateProvider.notifier).updateState(_reader);
    await c.read(notificationsProvider.future);
    await c.read(catalogSeriesProvider.future);
    await c.read(walletOrdersProvider.future);

    final feed = c.read(noticeFeedProvider);
    expect(feed.map((n) => n.id), unorderedEquals(['server-e1', 'server-w1', 'server-s1']));
    expect(feed.firstWhere((n) => n.id == 'server-e1').category, NoticeCategory.newEpisode);
    expect(feed.firstWhere((n) => n.id == 'server-w1').category, NoticeCategory.transaction);
    expect(feed.firstWhere((n) => n.id == 'server-w1').server!.orderCode, 'PF-1');
    expect(feed.firstWhere((n) => n.id == 'server-s1').category, NoticeCategory.system);

    await c.read(notificationPrefsProvider.notifier).setSeriesMuted('s1', true);
    expect(c.read(noticeFeedProvider).where((n) => n.category == NoticeCategory.newEpisode), isEmpty);
  });

  test('preferences are pulled from the server on sign-in and pushed on change', () async {
    final backend = _FakeNotificationsBackend()
      ..serverPrefs = {
        'newEpisodes': true,
        'walletTransactions': false,
        'system': true,
        'quietHours': {'start': '23:00', 'end': '06:30'},
        'mutedSeriesIds': ['x'],
        'timeZone': 'Asia/Ho_Chi_Minh',
      };
    final c = container(backend);
    c.read(authStateProvider.notifier).updateState(_reader);
    c.read(notificationPrefsProvider); // build() tự tải tùy chọn máy chủ khi đã đăng nhập
    for (var i = 0; i < 50 && c.read(notificationPrefsProvider).walletTransactions; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }

    final pulled = c.read(notificationPrefsProvider);
    expect(pulled.walletTransactions, isFalse);
    expect(pulled.quietHours, isTrue);
    expect(pulled.quietStartMinute, 23 * 60);
    expect(pulled.quietEndMinute, 6 * 60 + 30);
    expect(pulled.mutedSeriesIds, {'x'});
    expect(PreferencesService.getNotificationPrefs().walletTransactions, isFalse);

    await c.read(notificationPrefsProvider.notifier).update((p) => p.copyWith(quietHours: false, system: false));
    expect(backend.lastPutPrefs!['system'], isFalse);
    expect(backend.lastPutPrefs!['quietHours'], isNull);
    expect(backend.lastPutPrefs!['mutedSeriesIds'], ['x']);
    expect(backend.lastPutPrefs!['timeZone'], isNotEmpty);
  });

  test('older servers without the preferences API keep the local copy', () async {
    final backend = _FakeNotificationsBackend();
    final c = container(backend);
    c.read(authStateProvider.notifier).updateState(_reader);
    await c.read(notificationPrefsProvider.notifier).update((p) => p.copyWith(system: false));
    expect(c.read(notificationPrefsProvider).system, isFalse);
    expect(PreferencesService.getNotificationPrefs().system, isFalse);
  });

  test('deviceTimeZone maps whole-hour offsets to IANA names', () {
    expect(NotificationService.deviceTimeZone(DateTime.now()), isNotEmpty);
  });
}

SeriesItem _followed(String id, DateTime? latest) => SeriesItem(
  id: id,
  title: 'Series $id',
  author: 'Studio',
  artist: 'Studio',
  format: ComicFormat.manga,
  coverGradientStart: '',
  coverGradientEnd: '',
  synopsisQuote: '',
  fullSynopsis: '',
  views: 0,
  readProgressChapter: 0,
  totalChapters: 3,
  genres: const [],
  chapters: const [],
  editorialNote: '',
  latestPublishedAt: latest,
);

void followUpdateTests() {
  group('followed series updates', () {
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await PreferencesService.init();
    });

    ProviderContainer containerWith(List<SeriesItem> catalog) =>
        ProviderContainer(overrides: [catalogSeriesProvider.overrideWith((ref) async => catalog)]);

    test('only chapters published after following count, and opening clears them', () async {
      final now = DateTime.now();
      await PreferencesService.toggleFollow('a');
      await PreferencesService.toggleFollow('b');
      await PreferencesService.setFollowSeenAt('a', now.subtract(const Duration(days: 2)));
      await PreferencesService.setFollowSeenAt('b', now.subtract(const Duration(days: 2)));

      final container = containerWith([
        _followed('a', now.subtract(const Duration(days: 1))), // mới sau mốc đã xem
        _followed('b', now.subtract(const Duration(days: 3))), // cũ hơn mốc
        _followed('c', now), // không theo dõi
      ]);
      addTearDown(container.dispose);
      await container.read(catalogSeriesProvider.future);

      expect(container.read(followUpdatesProvider).map((s) => s.id), ['a']);
      expect(container.read(bellBadgeCountProvider), 1);

      await container.read(followUpdatesProvider.notifier).markSeen('a');
      expect(container.read(followUpdatesProvider), isEmpty);
      expect(container.read(bellBadgeCountProvider), 0);
    });

    test('follows from before the feature get a baseline instead of a flood of alerts', () async {
      SharedPreferences.setMockInitialValues({
        'panelforge_follows': ['a'],
      });
      await PreferencesService.init();
      final container = containerWith([_followed('a', DateTime.now().subtract(const Duration(hours: 1)))]);
      addTearDown(container.dispose);
      await container.read(catalogSeriesProvider.future);

      expect(container.read(followUpdatesProvider), isEmpty);
      expect(PreferencesService.getFollowSeenAt().containsKey('a'), isTrue);
    });
  });
}
