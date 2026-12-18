import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../design/pf_ui.dart';
import '../models/api_dtos.dart';
import '../providers/api_providers.dart';
import '../services/api_client.dart';
import '../services/vietqr_payload.dart';
import '../theme/app_theme.dart';

SnackBar _paymentSnackBar(String message, {required IconData icon, required Color color}) {
  return SnackBar(
    behavior: SnackBarBehavior.floating,
    backgroundColor: AppColors.darkSurface,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: BorderSide(color: color),
    ),
    content: Row(
      children: [
        Icon(icon, color: color, size: 20),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            message,
            style: GoogleFonts.plusJakartaSans(fontSize: 12.5, fontWeight: FontWeight.w600, color: Colors.white),
          ),
        ),
      ],
    ),
  );
}

/// SnackBar yêu cầu đăng nhập khi Guest bấm mua chương / nạp Ví.
void showLoginRequiredSnackBar(BuildContext context, String message) {
  ScaffoldMessenger.of(
    context,
  ).showSnackBar(_paymentSnackBar(message, icon: Icons.lock_person_rounded, color: AppColors.primary));
}

void showPaymentErrorSnackBar(BuildContext context, String message) {
  ScaffoldMessenger.of(
    context,
  ).showSnackBar(_paymentSnackBar(message, icon: Icons.cloud_off_rounded, color: AppColors.rose));
}

/// SnackBar thanh toán dùng được khi không có BuildContext (vd. qua `ScaffoldMessengerState` gốc).
SnackBar paymentResultSnackBar(String message, {required bool success}) => success
    ? _paymentSnackBar(message, icon: Icons.check_circle_rounded, color: AppColors.mint)
    : _paymentSnackBar(message, icon: Icons.cloud_off_rounded, color: AppColors.rose);

void showPaymentSuccessSnackBar(BuildContext context, String message) {
  ScaffoldMessenger.of(
    context,
  ).showSnackBar(_paymentSnackBar(message, icon: Icons.check_circle_rounded, color: AppColors.mint));
}

/// Hiển thị đơn VietQR do Backend sinh (ảnh QR + tài khoản thụ hưởng thật của Studio + nội dung CK bắt buộc)
/// và chờ Producer xác nhận trên Web bằng polling `GET /api/wallet/transactions/{orderCode}/status` mỗi 3 giây.
///
/// Đơn đã ở trạng thái Pending trên Backend ngay khi được tạo (hiện ngay ở màn hình Thanh toán của Producer);
/// nút "Tôi đã chuyển khoản" chỉ chuyển giao diện sang chế độ chờ xác nhận.
class VietQrPaymentPanel extends ConsumerStatefulWidget {
  final TopupResponse order;
  final String title;

  /// Gọi đúng 1 lần khi Producer duyệt đơn (status = Approved).
  final Future<void> Function(TransactionStatusDto status) onApproved;
  final void Function(TransactionStatusDto status)? onRejectedOrExpired;

  /// Huỷ / chọn lại (đơn Pending cũ sẽ được Producer từ chối hoặc hết hạn).
  final VoidCallback onCancel;

  const VietQrPaymentPanel({
    super.key,
    required this.order,
    required this.title,
    required this.onApproved,
    required this.onCancel,
    this.onRejectedOrExpired,
  });

  @override
  ConsumerState<VietQrPaymentPanel> createState() => _VietQrPaymentPanelState();
}

class _VietQrPaymentPanelState extends ConsumerState<VietQrPaymentPanel> {
  static const _pollInterval = Duration(seconds: 3);
  static const _maxPollingDuration = Duration(minutes: 15);

  Timer? _timer;
  Timer? _clock;
  late final DateTime _openedAt = DateTime.now();
  bool _savingQr = false;
  DateTime? _pollingStartedAt;
  bool _isChecking = false;
  bool _connectionIssue = false;
  bool _handledFinalStatus = false;
  TransactionStatusDto? _status;

