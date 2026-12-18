import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../design/pf_ui.dart';
import '../models/api_dtos.dart';
import '../navigation/read_guard.dart';
import '../providers/api_providers.dart';
import '../services/api_client.dart';
import '../services/google_play_billing_service.dart';
import '../services/preferences_service.dart';
import 'vietqr_payment_panel.dart';
import 'wallet_history.dart';

/// Mệnh giá nạp Ví VietQR (dùng chung cho hộp thoại Ví và tab Cửa hàng). Không có thưởng thêm — Backend không hỗ trợ.
const List<({int amount, String tag})> kTopupPackages = [
  (amount: 10000, tag: 'Cơ bản'),
  (amount: 20000, tag: '7 chương'),
  (amount: 50000, tag: 'Phổ biến'),
  (amount: 100000, tag: 'Tiết kiệm'),
  (amount: 200000, tag: 'VIP Độc giả'),
];
const List<int> kVietQrTopupAmounts = [20000, 50000, 100000, 200000, 500000, 1000000];

/// Form "Nạp tiền vào Ví" (M8). Nhúng trong tab Ví ([embedded]) hoặc mở thành sheet qua [show]
/// (vd. từ sheet mở khóa tập khi thiếu số dư). Đơn VietQR mở sheet M9 ([showVietQrSheet]).
class WalletTopupDialog extends ConsumerStatefulWidget {
  static const minTopupVnd = 1000;
  static const maxTopupVnd = 50000000;

  /// Giá tham chiếu một tập trả phí để gợi ý "≈ N tập".
  static const referenceEpisodePriceVnd = 5000;

  final bool closeOnApproved;
  final bool embedded;

  /// Ngữ cảnh bộ truyện đang đọc — giúp đơn nạp hiển thị đúng Studio trên màn hình Thanh toán của Producer.
  final String? seriesId;

  /// Số tiền còn thiếu (vd. để mở khóa tập) — chọn sẵn mệnh giá nhỏ nhất đủ bù.
  final int? suggestedAmountVnd;

  const WalletTopupDialog({
    super.key,
    this.seriesId,
    this.suggestedAmountVnd,
    this.closeOnApproved = false,
    this.embedded = false,
  });

  /// Mệnh giá nhỏ nhất >= [shortfallVnd]; vượt mọi mệnh giá thì lấy mệnh giá lớn nhất.
  static int presetFor(int shortfallVnd) {
    for (final pkg in kTopupPackages) {
      if (pkg.amount >= shortfallVnd) return pkg.amount;
    }
    return kTopupPackages.last.amount;
  }

  /// Mở form nạp (initialTab 0) hoặc lịch sử giao dịch (initialTab 1) thành sheet.
  /// Guest sẽ được yêu cầu đăng nhập trước khi thanh toán.
  static Future<void> show(
    BuildContext context, {
    int initialTab = 0,
    String? seriesId,
    int? suggestedAmountVnd,
    bool closeOnApproved = false,
  }) {
    final container = ProviderScope.containerOf(context, listen: false);
    if (!container.read(authStateProvider).isAuthenticated) {
      showLoginRequiredSnackBar(context, 'Vui lòng đăng nhập tài khoản Độc giả để nạp tiền vào Ví.');
      openLoginForCurrentRoute(context, fallbackRedirect: seriesId != null ? '/series/$seriesId' : '/wallet');
      return Future.value();
    }
    if (initialTab == 1) {
      return showPfSheet<void>(context, title: 'Lịch sử giao dịch', builder: (_) => const _HistorySheetBody());
    }
    return showPfSheet<void>(
      context,
      title: 'Nạp tiền vào Ví',
      builder: (_) => SingleChildScrollView(
        child: WalletTopupDialog(
          seriesId: seriesId,
          suggestedAmountVnd: suggestedAmountVnd,
          closeOnApproved: closeOnApproved,
        ),
      ),
    );
  }

  @override
  ConsumerState<WalletTopupDialog> createState() => _WalletTopupDialogState();
}

