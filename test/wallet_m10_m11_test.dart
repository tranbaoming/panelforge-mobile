import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:panelforge/models/api_dtos.dart';
import 'package:panelforge/models/wallet_models.dart';
import 'package:panelforge/providers/api_providers.dart'
    show AuthNotifier, AuthState, AuthUser, MobileAuthRole, authStateProvider;
import 'package:panelforge/screens/wallet/purchased_page.dart';
import 'package:panelforge/screens/wallet/wallet_history_page.dart';
import 'package:panelforge/services/api_client.dart';
import 'package:panelforge/services/monetization_service.dart';
import 'package:panelforge/services/preferences_service.dart';
import 'package:panelforge/widgets/vietqr_payment_panel.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _ReaderAuth extends AuthNotifier {
  @override
  AuthState build() => const AuthState(
    role: MobileAuthRole.reader,
    user: AuthUser(id: 'u1', email: 'reader@example.com', fullName: 'Reader', isActive: true),
  );
}

const _qr = 'https://img.vietqr.io/image/970422-0123456789-compact2.png?addInfo=PF-1';

final _orders = [
  WalletOrder(
    orderCode: 'PF-1',
    amountVnd: 100000,
    status: WalletOrderStatus.pending,
    channel: 'VietQR',
    createdAt: DateTime.utc(2026, 12, 17, 1, 2),
    expiresAt: DateTime.now().toUtc().add(const Duration(minutes: 10)),
    qrCodeUrl: _qr,
    accountNumber: '0123456789',
    transferContent: 'PF-1',
  ),
  WalletOrder(
    orderCode: 'PF-2',
    amountVnd: 100000,
    status: WalletOrderStatus.approved,
    channel: 'VietQR',
    createdAt: DateTime.utc(2026, 12, 12, 12),
  ),
  WalletOrder(
    orderCode: 'GP-3',
    amountVnd: 200000,
    status: WalletOrderStatus.approved,
    channel: 'GooglePlay',
    createdAt: DateTime.utc(2026, 12, 5, 14),
  ),
  WalletOrder(
    orderCode: 'PF-4',
    amountVnd: 60000,
    status: WalletOrderStatus.rejected,
    channel: 'VietQR',
    createdAt: DateTime.utc(2026, 12, 10),
    rejectionReason: 'Sai nội dung',
  ),
  WalletOrder(
    orderCode: 'RF-5',
    amountVnd: 20000,
    status: WalletOrderStatus.approved,
    channel: 'Admin',
    isRefund: true,
    createdAt: DateTime.utc(2026, 12, 4),
  ),
  WalletOrder(
    orderCode: 'PF-6',
    amountVnd: 20000,
    status: WalletOrderStatus.expired,
    channel: 'VietQR',
    createdAt: DateTime.utc(2025, 11, 28),
  ),
];

final _purchases = [
  PurchasedEpisode(
    seriesId: 's1',
    seriesTitle: 'Tiệm Sửa Ký Ức',
    chapterId: 'c36',
    chapterNumber: 36,
    chapterTitle: 'Chiếc chìa khóa',
    language: 'vi',
    pricePaidVnd: 5000,
    unlockedAt: DateTime.utc(2026, 12, 16),
  ),
  PurchasedEpisode(
    seriesId: 's1',
    seriesTitle: 'Tiệm Sửa Ký Ức',
    chapterId: 'c35',
    chapterNumber: 35,
    language: 'en',
    pricePaidVnd: 6000,
    unlockedAt: DateTime.utc(2026, 12, 9),
  ),
  PurchasedEpisode(
    seriesId: 's2',
    seriesTitle: 'Rừng Đêm',
    chapterId: 'r2',
    chapterNumber: 2,
    language: 'vi',
    pricePaidVnd: 4000,
    unlockedAt: DateTime.utc(2026, 12, 1),
  ),
];

class _Api extends MonetizationService {
  _Api({this.missing = false});
  final bool missing;

  @override
  Future<UserWalletDto> getMyWallet() async => const UserWalletDto(balanceVnd: 450000);

  @override
  Future<List<WalletOrder>> getMyOrders() async {
    if (missing) throw ApiException('Not found', statusCode: 404);
    return _orders;
  }

  @override
  Future<List<PurchasedEpisode>> getMyPurchases() async => _purchases;

