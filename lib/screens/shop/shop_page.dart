import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../design/pf_ui.dart';
import '../../models/api_dtos.dart';
import '../../providers/api_providers.dart';
import '../../services/api_client.dart';
import '../../widgets/wallet_history.dart' show showTransactionReceipt;
import '../../widgets/wallet_topup_dialog.dart';

/// Tab Ví (M8): số dư + lối Lịch sử nạp / Truyện đã mua, hai ô tiền vào / tiền ra, khung Nạp tiền, khung Giao dịch gần đây.
/// Chỉ có Ví — không còn gói VIP.
class ShopPage extends ConsumerWidget {
  const ShopPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.pf;
    final authed = ref.watch(authStateProvider).isAuthenticated;
    final transactions = authed
        ? ref.watch(walletNotifierProvider).asData?.value.transactions ?? const <WalletTransactionDto>[]
        : const <WalletTransactionDto>[];
    return Scaffold(
      backgroundColor: c.surfaceContainer,
      appBar: const PfRootTopBar(title: 'Ví của bạn'),
      body: RefreshIndicator(
        onRefresh: () async {
          if (authed) await ref.read(walletNotifierProvider.notifier).refresh();
        },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(PfSpace.screenMargin, PfSpace.lg, PfSpace.screenMargin, PfSpace.xl),
          children: [
            const _Balance(),
            const SizedBox(height: PfSpace.lg),
            if (authed) ...[_MonthTotals(transactions: transactions), const SizedBox(height: PfSpace.lg)],
            const PfSectionCard(title: 'Nạp tiền vào Ví', child: WalletTopupDialog(embedded: true)),
            if (authed) ...[const SizedBox(height: PfSpace.lg), _RecentTransactions(transactions: transactions)],
            const SizedBox(height: PfSpace.lg),
            Text(
              'Mọi số tiền tính bằng VNĐ. Tiền trong Ví dùng để mở khóa tập trả phí.',
              textAlign: TextAlign.center,
              style: PfText.labelMd.copyWith(color: c.onSurfaceMeta),
            ),
          ],
        ),
      ),
    );
  }
}

/// Số dư + hai lối tắt.
class _Balance extends ConsumerWidget {
  const _Balance();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.pf;
    final authed = ref.watch(authStateProvider).isAuthenticated;
    final walletState = authed ? ref.watch(walletNotifierProvider) : null;
    final wallet = walletState?.asData?.value;
    final error = walletState?.error;
    final sessionExpired = error is ApiException && error.statusCode == 401;

