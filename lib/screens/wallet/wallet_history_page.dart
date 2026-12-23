import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../design/pf_ui.dart';
import '../../models/wallet_models.dart';
import '../../providers/api_providers.dart';
import '../../services/api_client.dart';
import '../../services/monetization_service.dart';
import '../../services/preferences_service.dart';
import '../../widgets/vietqr_payment_panel.dart';

/// Mở lại M9 cho một đơn VietQR đang chờ (dùng ở M10 và M12).
Future<void> resumeWalletOrder(BuildContext context, WidgetRef ref, WalletOrder order) async {
  final userId = ref.read(authStateProvider).user?.id;
  // Đơn tạo trên máy này còn đủ tên ngân hàng; server chỉ trả mã BIN.
  final local = userId == null ? null : PreferencesService.getPendingTopup(userId);
  final topup = local != null && local.orderId == order.orderCode ? local : order.toTopupResponse();
  await showVietQrSheet(
    context,
    order: topup,
    onApproved: (status) async {
      if (userId != null) await PreferencesService.clearPendingTopup(userId, order.orderCode);
      await ref.read(walletNotifierProvider.notifier).refresh(silent: true);
      ref.invalidate(walletOrdersProvider);
      if (context.mounted) showPfToast(context, 'Nạp thành công +${PfFormat.vnd(status.amountVnd)} vào Ví');
    },
    onRejectedOrExpired: (_) => ref.invalidate(walletOrdersProvider),
    onCancel: () {
      if (userId != null) PreferencesService.clearPendingTopup(userId, order.orderCode);
    },
  );
}

/// Bộ lọc M10: Tất cả + 4 trạng thái + Hoàn tiền.
enum WalletOrderFilter {
  all('Tất cả'),
  pending('Chờ thanh toán'),
  approved('Thành công'),
  rejected('Bị từ chối'),
  expired('Hết hạn'),
  refund('Hoàn tiền');

  const WalletOrderFilter(this.label);
  final String label;

  bool matches(WalletOrder o) => switch (this) {
    all => true,
    pending => o.status == WalletOrderStatus.pending,
    approved => o.status == WalletOrderStatus.approved && !o.isRefund,
    rejected => o.status == WalletOrderStatus.rejected,
    expired => o.status == WalletOrderStatus.expired,
    refund => o.isRefund,
  };
}

/// M10 "Lịch sử nạp": tổng đã nạp trong năm, đơn đang chờ, lọc theo trạng thái; chạm đơn chờ → mở lại M9.
class WalletHistoryPage extends ConsumerStatefulWidget {
  const WalletHistoryPage({super.key, this.now});

  final DateTime? now;

  @override
  ConsumerState<WalletHistoryPage> createState() => _WalletHistoryPageState();
}