class _HistorySheetBody extends ConsumerWidget {
  const _HistorySheetBody();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final transactions = ref.watch(walletNotifierProvider).asData?.value.transactions ?? const [];
    if (transactions.isEmpty) {
      return const PfMessageCard(
        icon: Icons.receipt_long_outlined,
        title: 'Chưa có giao dịch nào',
        message: 'Lịch sử nạp tiền và mở khóa tập sẽ hiển thị tại đây.',
        tone: PfTone.info,
      );
    }
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.7,
      child: WalletHistoryList(transactions: transactions),
    );
  }
}

class _WalletTopupDialogState extends ConsumerState<WalletTopupDialog> {
  int _selectedAmountVnd = 100000;
  late final TextEditingController _amountController;
  bool _isLoadingQr = false;
  String? _hiddenOrderId;
  StreamSubscription<BillingEvent>? _billingSub;
  Timer? _clock;

  static bool get _useGooglePlayBilling => GooglePlayBillingService.isSupportedPlatform;

  Iterable<int> get _vndAmounts =>
      _useGooglePlayBilling ? kTopupPackages.map((pkg) => pkg.amount) : kVietQrTopupAmounts;

  @override
  void initState() {
    super.initState();
    final suggested = widget.suggestedAmountVnd;
    if (_useGooglePlayBilling) _selectedAmountVnd = 50000;
    if (suggested != null && suggested > 0) {
      _selectedAmountVnd = _useGooglePlayBilling
          ? WalletTopupDialog.presetFor(suggested)
          : suggested.clamp(WalletTopupDialog.minTopupVnd, WalletTopupDialog.maxTopupVnd);
    }
    _amountController = TextEditingController(
      text: _vndAmounts.contains(_selectedAmountVnd) ? '' : _selectedAmountVnd.toString(),
    );
    // Mở Ví từ bất kỳ đâu → lấy số dư & lịch sử mới nhất, giữ dữ liệu đang hiện trong lúc tải để không nháy.
    Future.microtask(() {
      if (mounted && ref.read(authStateProvider).isAuthenticated) {
        ref.read(walletNotifierProvider.notifier).refresh(silent: true);
      }
    });
    if (_useGooglePlayBilling) {
      // Thông báo kết quả do PanelForgeApp hiển thị; form chỉ tắt trạng thái đang mua.
      _billingSub = ref.read(googlePlayBillingProvider).events.listen((event) {
        if (!mounted) return;
        if (_isLoadingQr) setState(() => _isLoadingQr = false);
      });
    }
    // Đếm ngược của thẻ "đơn đang chờ".
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _pendingOrder() != null) setState(() {});
    });
  }

  @override
  void dispose() {
    _billingSub?.cancel();
    _clock?.cancel();
    _amountController.dispose();
    super.dispose();
  }

  String? get _userId {
    final auth = ref.read(authStateProvider);
    return auth.isAuthenticated ? auth.user?.id : null;
  }

  /// Đơn VietQR đang chờ của tài khoản này (lưu trên máy hoặc server trả trong Ví) — khôi phục khi mở lại.
  TopupResponse? _pendingOrder() {
    final userId = _userId;
    if (userId == null || _useGooglePlayBilling) return null;
    final order =
        PreferencesService.getPendingTopup(userId) ?? ref.read(walletNotifierProvider).asData?.value.pendingTopup;
    if (order == null || order.orderId == _hiddenOrderId) return null;
    return order;
  }

  Future<void> _startTopup() async {
    if (!ref.read(authStateProvider).isAuthenticated) {
      showLoginRequiredSnackBar(context, 'Vui lòng đăng nhập tài khoản Độc giả để nạp tiền vào Ví.');
      openLoginForCurrentRoute(
        context,
        fallbackRedirect: widget.seriesId != null ? '/series/${widget.seriesId}' : '/wallet',
      );
      return;
    }
    if (_useGooglePlayBilling) {
      setState(() => _isLoadingQr = true);
      try {
        final started = await ref.read(googlePlayBillingProvider).buyTopupAmount(_selectedAmountVnd);
        if (!started && mounted) {
          setState(() => _isLoadingQr = false);
          showPaymentErrorSnackBar(
            context,
            'Gói nạp chưa sẵn sàng trên Google Play Store. Vui lòng kiểm tra tài khoản CH Play và thử lại.',
          );
        }
      } catch (e) {
        if (mounted) {
          setState(() => _isLoadingQr = false);
          showPaymentErrorSnackBar(context, 'Không thể khởi tạo thanh toán Google Play: $e');
        }
      }
      return;
    }
    await _generateVietQR();
  }

  Future<void> _generateVietQR() async {
    final userId = _userId;
    setState(() => _isLoadingQr = true);
    try {
      final order =
          (await ref
                  .read(monetizationServiceProvider)
                  .createVietQrOrder(
                    purpose: PaymentPurpose.topup,
                    amountVnd: _selectedAmountVnd,
                    seriesId: widget.seriesId,
                  ))
              .stampedAt(DateTime.now());
      if (userId != null && !order.isCompleted) {
        await PreferencesService.savePendingTopup(userId, order);
      }
      if (!mounted) return;
      if (_userId != userId) {
        setState(() => _isLoadingQr = false);
        return;
      }
      setState(() {
        _isLoadingQr = false;
        _hiddenOrderId = null;
      });
      if (order.isCompleted) {
        await _onTopupApproved(
          TransactionStatusDto(
            orderCode: order.orderId,
            status: order.status,
            isCompleted: true,
            amountVnd: order.amountVnd,
          ),
        );
        return;
      }
      await _openOrder(order);
    } catch (e) {
      debugPrint('[WalletTopupDialog] Tạo đơn VietQR thất bại: $e');
      if (!mounted) return;
      setState(() => _isLoadingQr = false);
      if (e is ApiException && e.statusCode == 401) {
        final fallback = widget.seriesId != null ? '/series/${widget.seriesId}' : '/wallet';
        if (!widget.embedded) Navigator.of(context).pop();
        showLoginRequiredSnackBar(context, 'Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại để nạp tiền.');
        openLoginForCurrentRoute(context, fallbackRedirect: fallback);
        return;
      }
      showPaymentErrorSnackBar(
        context,
        e is ApiException ? e.message : 'Không thể tạo mã VietQR. Vui lòng kiểm tra kết nối mạng và thử lại.',
      );
    }
  }

  /// Mở sheet M9 cho đơn [order]. Đóng sheet giữ đơn; huỷ thì bỏ đơn.
  Future<void> _openOrder(TopupResponse order) {
    final userId = _userId;
    return showVietQrSheet(
      context,
      order: order,
      onApproved: (status) async {
        if (userId != null) await PreferencesService.clearPendingTopup(userId, order.orderId);
        if (mounted) await _onTopupApproved(status);
      },
      onRejectedOrExpired: (_) {
        if (userId != null) unawaited(PreferencesService.clearPendingTopup(userId, order.orderId));
        if (mounted) setState(() => _hiddenOrderId = order.orderId);
      },
      onCancel: () => _cancelOrder(order),
    );
  }

  void _cancelOrder(TopupResponse order) {
    final userId = _userId;
    if (userId != null) unawaited(PreferencesService.clearPendingTopup(userId, order.orderId));
    if (mounted) setState(() => _hiddenOrderId = order.orderId);
  }

  /// Đơn nạp đã được duyệt → làm mới số dư thật từ `/api/wallet/me`.
  Future<void> _onTopupApproved(TransactionStatusDto status) async {
    await ref.read(walletNotifierProvider.notifier).refresh(silent: true);
    if (!mounted) return;
    setState(() {
      _hiddenOrderId = status.orderCode;
      _isLoadingQr = false;
    });
    showPaymentSuccessSnackBar(context, 'Nạp thành công +${formatVnd(status.amountVnd)} vào Ví!');
    if (widget.closeOnApproved && !widget.embedded) Navigator.of(context).pop();
  }

  bool get _amountValid =>
      _selectedAmountVnd >= WalletTopupDialog.minTopupVnd && _selectedAmountVnd <= WalletTopupDialog.maxTopupVnd;

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    ref.watch(walletNotifierProvider);
    ref.watch(authStateProvider);
    final pending = _pendingOrder();
    return Column(
      key: const ValueKey('wallet-topup-form'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (pending != null) ...[
          _PendingOrderCard(order: pending, onResume: () => _openOrder(pending), onCancel: () => _cancelOrder(pending)),
          const SizedBox(height: PfSpace.lg),
        ],
        WalletAmountGrid(
          amounts: _vndAmounts,
          selectedAmount: _selectedAmountVnd,
          enabled: !_isLoadingQr,
          onSelected: (amount) {
            setState(() => _selectedAmountVnd = amount);
            _amountController.clear();
          },
        ),
        if (!_useGooglePlayBilling) ...[
          const SizedBox(height: PfSpace.md),
          Text('Hoặc nhập số khác', style: PfText.labelMd.copyWith(color: c.onSurfaceMeta)),
          const SizedBox(height: PfSpace.xs),
          TextField(
            key: const ValueKey('topup-custom-amount'),
            controller: _amountController,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              hintText: 'Tối thiểu ${formatVnd(WalletTopupDialog.minTopupVnd)}',
              suffixText: 'đ',
              errorText: _amountController.text.isNotEmpty && !_amountValid
                  ? 'Từ ${formatVnd(WalletTopupDialog.minTopupVnd)} đến ${formatVnd(WalletTopupDialog.maxTopupVnd)}'
                  : null,
            ),
            onChanged: (value) {
              final amount = int.tryParse(value.replaceAll(RegExp(r'[^0-9]'), ''));
              setState(() => _selectedAmountVnd = amount ?? 0);
            },
          ),
        ],
        const SizedBox(height: PfSpace.lg),
        Text('Phương thức', style: PfText.labelMd.copyWith(color: c.onSurfaceMeta)),
        const SizedBox(height: PfSpace.xs),
        // Android (CH Play) chỉ nạp qua Google Play Billing; nơi khác nạp bằng chuyển khoản VietQR.
        _MethodRow(
          key: ValueKey(_useGooglePlayBilling ? 'method-google-play' : 'method-vietqr'),
          icon: _useGooglePlayBilling ? Icons.shop_rounded : Icons.qr_code_2_rounded,
          title: _useGooglePlayBilling ? 'Google Play' : 'Chuyển khoản VietQR',
          subtitle: _useGooglePlayBilling ? 'Số dư được cộng ngay khi xác thực' : 'Tự cộng tiền khi khớp nội dung',
        ),
        const SizedBox(height: PfSpace.lg),
        PfPrimaryButton(
          key: const ValueKey('topup-submit'),
          label: _amountValid ? 'Nạp ${formatVnd(_selectedAmountVnd)}' : 'Nạp tiền',
          expand: true,
          loading: _isLoadingQr,
          onPressed: _isLoadingQr || !_amountValid ? null : _startTopup,
        ),
      ],
    );
  }
}

