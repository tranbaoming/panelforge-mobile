import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:panelforge/models/api_dtos.dart';
import 'package:panelforge/providers/api_providers.dart';
import 'package:panelforge/services/monetization_service.dart';
import 'package:panelforge/services/vietqr_payload.dart';
import 'package:panelforge/widgets/vietqr_payment_panel.dart';
import 'package:panelforge/widgets/wallet_topup_dialog.dart';
import 'package:qr_flutter/qr_flutter.dart';

/// URL đúng dạng Backend trả về (img.vietqr.io → 301 sang SVG, Flutter không vẽ được).
const _backendQrUrl =
    'https://img.vietqr.io/image/970422-0123456789-compact2.png?amount=50000&addInfo=PF2534150805&accountName=KOMAFORGE%20STUDIO';

class _PendingStatusService extends MonetizationService {
  @override
  Future<TransactionStatusDto> getTransactionStatus(String orderCode) async =>
      TransactionStatusDto(orderCode: orderCode, status: 'Pending', isCompleted: false, amountVnd: 50000);
}

void main() {
  group('VietQrPayload (mã QR vẽ trên máy thay cho ảnh SVG của img.vietqr.io)', () {
    test('CRC-16/CCITT-FALSE khớp giá trị kiểm chuẩn', () {
      expect(VietQrPayload.crc16('123456789'), '29B1');
    });

    test('đọc BIN, số tài khoản, số tiền, nội dung CK từ qrCodeUrl của Backend', () {
      final p = VietQrPayload.fromImageUrl(_backendQrUrl)!;
      expect(p.bankBin, '970422');
      expect(p.accountNumber, '0123456789');
      expect(p.amountVnd, 50000);
      expect(p.addInfo, 'PF2534150805');
    });

    test('chuỗi EMVCo/NAPAS đúng cấu trúc và CRC', () {
      final data = VietQrPayload.fromImageUrl(_backendQrUrl)!.encode();
      expect(
        data,
        startsWith(
          '000201010212'
          '38540010A00000072701240006970422011001234567890208QRIBFTTA'
          '5303704'
          '540550000'
          '5802VN'
          '62160812PF2534150805'
          '6304',
        ),
      );
      final body = data.substring(0, data.length - 4);
      expect(data.substring(data.length - 4), VietQrPayload.crc16(body));
    });

    test('URL không đúng dạng → null (giữ ảnh mạng dự phòng)', () {
      expect(VietQrPayload.fromImageUrl(null), isNull);
      expect(VietQrPayload.fromImageUrl('https://example.com/qr.png'), isNull);
    });
  });

  testWidgets('Panel VietQR vẽ mã QR trên máy, không tải ảnh img.vietqr.io', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [monetizationServiceProvider.overrideWithValue(_PendingStatusService())],
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: VietQrPaymentPanel(
                order: const TopupResponse(
                  orderId: 'PF2534150805',
                  coins: 500,
                  amountVnd: 50000,
                  qrCodeUrl: _backendQrUrl,
                  bankName: 'MB Bank',
                  accountNumber: '0123456789',
                  accountName: 'KOMAFORGE STUDIO',
                  transferContent: 'PF2534150805',
                ),
                title: 'Quét VietQR',
                onApproved: (_) async {},
                onCancel: () {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.byKey(const ValueKey('vietqr-local-qr')), findsOneWidget);
    expect(find.byType(QrImageView), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  test('Ví thiếu tiền → chọn sẵn mệnh giá nhỏ nhất đủ bù (giống /wallet?amount= của web)', () {
    expect(WalletTopupDialog.presetFor(10000), 10000);
    expect(WalletTopupDialog.presetFor(10001), 20000);
    expect(WalletTopupDialog.presetFor(45000), 50000);
    expect(WalletTopupDialog.presetFor(999999), 200000);
  });

  test('UnlockChapterRequest gửi expectedPriceVnd như bản web', () {
    final json = const UnlockChapterRequest(chapterId: 'c', language: 'vi', expectedPriceVnd: 10000).toJson();
    expect(json['expectedPriceVnd'], 10000);
  });
}