  @override
  void initState() {
    super.initState();
    _startPolling();
    // Đồng hồ đếm ngược hạn thanh toán.
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  DateTime get _deadline => widget.order.expiresAt ?? _openedAt.add(TopupResponse.validFor);

  Duration get _remaining {
    final left = _deadline.difference(DateTime.now());
    return left.isNegative ? Duration.zero : left;
  }

  @override
  void dispose() {
    _timer?.cancel();
    _clock?.cancel();
    super.dispose();
  }

  void _startPolling() {
    _timer?.cancel();
    _pollingStartedAt = DateTime.now();
    _timer = Timer.periodic(_pollInterval, (_) => _checkStatus());
  }

  bool get _pollingTimedOut =>
      _pollingStartedAt != null && DateTime.now().difference(_pollingStartedAt!) > _maxPollingDuration;

  Future<void> _checkStatus({bool manual = false}) async {
    if (_isChecking || _handledFinalStatus) return;
    if (!manual && _pollingTimedOut) {
      _timer?.cancel();
      if (mounted) setState(() {});
      return;
    }
    if (manual) {
      setState(() => _isChecking = true);
    } else {
      _isChecking = true;
    }

    try {
      final status = await ref.read(monetizationServiceProvider).getTransactionStatus(widget.order.orderId);
      if (!mounted) return;
      setState(() {
        _status = status;
        _connectionIssue = false;
      });

      if (status.isApproved) {
        _handledFinalStatus = true;
        _timer?.cancel();
        await widget.onApproved(status);
      } else if (status.isRejected || status.isExpired) {
        _handledFinalStatus = true;
        _timer?.cancel();
        widget.onRejectedOrExpired?.call(status);
        _showSnack(
          status.isRejected
              ? 'Giao dịch bị từ chối'
                    '${status.rejectionReason?.isNotEmpty == true ? ': ${status.rejectionReason}' : '.'}'
              : 'Đơn thanh toán đã hết hạn. Vui lòng tạo đơn mới.',
        );
      } else if (manual) {
        _showSnack('Đơn ${widget.order.orderId} vẫn đang chờ xác nhận.');
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _connectionIssue = true);
      if (manual) {
        _showSnack(e is ApiException ? e.message : 'Không kiểm tra được trạng thái đơn. Vui lòng thử lại.');
      }
    } finally {
      if (mounted && manual) {
        setState(() => _isChecking = false);
      } else {
        _isChecking = false;
      }
    }
  }

  void _showSnack(String message) {
    if (mounted) showPfToast(context, message);
  }

  void _copy(String value, String label) {
    Clipboard.setData(ClipboardData(text: value));
    _showSnack('Đã sao chép $label');
  }

  String _payload(TopupResponse order) =>
      VietQrPayload.fromImageUrl(
        order.qrCodeUrl,
        amountVnd: order.amountVnd,
        addInfo: order.requiredTransferContent,
      )?.encode() ??
      '';

  /// Lưu mã QR thành ảnh PNG trong thư mục Tải về / tài liệu của ứng dụng.
  Future<void> _saveQr() async {
    final data = _payload(widget.order);
    if (data.isEmpty || _savingQr) {
      if (data.isEmpty) _showSnack('Không tạo được ảnh mã QR cho đơn này');
      return;
    }
    setState(() => _savingQr = true);
    try {
      final file = await saveVietQrPng(data, widget.order.orderId);
      _showSnack('Đã lưu ảnh mã QR: ${file.path}');
    } catch (e) {
      _showSnack('Không lưu được ảnh mã QR');
    } finally {
      if (mounted) setState(() => _savingQr = false);
    }
  }

  /// Mở ứng dụng ngân hàng qua liên kết VietQR (dl.vietqr.io) — điền sẵn tài khoản, số tiền, nội dung.
  Future<void> _openBankApp() async {
    final order = widget.order;
    final payload = VietQrPayload.fromImageUrl(
      order.qrCodeUrl,
      amountVnd: order.amountVnd,
      addInfo: order.requiredTransferContent,
    );
    final bank = await showPfSheet<String>(
      context,
      title: 'Chọn ứng dụng ngân hàng',
      builder: (sheetContext) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (id, name) in kVietQrBankApps)
            PfSettingsRow(key: ValueKey('bank-app-$id'), title: name, onTap: () => Navigator.of(sheetContext).pop(id)),
        ],
      ),
    );
    if (bank == null || !mounted) return;
    final uri = Uri.https('dl.vietqr.io', '/pay', {
      'app': bank,
      if (payload != null) 'ba': '${payload.accountNumber}@${payload.bankBin}',
      'am': '${order.amountVnd}',
      'tn': order.requiredTransferContent,
    });
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication).catchError((_) => false);
    if (!ok) _showSnack('Không mở được ứng dụng ngân hàng. Hãy quét mã QR bằng app ngân hàng của bạn.');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    final order = widget.order;
    final status = _status;
    final rejected = status?.isRejected ?? false;
    final expired = status?.isExpired ?? false;
    final approved = status?.isApproved ?? false;
    final remaining = _remaining;
    final mm = remaining.inMinutes.toString().padLeft(2, '0');
    final ss = (remaining.inSeconds % 60).toString().padLeft(2, '0');
    return Column(
      key: const ValueKey('vietqr-panel'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.title.isNotEmpty) ...[
          Semantics(
            header: true,
            child: Text(widget.title, style: PfText.headlineLg.copyWith(color: c.onSurface)),
          ),
          const SizedBox(height: PfSpace.md),
        ],
        Center(
          child: Container(
            width: 260,
            padding: const EdgeInsets.all(PfSpace.md),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(PfRadius.card),
              border: Border.all(color: c.outline),
            ),
            child: Column(
              children: [
                _buildQr(order, 228),
                const SizedBox(height: PfSpace.xs),
                Text(
                  'VietQR',
                  style: PfText.labelMd.copyWith(color: const Color(0xFF1E2024), fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: PfSpace.lg),
        PfDividedCard(
          children: [
            _infoRow('Ngân hàng', order.bankName ?? '—', subtitle: order.accountName),
            _infoRow('Số tài khoản', order.accountNumber ?? '—', copyLabel: 'số tài khoản'),
            _infoRow(
              'Số tiền',
              formatVnd(order.amountVnd),
              copyLabel: 'số tiền',
              copyValue: order.amountVnd.toString(),
            ),
            _infoRow('Nội dung chuyển khoản', order.requiredTransferContent, copyLabel: 'nội dung', emphasize: true),
          ],
        ),
        const SizedBox(height: PfSpace.md),
        if (rejected || expired)
          PfStatusStrip(
            key: const ValueKey('vietqr-result'),
            tone: PfTone.error,
            icon: Icons.error_outline_rounded,
            message: rejected
                ? 'Giao dịch bị từ chối${status?.rejectionReason?.isNotEmpty == true ? ': ${status!.rejectionReason}' : '.'}'
                : 'Đơn thanh toán đã hết hạn. Vui lòng tạo đơn mới.',
          )
        else if (approved)
          const PfStatusStrip(
            key: ValueKey('vietqr-result'),
            tone: PfTone.success,
            icon: Icons.check_circle_outline_rounded,
            message: 'Đã nhận thanh toán · đang cập nhật Ví của bạn...',
          )
        else
          _pendingStatus(c, remaining == Duration.zero ? null : '$mm:$ss'),
        const SizedBox(height: PfSpace.lg),
        if (!approved && !rejected && !expired) ...[
          PfPrimaryButton(
            key: const ValueKey('vietqr-open-bank'),
            label: 'Mở app ngân hàng',
            expand: true,
            onPressed: _openBankApp,
          ),
          const SizedBox(height: PfSpace.sm),
          PfOutlineButton(
            key: const ValueKey('vietqr-save'),
            label: _savingQr ? 'Đang lưu...' : 'Lưu ảnh mã QR',
            icon: const Icon(Icons.download_rounded, size: 18),
            expand: true,
            onPressed: kIsWeb || _savingQr ? null : _saveQr,
          ),
          const SizedBox(height: PfSpace.sm),
          PfLinkButton(
            key: const ValueKey('vietqr-check'),
            label: _isChecking ? 'Đang kiểm tra...' : 'Kiểm tra trạng thái',
            onPressed: _isChecking ? null : () => _checkStatus(manual: true),
          ),
        ],
        if (!approved)
          PfLinkButton(
            key: const ValueKey('vietqr-cancel'),
            label: rejected || expired ? 'Tạo đơn mới' : 'Huỷ đơn / chọn lại',
            onPressed: widget.onCancel,
          ),
      ],
    );
  }

  Widget _pendingStatus(PfColors c, String? countdown) {
    final timedOut = countdown == null || _pollingTimedOut;
    return Container(
      key: const ValueKey('vietqr-status'),
      padding: const EdgeInsets.all(PfSpace.md),
      decoration: BoxDecoration(color: PfColors.warningContainer, borderRadius: PfRadius.tileAll),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.hourglass_top_rounded, size: 18, color: PfColors.warning),
              const SizedBox(width: PfSpace.sm),
              Expanded(
                child: Text(
                  timedOut ? 'Đang chờ thanh toán · đã quá 15 phút' : 'Đang chờ thanh toán · còn $countdown',
                  style: PfText.bodySm.copyWith(
                    color: PfColors.warning,
                    fontWeight: FontWeight.w700,
                    fontFeatures: PfText.tabular,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: PfSpace.xs),
          Text(
            timedOut
                ? 'Nếu bạn đã chuyển khoản, tiền vẫn được cộng khi khớp nội dung. Chưa chuyển thì hãy tạo đơn mới.'
                : 'Ghi đúng nội dung để hệ thống tự cộng tiền. Nếu chưa khớp, Admin sẽ duyệt tay.',
            style: PfText.labelMd.copyWith(color: PfColors.warning),
          ),
          if (_connectionIssue) ...[
            const SizedBox(height: PfSpace.xs),
            Text('Mất kết nối tới máy chủ, đang thử lại...', style: PfText.labelMd.copyWith(color: PfColors.error)),
          ],
        ],
      ),
    );
  }

  /// Mã QR vẽ ngay trên máy (xem [VietQrPayload]); chỉ dùng ảnh mạng khi không đọc được `qrCodeUrl`.
  Widget _buildQr(TopupResponse order, double size) {
    final payload = VietQrPayload.fromImageUrl(
      order.qrCodeUrl,
      amountVnd: order.amountVnd,
      addInfo: order.requiredTransferContent,
    );
    if (payload != null) {
      return QrImageView(
        key: const ValueKey('vietqr-local-qr'),
        data: payload.encode(),
        size: size,
        backgroundColor: Colors.white,
        padding: EdgeInsets.zero,
      );
    }
    return CachedNetworkImage(
      imageUrl: order.qrCodeUrl!,
      width: size,
      height: size,
      fit: BoxFit.contain,
      placeholder: (context, url) => SizedBox.square(
        dimension: size,
        child: const Center(child: CircularProgressIndicator(color: AppColors.primary)),
      ),
      errorWidget: (context, url, error) => SizedBox.square(
        dimension: size,
        child: const Center(child: Icon(Icons.broken_image_rounded, size: 40, color: Colors.grey)),
      ),
    );
  }

  Widget _infoRow(
    String label,
    String value, {
    String? subtitle,
    String? copyLabel,
    String? copyValue,
    bool emphasize = false,
  }) {
    final c = context.pf;
    final canCopy = copyLabel != null && value != '—';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: PfSpace.md, vertical: PfSpace.sm),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: PfText.labelMd.copyWith(color: c.onSurfaceMeta)),
                Text(
                  value,
                  style: (emphasize ? PfText.titleMd : PfText.bodySm).copyWith(
                    color: c.onSurface,
                    fontWeight: FontWeight.w600,
                    fontFeatures: PfText.tabular,
                  ),
                ),
                if (subtitle != null && subtitle.isNotEmpty)
                  Text(subtitle, style: PfText.labelMd.copyWith(color: c.onSurfaceMeta)),
              ],
            ),
          ),
          if (canCopy)
            IconButton(
              tooltip: 'Sao chép $copyLabel',
              icon: Icon(Icons.content_copy_rounded, size: 20, color: c.primary),
              onPressed: () => _copy(copyValue ?? value, copyLabel),
            ),
        ],
      ),
    );
  }
}