    final Widget amount;
    if (!authed || sessionExpired) {
      amount = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            authed ? 'Phiên đăng nhập đã hết hạn.' : 'Đăng nhập để xem số dư Ví và nạp tiền.',
            style: PfText.bodySm.copyWith(color: c.onSurface),
          ),
          const SizedBox(height: PfSpace.sm),
          PfPrimaryButton(
            key: const ValueKey('wallet-login'),
            label: 'Đăng nhập',
            onPressed: () => context.push<bool>('/login?redirect=/wallet'),
          ),
        ],
      );
    } else if (wallet == null && error != null) {
      amount = Row(
        children: [
          Expanded(
            child: Text('Không tải được số dư Ví.', style: PfText.bodySm.copyWith(color: c.onSurface)),
          ),
          PfLinkButton(label: 'Thử lại', onPressed: () => ref.read(walletNotifierProvider.notifier).refresh()),
        ],
      );
    } else if (wallet == null) {
      amount = const PfSkeleton(width: 180, height: 40);
    } else {
      amount = Text(
        PfFormat.vnd(wallet.balanceVnd),
        key: const ValueKey('wallet-balance'),
        style: PfText.displayLg.copyWith(color: c.onSurface, fontWeight: FontWeight.w800, fontFeatures: PfText.tabular),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Số dư Ví', style: PfText.labelMd.copyWith(color: c.onSurfaceMeta)),
        const SizedBox(height: PfSpace.xs),
        amount,
        if (authed && !sessionExpired) ...[
          const SizedBox(height: PfSpace.md),
          Wrap(
            spacing: PfSpace.md,
            runSpacing: PfSpace.sm,
            children: [
              PfOutlineButton(
                key: const ValueKey('wallet-history-link'),
                label: 'Lịch sử nạp',
                compact: true,
                onPressed: () => context.push('/wallet/history'),
              ),
              PfOutlineButton(
                key: const ValueKey('wallet-purchased-link'),
                label: 'Truyện đã mua',
                compact: true,
                onPressed: () => context.push('/wallet/purchased'),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

/// Giao dịch của tháng gần nhất có phát sinh (chưa có thì tháng này), mới nhất trước.
({DateTime month, List<WalletTransactionDto> items}) _latestMonth(List<WalletTransactionDto> transactions) {
  final sorted = [...transactions]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  final month = sorted.isEmpty ? DateTime.now() : sorted.first.createdAt.toLocal();
  return (
    month: month,
    items: [
      for (final t in sorted)
        if (t.createdAt.toLocal() case final d when d.year == month.year && d.month == month.month) t,
    ],
  );
}

/// Hai ô "Tiền vào" / "Tiền ra" của tháng.
class _MonthTotals extends StatelessWidget {
  const _MonthTotals({required this.transactions});

  final List<WalletTransactionDto> transactions;

  @override
  Widget build(BuildContext context) {
    final (:month, :items) = _latestMonth(transactions);
    final income = items.where((t) => t.amountVnd > 0).fold<int>(0, (a, t) => a + t.amountVnd);
    final spent = items.where((t) => t.amountVnd < 0).fold<int>(0, (a, t) => a - t.amountVnd);
    final value = PfText.headlineLg.copyWith(fontWeight: FontWeight.w800, fontFeatures: PfText.tabular);
    return PfCard(
      key: const ValueKey('wallet-month-totals'),
      padding: EdgeInsets.zero,
      child: PfCellGrid(
        ruleColor: context.pf.pen,
        ruleWidth: PfStroke.panel,
        children: [
          PfInfoCell(
            label: 'Tiền vào ${month.month}/${month.year}',
            value: PfFormat.vnd(income),
            center: false,
            valueStyle: value,
          ),
          PfInfoCell(
            label: 'Tiền ra ${month.month}/${month.year}',
            value: PfFormat.vnd(spent),
            center: false,
            valueStyle: value,
          ),
        ],
      ),
    );
  }
}

/// Khung "Giao dịch gần đây": tối đa 5 giao dịch của tháng mới nhất.
class _RecentTransactions extends StatelessWidget {
  const _RecentTransactions({required this.transactions});

  final List<WalletTransactionDto> transactions;

  static const maxRows = 5;

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    final month = _latestMonth(transactions).items;
    return PfSectionCard(
      key: const ValueKey('wallet-recent'),
      title: 'Giao dịch gần đây',
      onAction: month.isEmpty ? null : () => context.push('/wallet/history'),
      padding: EdgeInsets.zero,
      child: month.isEmpty
          ? Padding(
              padding: const EdgeInsets.symmetric(horizontal: PfSpace.xl, vertical: 40),
              child: Text(
                'Chưa có giao dịch nào. Nạp tiền hoặc mở khóa tập sẽ hiện ở đây.',
                textAlign: TextAlign.center,
                style: PfText.bodySm.copyWith(color: c.onSurfaceMeta),
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, tx) in month.take(maxRows).indexed) ...[
                  if (i > 0) Divider(height: 1, thickness: 1, color: c.outline),
                  _TxRow(tx: tx),
                ],
              ],
            ),
    );
  }
}

class _TxRow extends StatelessWidget {
  const _TxRow({required this.tx});

  final WalletTransactionDto tx;

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    final positive = tx.amountVnd > 0;
    return InkWell(
      key: ValueKey('wallet-tx-${tx.id}'),
      onTap: () => showTransactionReceipt(context, tx),
      child: Container(
        constraints: const BoxConstraints(minHeight: 56),
        padding: const EdgeInsets.symmetric(horizontal: PfSpace.lg, vertical: PfSpace.sm),
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tx.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: PfText.bodySm.copyWith(color: c.onSurface),
                  ),
                  Text(
                    PfFormat.date(tx.createdAt.toLocal()),
                    style: PfText.labelMd.copyWith(color: c.onSurfaceMeta, fontFeatures: PfText.tabular),
                  ),
                ],
              ),
            ),
            const SizedBox(width: PfSpace.sm),
            Text(
              PfFormat.vnd(tx.amountVnd, signed: true),
              style: PfText.bodySm.copyWith(
                color: positive ? context.pf.successFg : c.onSurface,
                fontWeight: FontWeight.w700,
                fontFeatures: PfText.tabular,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