  @override
  Future<TransactionStatusDto> getTransactionStatus(String orderCode) async =>
      TransactionStatusDto(orderCode: orderCode, status: 'Pending', isCompleted: false, amountVnd: 100000);
}

Widget _host(Widget page, MonetizationService api, {List<String>? pushed, ThemeData? theme}) {
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => page),
      GoRoute(
        path: '/reader/:id',
        builder: (_, state) {
          pushed?.add(state.uri.toString());
          return const Scaffold(body: Text('Reader'));
        },
      ),
      GoRoute(
        path: '/series/:id',
        builder: (_, _) => const Scaffold(body: Text('Series')),
      ),
    ],
  );
  return ProviderScope(
    overrides: [authStateProvider.overrideWith(_ReaderAuth.new), monetizationServiceProvider.overrideWithValue(api)],
    child: MaterialApp.router(theme: theme, routerConfig: router),
  );
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await PreferencesService.init();
  });

  group('M10 Lịch sử nạp', () {
    testWidgets('summarises the year, counts every status and filters', (tester) async {
      await tester.pumpWidget(_host(WalletHistoryPage(now: DateTime(2026, 12, 18)), _Api()));
      await tester.pumpAndSettle();

      // Thành công trong 2026: 100.000 + 200.000 + 20.000 (hoàn tiền).
      expect(find.text('Tổng đã nạp 2026'), findsOneWidget);
      expect(find.text('320.000đ'), findsOneWidget);
      expect(find.byKey(const ValueKey('order-PF-6')), findsOneWidget);
      expect(find.text('Admin hoàn tiền'), findsOneWidget);
      expect(find.text('Sai nội dung'), findsOneWidget);

      await tester.tap(find.textContaining('Bị từ chối').first);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('order-PF-4')), findsOneWidget);
      expect(find.byKey(const ValueKey('order-PF-2')), findsNothing);
    });

    testWidgets('tapping a pending order reopens the M9 payment sheet', (tester) async {
      await tester.pumpWidget(_host(WalletHistoryPage(now: DateTime(2026, 12, 18)), _Api()));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('order-PF-1')));
      await tester.pumpAndSettle();
      expect(find.byType(VietQrPaymentPanel), findsOneWidget);
      expect(find.text('Quét mã để nạp 100.000đ'), findsOneWidget);
      expect(find.textContaining('Đang chờ thanh toán · còn'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('an older server without the orders API shows a clear notice', (tester) async {
      await tester.pumpWidget(_host(const WalletHistoryPage(), _Api(missing: true)));
      await tester.pumpAndSettle();
      expect(find.text('Máy chủ chưa hỗ trợ lịch sử nạp'), findsOneWidget);
    });
  });

  group('M11 Truyện đã mua', () {
    test('filters by language and accent-insensitive query, groups by series', () {
      expect(filterPurchases(_purchases, language: 'en').map((p) => p.chapterId), ['c35']);
      expect(filterPurchases(_purchases, query: 'rung dem').map((p) => p.chapterId), ['r2']);
      final groups = groupPurchasesBySeries(_purchases);
      expect(groups.map((g) => g.$1), ['s1', 's2']);
      expect(groups.first.$3.map((p) => p.chapterNumber), [36, 35]);
    });

    testWidgets('shows stats, filters and opens the right episode edition', (tester) async {
      final pushed = <String>[];
      await tester.pumpWidget(_host(const PurchasedPage(), _Api(), pushed: pushed));
      await tester.pumpAndSettle();

      expect(find.text('3'), findsOneWidget); // tập
      expect(find.text('2'), findsOneWidget); // bộ
      expect(find.text('15.000đ'), findsOneWidget);
      expect(find.text('Tập 36 · VI'), findsOneWidget);

      await tester.tap(find.text('EN'));
      await tester.pumpAndSettle();
      expect(find.text('Tập 36 · VI'), findsNothing);
      expect(find.text('Tập 35 · EN'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('purchased-read-c35-en')));
      await tester.pumpAndSettle();
      expect(pushed.single, '/reader/s1?chapterId=c35&lang=en');
    });
  });
}

/// Host cho ảnh chụp cục bộ (test/_shots).
Widget m10m11ShotHost(Widget page, {ThemeData? theme}) => _host(page, _Api(), theme: theme);