class _MethodRow extends StatelessWidget {
  const _MethodRow({super.key, required this.icon, required this.title, required this.subtitle});

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    return Semantics(
      selected: true,
      inMutuallyExclusiveGroup: true,
      label: title,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: PfSpace.md, vertical: PfSpace.sm),
        decoration: BoxDecoration(
          color: c.primaryContainer,
          borderRadius: PfRadius.tileAll,
          border: Border.all(color: c.primary, width: 2),
        ),
        child: Row(
          children: [
            Icon(Icons.radio_button_checked_rounded, size: 20, color: c.primary),
            const SizedBox(width: PfSpace.sm),
            Icon(icon, size: 20, color: c.onSurface),
            const SizedBox(width: PfSpace.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: PfText.bodySm.copyWith(color: c.onSurface, fontWeight: FontWeight.w600),
                  ),
                  Text(subtitle, style: PfText.labelMd.copyWith(color: c.onSurfaceMeta)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Thẻ khôi phục đơn VietQR đang chờ khi mở lại Ví.
class _PendingOrderCard extends StatelessWidget {
  const _PendingOrderCard({required this.order, required this.onResume, required this.onCancel});

  final TopupResponse order;
  final VoidCallback onResume;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final left = order.expiresAt?.difference(DateTime.now());
    final countdown = left == null || left.isNegative
        ? null
        : '${left.inMinutes.toString().padLeft(2, '0')}:${(left.inSeconds % 60).toString().padLeft(2, '0')}';
    return Container(
      key: const ValueKey('topup-pending-order'),
      padding: const EdgeInsets.all(PfSpace.md),
      decoration: BoxDecoration(color: PfColors.warningContainer, borderRadius: PfRadius.tileAll),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.hourglass_top_rounded, size: 18, color: PfColors.warning),
              const SizedBox(width: PfSpace.sm),
              Expanded(
                child: Text(
                  'Đơn nạp ${formatVnd(order.amountVnd)} đang chờ thanh toán'
                  '${countdown == null ? '' : ' · còn $countdown'}',
                  style: PfText.bodySm.copyWith(
                    color: PfColors.warning,
                    fontWeight: FontWeight.w700,
                    fontFeatures: PfText.tabular,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: PfSpace.sm),
          Row(
            children: [
              PfLinkButton(key: const ValueKey('topup-pending-cancel'), label: 'Huỷ đơn', onPressed: onCancel),
              const Spacer(),
              PfPrimaryButton(
                key: const ValueKey('topup-pending-resume'),
                label: 'Tiếp tục thanh toán',
                onPressed: onResume,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Lưới 3×2 mệnh giá nạp (M8): ô 100.000đ gắn "PHỔ BIẾN" và gợi ý số tập đọc được.
class WalletAmountGrid extends StatelessWidget {
  const WalletAmountGrid({
    super.key,
    required this.amounts,
    required this.onSelected,
    this.selectedAmount,
    this.enabled = true,
  });

  final Iterable<int> amounts;
  final ValueChanged<int> onSelected;
  final int? selectedAmount;
  final bool enabled;

  static const popularAmount = 100000;

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = MediaQuery.textScalerOf(context).scale(14) <= 18 && constraints.maxWidth >= 300 ? 3 : 2;
        final width = (constraints.maxWidth - PfSpace.sm * (columns - 1)) / columns;
        return Wrap(
          spacing: PfSpace.sm,
          runSpacing: PfSpace.sm,
          children: [
            for (final amount in amounts)
              SizedBox(
                width: width,
                child: Semantics(
                  button: true,
                  selected: selectedAmount == amount,
                  child: Material(
                    color: selectedAmount == amount ? c.primaryContainer : c.surfaceContainerLow,
                    shape: RoundedRectangleBorder(
                      borderRadius: PfRadius.tileAll,
                      side: BorderSide(
                        color: selectedAmount == amount ? c.primary : c.outline,
                        width: selectedAmount == amount ? 2 : 1,
                      ),
                    ),
                    child: InkWell(
                      key: ValueKey('topup-amount-$amount'),
                      customBorder: RoundedRectangleBorder(borderRadius: PfRadius.tileAll),
                      onTap: enabled ? () => onSelected(amount) : null,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 64),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: PfSpace.xs, vertical: PfSpace.sm),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              if (amount == popularAmount)
                                Text(
                                  'PHỔ BIẾN',
                                  style: PfText.labelSm.copyWith(color: c.primary, fontWeight: FontWeight.w700),
                                ),
                              Text(
                                formatVnd(amount),
                                textAlign: TextAlign.center,
                                style: PfText.bodySm.copyWith(
                                  color: c.onSurface,
                                  fontWeight: FontWeight.w700,
                                  fontFeatures: PfText.tabular,
                                ),
                              ),
                              if (amount == popularAmount)
                                Text(
                                  '≈ ${amount ~/ WalletTopupDialog.referenceEpisodePriceVnd} tập '
                                  '${formatVnd(WalletTopupDialog.referenceEpisodePriceVnd)}',
                                  textAlign: TextAlign.center,
                                  style: PfText.labelSm.copyWith(color: c.onSurfaceMeta),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
