import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../models/api_dtos.dart';
import '../../providers/api_providers.dart';
import '../../services/api_client.dart';
import '../../services/google_play_billing_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/vietqr_payment_panel.dart';
import '../../widgets/wallet_topup_dialog.dart';

class ShopPage extends ConsumerStatefulWidget {
  const ShopPage({super.key});

  @override
  ConsumerState<ShopPage> createState() => _ShopPageState();
}

class _ShopPageState extends ConsumerState<ShopPage> {
  static const _qrPresets = [20000, 50000, 100000, 200000];
  final _form = GlobalKey<FormState>();
  final _amount = TextEditingController();
  int? _preset = 50000;
  bool _isPurchasing = false;
  TopupResponse? _order;
  StreamSubscription<BillingEvent>? _billingSub;

  bool get _usePlay => GooglePlayBillingService.usesPlayForTopups;
  String? get _userId => ref.read(authStateProvider).user?.id;

  @override
  void initState() {
    super.initState();
    if (_usePlay) {
      _billingSub = ref.read(googlePlayBillingProvider).events.listen((_) {
        if (mounted && _isPurchasing) setState(() => _isPurchasing = false);
      });
    }
    Future.microtask(() {
      if (mounted && ref.read(authStateProvider).isAuthenticated) {
        unawaited(ref.read(walletNotifierProvider.notifier).refresh(silent: true));
      }
    });
  }

  @override
  void dispose() {
    _billingSub?.cancel();
    _amount.dispose();
    super.dispose();
  }

  Future<bool> _ensureLoggedIn({bool force = false}) async {
    if (!force && ref.read(authStateProvider).isAuthenticated) return true;
    await context.push<bool>('/login');
    if (!mounted || !ref.read(authStateProvider).isAuthenticated) return false;
    await _refresh();
    return mounted;
  }

  int? get _selectedAmount => _preset ?? int.tryParse(_amount.text);

  String? _validateAmount(String? _) {
    final amount = _selectedAmount;
    if (amount == null || amount < WalletTopupDialog.minTopupVnd || amount > WalletTopupDialog.maxTopupVnd) {
      return 'Nhập số tiền từ ${formatVnd(WalletTopupDialog.minTopupVnd)} đến ${formatVnd(WalletTopupDialog.maxTopupVnd)}.';
    }
    return null;
  }

  Future<void> _submit() async {
    if (_isPurchasing || !await _ensureLoggedIn() || !mounted || _isPurchasing) return;
    if (!_usePlay && !(_form.currentState?.validate() ?? false)) return;
    final amount = _selectedAmount;
    if (amount == null) return;

    FocusScope.of(context).unfocus();
    setState(() => _isPurchasing = true);
    final userId = _userId;
    var waitingForPlay = false;
    try {
      if (_usePlay) {
        waitingForPlay = await ref.read(googlePlayBillingProvider).buyTopupAmount(amount);
        if (!waitingForPlay && mounted && _userId == userId) {
          showPaymentErrorSnackBar(context, 'Gói nạp chưa sẵn sàng trên Google Play. Vui lòng thử lại.');
        }
        return;
      }
      final order = await ref
          .read(monetizationServiceProvider)
          .createVietQrOrder(purpose: PaymentPurpose.topup, amountVnd: amount);
      if (!mounted || _userId != userId) return;
      if (order.isCompleted) {
        await _onApproved(order.amountVnd, userId);
      } else {
        setState(() => _order = order);
      }
    } catch (error) {
      if (!mounted || _userId != userId) return;
      showPaymentErrorSnackBar(
        context,
        error is ApiException ? error.message : 'Không thể khởi tạo thanh toán. Vui lòng thử lại.',
      );
    } finally {
      if (mounted && _userId == userId && !waitingForPlay) setState(() => _isPurchasing = false);
    }
  }

  Future<void> _onApproved(int amount, String? userId) async {
    if (_userId != userId) return;
    await ref.read(walletNotifierProvider.notifier).refresh(silent: true);
    if (!mounted || _userId != userId) return;
    setState(() => _order = null);
    showPaymentSuccessSnackBar(context, 'Đã nạp ${formatVnd(amount)} vào Ví.');
  }

  Future<void> _openHistory() async {
    if (await _ensureLoggedIn() && mounted) {
      await WalletTopupDialog.show(context, initialTab: 1);
    }
  }

