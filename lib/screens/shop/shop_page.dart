import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/theme/web_reader_colors.dart';
import '../../models/api_dtos.dart';
import '../../providers/api_providers.dart';
import '../../services/api_client.dart';
import '../../services/google_play_billing_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/vietqr_payment_panel.dart';
import '../../widgets/wallet_topup_dialog.dart';

/// Tab Cửa hàng: thẻ "Tài sản của bạn" (số dư Ví thật VNĐ) và danh sách mệnh giá
/// NẠP VÍ (VietQR → xác nhận cộng Ví). Không có gói VIP (BR-33).
class ShopPage extends ConsumerStatefulWidget {
  const ShopPage({super.key});

  @override
  ConsumerState<ShopPage> createState() => _ShopPageState();
}

class _ShopPageState extends ConsumerState<ShopPage> {
  StreamSubscription<BillingEvent>? _billingSub;
  bool _isPurchasing = false;

  static bool get _useGooglePlayBilling => GooglePlayBillingService.isSupportedPlatform;

  @override
  void initState() {
    super.initState();
    if (_useGooglePlayBilling) {
      // Thông báo kết quả do PanelForgeApp hiển thị; màn này chỉ tắt trạng thái đang mua.
      _billingSub = ref.read(googlePlayBillingProvider).events.listen((_) {
        if (mounted && _isPurchasing) setState(() => _isPurchasing = false);
      });
    }
    Future.microtask(() {
      if (ref.read(authStateProvider).isAuthenticated) {
        ref.read(walletNotifierProvider.notifier).refresh(silent: true);
      }
    });
  }

  @override
  void dispose() {
    _billingSub?.cancel();
    super.dispose();
  }

  /// Chưa đăng nhập → mở màn Đăng nhập; trả true khi đã đăng nhập.
  Future<bool> _ensureLoggedIn() async {
    if (ref.read(authStateProvider).isAuthenticated) return true;
    await context.push<bool>('/login');
    if (!mounted) return false;
    final ok = ref.read(authStateProvider).isAuthenticated;
    if (ok) ref.read(walletNotifierProvider.notifier).refresh();
    return ok;
  }

  Future<void> _buyTopup(int amount) async {
    if (!await _ensureLoggedIn() || !mounted) return;
    if (_useGooglePlayBilling) {
      if (_isPurchasing) return;
      setState(() => _isPurchasing = true);
      try {
        final started = await ref.read(googlePlayBillingProvider).buyTopupAmount(amount);
        if (!started && mounted) {
          setState(() => _isPurchasing = false);
          showPaymentErrorSnackBar(
            context,
            'Gói nạp chưa sẵn sàng trên Google Play Store. Vui lòng kiểm tra tài khoản CH Play và thử lại.',
          );
        }
      } catch (e) {
        if (mounted) {
          setState(() => _isPurchasing = false);
          showPaymentErrorSnackBar(context, 'Không thể khởi tạo thanh toán Google Play: $e');
        }
      }
      return;
    }
    await WalletTopupDialog.show(context, suggestedAmountVnd: amount);
  }

  Future<void> _openHistory() async {
    if (!await _ensureLoggedIn() || !mounted) return;
    await WalletTopupDialog.show(context, initialTab: 1);
  }

  Future<void> _openTopup() async {
    if (!await _ensureLoggedIn() || !mounted) return;
    await WalletTopupDialog.show(context);
  }

