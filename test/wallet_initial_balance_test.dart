import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:panelforge/models/api_dtos.dart';
import 'package:panelforge/models/comic_model.dart';
import 'package:panelforge/providers/api_providers.dart'
    show AuthNotifier, AuthState, AuthUser, MobileAuthRole, authStateProvider;
import 'package:panelforge/services/monetization_service.dart';
import 'package:panelforge/services/preferences_service.dart';
import 'package:panelforge/widgets/unlock_chapter_bottom_sheet.dart';
import 'package:panelforge/widgets/vietqr_payment_panel.dart';
import 'package:panelforge/widgets/wallet_chip.dart';
import 'package:panelforge/widgets/wallet_topup_dialog.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _LoadingWalletNotifier extends WalletNotifier {
  @override
  AsyncValue<UserWalletDto> build() => const AsyncLoading();

  @override
  Future<void> refresh({bool silent = false}) async {}
}

class _ReaderAuth extends AuthNotifier {
  @override
  AuthState build() => const AuthState(
    role: MobileAuthRole.reader,
    user: AuthUser(id: 'u1', email: 'reader@example.com', fullName: 'Reader', isActive: true),
  );
}

class _WalletApi extends MonetizationService {
  int createRequests = 0;

  @override
  Future<UserWalletDto> getMyWallet() async => const UserWalletDto(balanceVnd: 543000);

  @override
  Future<TopupResponse> createVietQrOrder({
    PaymentPurpose purpose = PaymentPurpose.topup,
    int? amountVnd,
    String? workspaceId,
    String? seriesId,
    String? chapterId,
    String? language,
  }) async {
    createRequests++;
    return TopupResponse(
      orderId: 'PF123456',
      coins: 0,
      amountVnd: amountVnd!,
      qrCodeUrl: 'https://img.vietqr.io/image/970422-0123456789-compact2.png?addInfo=PF123456',
    );
  }

  @override
  Future<TransactionStatusDto> getTransactionStatus(String orderCode) async =>
      TransactionStatusDto(orderCode: orderCode, status: 'Pending', isCompleted: false, amountVnd: 50000);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await PreferencesService.init();
  });

  testWidgets('an older wallet API can resume the same mobile top-up after closing the dialog', (tester) async {
    final api = _WalletApi();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith(_ReaderAuth.new),
          monetizationServiceProvider.overrideWithValue(api),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) =>
                  TextButton(onPressed: () => WalletTopupDialog.show(context), child: const Text('Open wallet')),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open wallet'));
    await tester.pumpAndSettle();
    final create = find.byKey(const ValueKey('topup-submit'));
    await tester.ensureVisible(create);
    await tester.tap(create);
    await tester.pumpAndSettle();
    final panel = find.byType(VietQrPaymentPanel);
    expect(tester.widget<VietQrPaymentPanel>(panel).order.orderId, 'PF123456');
    expect(PreferencesService.getPendingTopup('u2'), isNull);

    // Đóng sheet M9: đơn vẫn chờ, form nạp hiện thẻ khôi phục và mở lại đúng đơn cũ.
    Navigator.of(tester.element(panel)).pop();
    await tester.pumpAndSettle();
    expect(panel, findsNothing);
    expect(find.byKey(const ValueKey('topup-pending-order')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('topup-pending-resume')));
    await tester.pumpAndSettle();
    expect(tester.widget<VietQrPaymentPanel>(panel).order.orderId, 'PF123456');
    expect(api.createRequests, 1);

    final cancel = find.byKey(const ValueKey('vietqr-cancel'));
    await tester.ensureVisible(cancel);
    await tester.tap(cancel);
    await tester.pumpAndSettle();
    expect(PreferencesService.getPendingTopup('u1'), isNull);
    expect(panel, findsNothing);
    expect(find.byKey(const ValueKey('topup-pending-order')), findsNothing);
  });

  group('Initial wallet balance & no fake 50.000đ (AUD-FL-07)', () {
    test('new user has null local balance and no fake welcome transaction after saveAuthUser', () async {
      expect(PreferencesService.getLocalBalanceVnd(), isNull);
      expect(PreferencesService.getLocalBalanceCoins(), isNull);
      expect(PreferencesService.getWalletTransactions(), isEmpty);

      await PreferencesService.saveAuthUser({
        'id': 'u-new-1',
        'email': 'newreader@panelforge.com',
        'fullName': 'New Reader',
        'role': 'User',
      });

      expect(PreferencesService.getLocalBalanceVnd(), isNull);
      expect(PreferencesService.getWalletTransactions(), isEmpty);
    });

    testWidgets('WalletChip shows loading state instead of fake 50.000đ while server is loading', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            walletNotifierProvider.overrideWith(_LoadingWalletNotifier.new),
            authStateProvider.overrideWith(_ReaderAuth.new),
          ],
          child: const MaterialApp(
            home: Scaffold(body: Center(child: WalletChip(isServerConnected: true))),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('50.000đ'), findsNothing);
    });

    testWidgets('UnlockChapterBottomSheet shows loading state instead of fake 50.000đ while server is loading', (
      tester,
    ) async {
      const chapter = ChapterItem(
        id: 'ch-1',
        number: 1,
        title: 'Chương 1',
        releaseDate: '01/11/2026',
        pageCount: 10,
        isFree: false,
        isUnlocked: false,
        priceVnd: 5000,
        pages: [],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [walletNotifierProvider.overrideWith(_LoadingWalletNotifier.new)],
          child: MaterialApp(
            home: Scaffold(
              body: UnlockChapterBottomSheet(chapter: chapter, onUnlocked: () {}),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Đang tải...'), findsWidgets);
      expect(find.text('Đang tải số dư...'), findsOneWidget);
      expect(find.text('50.000đ'), findsNothing);
    });
  });
}