  Future<void> _refresh() async {
    if (ref.read(authStateProvider).isAuthenticated) {
      await ref.read(walletNotifierProvider.notifier).refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    final userId = ref.watch(authStateProvider.select((state) => state.user?.id));
    ref.listen(authStateProvider.select((state) => state.user?.id), (previous, next) {
      if (previous != next) {
        setState(() {
          _order = null;
          _isPurchasing = false;
        });
      }
    });

    final presets = _usePlay ? kTopupAmounts : _qrPresets;
    final order = _order;
    final outline = RoundedRectangleBorder(borderRadius: BorderRadius.circular(11));

    return Scaffold(
      backgroundColor: ForgeColors.bg,
      appBar: AppBar(
        title: Text('Ví PanelForge', style: ForgeText.heading(size: 32, color: ForgeColors.onMasthead)),
        backgroundColor: ForgeColors.masthead,
        foregroundColor: ForgeColors.onMasthead,
        surfaceTintColor: Colors.transparent,
        systemOverlayStyle: SystemUiOverlayStyle.light,
        toolbarHeight: 66,
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 24),
          children: [
            _BalanceCard(onLogin: () => _ensureLoggedIn(force: true), onRetry: _refresh),
            const SizedBox(height: 22),
            Text('Nạp tiền vào Ví', style: ForgeText.heading(size: 29)),
            const SizedBox(height: 12),
            if (order != null)
              DecoratedBox(
                decoration: BoxDecoration(color: ForgeColors.masthead, borderRadius: BorderRadius.circular(16)),
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: VietQrPaymentPanel(
                    key: ValueKey(order.orderId),
                    order: order,
                    title: 'Quét mã để nạp tiền',
                    onApproved: (status) => _onApproved(status.amountVnd, userId),
                    onCancel: () => setState(() => _order = null),
                  ),
                ),
              )
            else ...[
              for (var index = 0; index < presets.length; index += 2)
                Padding(
                  padding: const EdgeInsets.only(bottom: 9),
                  child: Row(
                    children: [
                      _presetButton(presets[index], outline),
                      const SizedBox(width: 10),
                      if (index + 1 < presets.length) _presetButton(presets[index + 1], outline) else const Spacer(),
                    ],
                  ),
                ),
              if (!_usePlay) ...[
                const SizedBox(height: 8),
                Text(
                  'Số tiền nạp',
                  style: TextStyle(fontWeight: FontWeight.w700, color: ForgeColors.text),
                ),
                const SizedBox(height: 8),
                Form(
                  key: _form,
                  child: TextFormField(
                    controller: _amount,
                    enabled: !_isPurchasing,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(8)],
                    validator: _validateAmount,
                    onChanged: (_) => setState(() => _preset = null),
                    onFieldSubmitted: (_) => _submit(),
                    decoration: InputDecoration(
                      hintText: 'Nhập số tiền (đ)',
                      filled: false,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(11)),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(11),
                        borderSide: BorderSide(color: ForgeColors.searchBorder),
                      ),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              FilledButton(
                onPressed: _isPurchasing ? null : _submit,
                style: FilledButton.styleFrom(
                  backgroundColor: ForgeColors.action,
                  foregroundColor: Colors.white,
                  shape: outline,
                  padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 12),
                ),
                child: Text(
                  _isPurchasing
                      ? 'Đang khởi tạo…'
                      : _usePlay
                      ? 'Nạp qua Google Play'
                      : 'Tạo mã VietQR',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                ),
              ),
            ],
            const SizedBox(height: 22),
            OutlinedButton(
              onPressed: _openHistory,
              style: OutlinedButton.styleFrom(
                foregroundColor: ForgeColors.text,
                side: BorderSide(color: ForgeColors.border),
                shape: outline,
                padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 14),
              ),
              child: Row(
                children: [
                  Expanded(child: Text('Lịch sử giao dịch', style: ForgeText.heading(size: 23))),
                  const Icon(Icons.chevron_right_rounded),
                ],
              ),
            ),
            TextButton(
              onPressed: () => _showTerms(context),
              child: Text('Điều khoản thanh toán', style: TextStyle(color: ForgeColors.textSoft)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _presetButton(int amount, OutlinedBorder shape) {
    final selected = _preset == amount;
    return Expanded(
      child: Semantics(
        selected: selected,
        child: OutlinedButton(
          onPressed: _isPurchasing
              ? null
              : () {
                  _amount.clear();
                  setState(() => _preset = amount);
                  _form.currentState?.validate();
                },
          style: OutlinedButton.styleFrom(
            backgroundColor: selected ? ForgeColors.action : null,
            foregroundColor: selected ? Colors.white : ForgeColors.text,
            side: BorderSide(color: selected ? ForgeColors.action : ForgeColors.searchBorder),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 14),
            shape: shape,
            textStyle: ForgeText.tabular(fontSize: 17),
          ),
          child: Text(formatVnd(amount)),
        ),
      ),
    );
  }

  void _showTerms(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: ForgeColors.surface,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Điều khoản thanh toán', style: ForgeText.heading(size: 26)),
              const SizedBox(height: 10),
              Text(
                _usePlay
                    ? 'Số dư cập nhật sau khi máy chủ xác thực giao dịch Google Play.'
                    : 'Số dư cập nhật sau khi giao dịch VietQR được xác nhận.',
              ),
              const SizedBox(height: 8),
              const Text('Số dư dùng để mở khóa từng ấn bản trả phí. Giá ấn bản do nhà phát hành quy định.'),
            ],
          ),
        ),
      ),
    );
  }
}

class _BalanceCard extends ConsumerWidget {
  final VoidCallback onLogin;
  final VoidCallback onRetry;
  const _BalanceCard({required this.onLogin, required this.onRetry});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authed = ref.watch(authStateProvider).isAuthenticated;
    final wallet = authed ? ref.watch(walletNotifierProvider) : null;
    final error = wallet?.error;
    final authExpired = error is ApiException && error.statusCode == 401;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: ForgeColors.isDark ? ForgeColors.chip : const Color(0xFFF7E7D5),
        borderRadius: BorderRadius.circular(15),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Số dư hiện tại', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                const SizedBox(height: 5),
                if (!authed || authExpired) ...[
                  Text(
                    authExpired ? 'Phiên đăng nhập đã hết hạn.' : 'Đăng nhập để xem số dư Ví và nạp tiền.',
                    style: TextStyle(color: ForgeColors.textSoft),
                  ),
                  TextButton(onPressed: onLogin, child: const Text('Đăng nhập')),
                ] else if (wallet?.asData case final snapshot?)
                  Text(formatVnd(snapshot.value.balanceVnd), style: ForgeText.heading(size: 39))
                else if (wallet?.isLoading == true)
                  const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: LinearProgressIndicator())
                else ...[
                  const Text('Không tải được số dư Ví.'),
                  TextButton(onPressed: onRetry, child: const Text('Thử lại')),
                ],
              ],
            ),
          ),
          const SizedBox(width: 10),
          Icon(Icons.account_balance_wallet_outlined, size: 52, color: ForgeColors.actionText.withValues(alpha: 0.65)),
        ],
      ),
    );
  }
}