  @override
  Widget build(BuildContext context) {
    final palette = WebStudioColors.of(context);
    final amounts = _useGooglePlayBilling ? kTopupPackages.map((pkg) => pkg.amount) : kVietQrTopupAmounts;
    return Scaffold(
      backgroundColor: palette.background,
      body: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1024),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
              children: [
                _BalanceCard(onLogin: _ensureLoggedIn, onTopup: _openTopup),
                const SizedBox(height: 20),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final form = _WalletPanel(
                      title: 'Nạp tiền vào Ví',
                      child: WalletAmountGrid(amounts: amounts, onSelected: _buyTopup, enabled: !_isPurchasing),
                    );
                    final steps = _WalletPanel(
                      title: _useGooglePlayBilling ? 'Thanh toán qua Google Play' : 'Thanh toán VietQR',
                      child: Column(
                        children: [
                          for (final (icon, label) in [
                            (Icons.payments_outlined, 'Chọn số tiền nạp'),
                            if (_useGooglePlayBilling)
                              (Icons.shopping_bag_outlined, 'Xác nhận trong Google Play')
                            else
                              (Icons.qr_code_rounded, 'Tạo mã và quét bằng ứng dụng ngân hàng'),
                            (Icons.check_circle_outline, 'Số dư cập nhật sau khi giao dịch được xác nhận'),
                          ])
                            Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Icon(icon, size: 18, color: palette.action),
                                  const SizedBox(width: 10),
                                  Expanded(child: Text(label, style: TextStyle(color: palette.muted))),
                                ],
                              ),
                            ),
                        ],
                      ),
                    );
                    return constraints.maxWidth >= 680
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [Expanded(child: form), const SizedBox(width: 16), Expanded(child: steps)],
                          )
                        : Column(children: [form, const SizedBox(height: 16), steps]);
                  },
                ),
                const SizedBox(height: 20),
                _ShopLinks(onHistory: _openHistory),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _WalletPanel extends StatelessWidget {
  const _WalletPanel({required this.title, required this.child, this.highlight = false});

  final String title;
  final Widget child;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final palette = WebStudioColors.of(context);
    return Container(
      padding: EdgeInsets.all(highlight ? 20 : 16),
      decoration: BoxDecoration(
        color: highlight ? palette.header : palette.panel,
        border: Border.all(color: palette.border),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: GoogleFonts.newsreader(
            color: palette.ink, fontSize: highlight ? 28 : 22, fontWeight: FontWeight.w700,
          )),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

class _BalanceCard extends ConsumerWidget {
  const _BalanceCard({required this.onLogin, required this.onTopup});

  final Future<bool> Function() onLogin;
  final VoidCallback onTopup;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = WebStudioColors.of(context);
    final authed = ref.watch(authStateProvider).isAuthenticated;
    final walletState = authed ? ref.watch(walletNotifierProvider) : null;
    final wallet = walletState?.asData?.value;
    final error = walletState?.error;
    final sessionExpired = error is ApiException && error.statusCode == 401;
    final notice = !authed
        ? 'Đăng nhập để xem số dư Ví và nạp tiền.'
        : sessionExpired
        ? 'Phiên đăng nhập đã hết hạn.'
        : error != null
        ? 'Không tải được số dư Ví.'
        : null;

    return _WalletPanel(
      title: 'Ví PanelForge',
      highlight: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (notice != null)
            Text(notice, style: TextStyle(color: palette.muted))
          else ...[
            Text('Số dư hiện tại', style: TextStyle(color: palette.muted, fontSize: 13)),
            const SizedBox(height: 4),
            if (wallet == null && walletState?.isLoading == true)
              SizedBox.square(dimension: 24, child: CircularProgressIndicator(strokeWidth: 2, color: palette.action))
            else
              Text(wallet == null ? '—' : formatVnd(wallet.balanceVnd), style: ForgeText.tabular(fontSize: 32, color: palette.ink)),
          ],
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: !authed
                ? onLogin
                : sessionExpired
                ? () async {
                    await context.push<bool>('/login');
                    if (context.mounted) ref.read(walletNotifierProvider.notifier).refresh();
                  }
                : error != null
                ? () => ref.read(walletNotifierProvider.notifier).refresh()
                : onTopup,
            style: FilledButton.styleFrom(backgroundColor: palette.action, foregroundColor: palette.onAction),
            icon: const Icon(Icons.account_balance_wallet_outlined, size: 16),
            label: Text(!authed || sessionExpired ? 'Đăng nhập' : error != null ? 'Thử lại' : 'Nạp tiền'),
          ),
        ],
      ),
    );
  }
}

/// Liên kết cuối trang: Lịch sử giao dịch / Điều khoản thanh toán.
class _ShopLinks extends StatelessWidget {
  final VoidCallback onHistory;
  const _ShopLinks({required this.onHistory});

  @override
  Widget build(BuildContext context) {
    final palette = WebStudioColors.of(context);
    Widget link(String text, VoidCallback onTap) => InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        child: Row(
          children: [
            Expanded(
              child: Text(
                text,
                style: GoogleFonts.plusJakartaSans(fontSize: 15, fontWeight: FontWeight.w700, color: palette.ink),
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: palette.muted),
          ],
        ),
      ),
    );
    return Material(
      color: palette.panel,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: palette.border)),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          link('Lịch sử giao dịch', onHistory),
          Divider(height: 1, color: palette.border),
          link('Điều khoản thanh toán', () => _showTerms(context)),
        ],
      ),
    );
  }

  static void _showTerms(BuildContext context) {
    final palette = WebStudioColors.of(context);
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: palette.panel,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Điều khoản thanh toán',
              style: GoogleFonts.plusJakartaSans(fontSize: 18, fontWeight: FontWeight.w800, color: palette.ink),
            ),
            const SizedBox(height: 12),
            for (final line in const [
              'Giao dịch nạp Ví trên Android được xử lý an toàn qua Google Play Billing và cộng số dư tự động sau khi máy chủ xác thực.',
              'Số dư Ví dùng để mở khóa vĩnh viễn từng ấn bản ngôn ngữ trả phí (mua ngôn ngữ nào đọc ngôn ngữ đó).',
              'Giá ấn bản do Publisher quy định trên web; máy chủ luôn tính lại giá khi thanh toán.',
            ])
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  '• $line',
                  style: GoogleFonts.plusJakartaSans(fontSize: 14, color: palette.muted, height: 1.45),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