class _WalletHistoryPageState extends ConsumerState<WalletHistoryPage> {
  WalletOrderFilter _filter = WalletOrderFilter.all;

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    final orders = ref.watch(walletOrdersProvider);
    return Scaffold(
      backgroundColor: c.surface,
      appBar: const PfPushedTopBar(title: 'Lịch sử nạp'),
      body: orders.when(
        loading: () => const Padding(
          padding: EdgeInsets.all(PfSpace.screenMargin),
          child: Column(
            children: [
              PfSkeleton(height: 96),
              SizedBox(height: PfSpace.md),
              PfSkeleton(height: 240),
            ],
          ),
        ),
        error: (e, _) => Padding(
          padding: const EdgeInsets.all(PfSpace.screenMargin),
          child: e is ApiException && e.statusCode == 404
              ? const PfMessageCard(
                  icon: Icons.update_rounded,
                  title: 'Máy chủ chưa hỗ trợ lịch sử nạp',
                  message: 'Tính năng sẽ có khi máy chủ được cập nhật.',
                  tone: PfTone.info,
                )
              : PfMessageCard.loadError(onAction: () => ref.invalidate(walletOrdersProvider)),
        ),
        data: (all) => _buildList(context, all),
      ),
    );
  }

  Widget _buildList(BuildContext context, List<WalletOrder> all) {
    final c = context.pf;
    final year = (widget.now ?? DateTime.now()).year;
    final topupYear = all
        .where((o) => o.status == WalletOrderStatus.approved && (o.confirmedAt ?? o.createdAt).toLocal().year == year)
        .fold<int>(0, (sum, o) => sum + o.amountVnd);
    final pendingCount = all.where(WalletOrderFilter.pending.matches).length;
    final visible = all.where(_filter.matches).toList();
    return RefreshIndicator(
      onRefresh: () => ref.refresh(walletOrdersProvider.future),
      child: ListView(
        padding: const EdgeInsets.only(bottom: PfSpace.xl),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(PfSpace.screenMargin, PfSpace.md, PfSpace.screenMargin, PfSpace.md),
            child: Container(
              key: const ValueKey('orders-summary'),
              padding: const EdgeInsets.all(PfSpace.lg),
              decoration: BoxDecoration(color: c.stageStart, borderRadius: BorderRadius.circular(PfRadius.card)),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Tổng đã nạp $year', style: PfText.labelMd.copyWith(color: PfColors.onStageMeta)),
                        Text(
                          PfFormat.vnd(topupYear),
                          style: PfText.headlineLg.copyWith(color: PfColors.onStage, fontFeatures: PfText.tabular),
                        ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text('Đơn đang chờ', style: PfText.labelMd.copyWith(color: PfColors.onStageMeta)),
                      Text(
                        '$pendingCount',
                        style: PfText.headlineLg.copyWith(color: PfColors.onStage, fontFeatures: PfText.tabular),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          PfChipBar(
            labels: [for (final f in WalletOrderFilter.values) f.label],
            counts: [for (final f in WalletOrderFilter.values) all.where(f.matches).length],
            selectedIndex: _filter.index,
            onChanged: (i) => setState(() => _filter = WalletOrderFilter.values[i]),
          ),
          const SizedBox(height: PfSpace.md),
          if (visible.isEmpty)
            Padding(
              padding: const EdgeInsets.all(PfSpace.screenMargin),
              child: Text(
                all.isEmpty ? 'Bạn chưa có đơn nạp nào.' : 'Không có đơn ở trạng thái này.',
                textAlign: TextAlign.center,
                style: PfText.bodySm.copyWith(color: c.onSurfaceMeta),
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: PfSpace.screenMargin),
              child: PfDividedCard(
                horizontalPadding: 0,
                children: [
                  for (final o in visible)
                    _OrderRow(order: o, onTap: o.canResume ? () => resumeWalletOrder(context, ref, o) : null),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _OrderRow extends StatelessWidget {
  const _OrderRow({required this.order, this.onTap});

  final WalletOrder order;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    final t = order.createdAt.toLocal();
    final (Color statusColor, bool credited) = switch (order.status) {
      WalletOrderStatus.approved => (context.pf.successFg, true),
      WalletOrderStatus.pending => (context.pf.warningFg, false),
      WalletOrderStatus.rejected => (context.pf.errorFg, false),
      WalletOrderStatus.expired => (c.onSurfaceMeta, false),
    };
    return InkWell(
      key: ValueKey('order-${order.orderCode}'),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: PfSpace.lg, vertical: PfSpace.md),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    order.orderCode,
                    style: PfText.bodySm.copyWith(
                      color: c.onSurface,
                      fontWeight: FontWeight.w600,
                      fontFeatures: PfText.tabular,
                    ),
                  ),
                  Text(
                    '${PfFormat.dayMonth(t)} ${PfFormat.time(t)} · ${order.channelLabel}',
                    style: PfText.labelMd.copyWith(color: c.onSurfaceMeta, fontFeatures: PfText.tabular),
                  ),
                  if (order.status == WalletOrderStatus.rejected && (order.rejectionReason?.isNotEmpty ?? false))
                    Text(order.rejectionReason!, style: PfText.labelMd.copyWith(color: context.pf.errorFg)),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  credited ? PfFormat.vnd(order.amountVnd, signed: true) : PfFormat.vnd(order.amountVnd),
                  style: PfText.bodySm.copyWith(
                    color: credited ? context.pf.successFg : c.onSurface,
                    fontWeight: FontWeight.w700,
                    fontFeatures: PfText.tabular,
                  ),
                ),
                Text(order.statusLabel, style: PfText.labelMd.copyWith(color: statusColor)),
              ],
            ),
            if (onTap != null) ...[
              const SizedBox(width: PfSpace.xs),
              Icon(Icons.chevron_right_rounded, color: c.onSurfaceMeta),
            ],
          ],
        ),
      ),
    );
  }
}