/// Ứng dụng ngân hàng hỗ trợ liên kết VietQR (`dl.vietqr.io/pay?app=`).
const kVietQrBankApps = [
  ('vcb', 'Vietcombank'),
  ('tcb', 'Techcombank'),
  ('mb', 'MB Bank'),
  ('bidv', 'BIDV'),
  ('icb', 'VietinBank'),
  ('acb', 'ACB'),
  ('vpb', 'VPBank'),
  ('tpb', 'TPBank'),
];

/// Vẽ mã VietQR thành ảnh PNG (nền trắng) và lưu vào thư mục Tải về (máy tính) / tài liệu ứng dụng (điện thoại).
Future<File> saveVietQrPng(String data, String orderId) async {
  final painter = QrPainter(
    data: data,
    version: QrVersions.auto,
    gapless: true,
    eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: Colors.black),
    dataModuleStyle: const QrDataModuleStyle(dataModuleShape: QrDataModuleShape.square, color: Colors.black),
  );
  const size = 720.0;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawRect(const Rect.fromLTWH(0, 0, size, size), Paint()..color = Colors.white);
  canvas.translate(40, 40);
  painter.paint(canvas, const Size(size - 80, size - 80));
  final image = await recorder.endRecording().toImage(size.toInt(), size.toInt());
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  final dir = await getDownloadsDirectory().catchError((_) => null) ?? await getApplicationDocumentsDirectory();
  final file = File(p.join(dir.path, 'PanelForge-VietQR-$orderId.png'));
  await file.writeAsBytes(bytes!.buffer.asUint8List());
  return file;
}

/// M9: sheet toàn màn hình "Quét mã để nạp". Đóng sheet không huỷ đơn — mở lại Ví sẽ khôi phục đơn đang chờ.
Future<void> showVietQrSheet(
  BuildContext context, {
  required TopupResponse order,
  required Future<void> Function(TransactionStatusDto status) onApproved,
  required VoidCallback onCancel,
  void Function(TransactionStatusDto status)? onRejectedOrExpired,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useRootNavigator: true,
    useSafeArea: true,
    builder: (sheetContext) => FractionallySizedBox(
      heightFactor: 1,
      child: PfSheetFrame(
        title: 'Quét mã để nạp ${formatVnd(order.amountVnd)}',
        child: SingleChildScrollView(
          child: VietQrPaymentPanel(
            key: ValueKey(order.orderId),
            order: order,
            title: '',
            onApproved: (status) async {
              await onApproved(status);
              if (sheetContext.mounted) Navigator.of(sheetContext).pop();
            },
            onRejectedOrExpired: onRejectedOrExpired,
            onCancel: () {
              onCancel();
              Navigator.of(sheetContext).pop();
            },
          ),
        ),
      ),
    ),
  );
}
