import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../design/pf_ui.dart';
import '../../models/api_dtos.dart';
import '../../providers/api_providers.dart';
import '../../services/api_client.dart';
import '../../widgets/wallet_history.dart' show showTransactionReceipt;
import '../../widgets/wallet_topup_dialog.dart';

/// Tab Ví (M8): sân khấu số dư + lối Lịch sử nạp / Truyện đã mua, thẻ Nạp tiền, thẻ Giao dịch gần đây.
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
      backgroundColor: c.surface,
      body: RefreshIndicator(
        onRefresh: () async {
          if (authed) await ref.read(walletNotifierProvider.notifier).refresh();
        },
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            const _BalanceStage(),
            Padding(
              padding: const EdgeInsets.fromLTRB(PfSpace.screenMargin, PfSpace.lg, PfSpace.screenMargin, PfSpace.xl),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PfCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Semantics(
                          header: true,
                          child: Text('Nạp tiền vào Ví', style: PfText.headlineLg.copyWith(color: c.onSurface)),
                        ),
                        const SizedBox(height: PfSpace.md),
                        const WalletTopupDialog(embedded: true),
                      ],
                    ),
                  ),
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
          ],
        ),
      ),
    );
  }
}

/// Sân khấu than chì 200px: số dư + hai lối tắt.
class _BalanceStage extends ConsumerWidget {
  const _BalanceStage();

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
            style: PfText.bodySm.copyWith(color: PfColors.onStage),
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
            child: Text('Không tải được số dư Ví.', style: PfText.bodySm.copyWith(color: PfColors.onStage)),
          ),
          PfLinkButton(
            label: 'Thử lại',
            foreground: PfColors.onStage,
            onPressed: () => ref.read(walletNotifierProvider.notifier).refresh(),
          ),
        ],
      );
    } else if (wallet == null) {
      amount = const PfSkeleton(width: 180, height: 40);
    } else {
      amount = Text(
        PfFormat.vnd(wallet.balanceVnd),
        key: const ValueKey('wallet-balance'),
        style: PfText.displayLg.copyWith(color: PfColors.onStage, fontFeatures: PfText.tabular),
      );
    }

    return Container(
      color: c.stageStart,
      constraints: BoxConstraints(minHeight: 200 + MediaQuery.paddingOf(context).top),
      padding: EdgeInsets.fromLTRB(
        PfSpace.screenMargin,
        MediaQuery.paddingOf(context).top + PfSpace.lg,
        PfSpace.screenMargin,
        PfSpace.lg,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          Text('Số dư Ví', style: PfText.labelMd.copyWith(color: PfColors.onStageMeta)),
          const SizedBox(height: PfSpace.xs),
          amount,
          if (authed && !sessionExpired) ...[
            const SizedBox(height: PfSpace.md),
            Wrap(
              spacing: PfSpace.lg,
              children: [
                PfLinkButton(
                  key: const ValueKey('wallet-history-link'),
                  label: 'Lịch sử nạp ›',
                  foreground: PfColors.onStage,
                  onPressed: () => context.push('/wallet/history'),
                ),
                PfLinkButton(
                  key: const ValueKey('wallet-purchased-link'),
                  label: 'Truyện đã mua ›',
                  foreground: PfColors.onStage,
                  onPressed: () => context.push('/wallet/purchased'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Thẻ "Giao dịch gần đây": tháng mới nhất, tổng nạp / chi và tối đa 5 giao dịch.
class _RecentTransactions extends StatelessWidget {
  const _RecentTransactions({required this.transactions});

  final List<WalletTransactionDto> transactions;

  static const maxRows = 5;

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    final sorted = [...transactions]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final latest = sorted.isEmpty ? null : sorted.first.createdAt.toLocal();
    final month = latest == null
        ? const <WalletTransactionDto>[]
        : sorted.where((t) {
            final d = t.createdAt.toLocal();
            return d.year == latest.year && d.month == latest.month;
          }).toList();
    final income = month.where((t) => t.amountVnd > 0).fold<int>(0, (a, t) => a + t.amountVnd);
    final spent = month.where((t) => t.amountVnd < 0).fold<int>(0, (a, t) => a - t.amountVnd);

    return PfSectionCard(
      key: const ValueKey('wallet-recent'),
      title: 'Giao dịch gần đây',
      onAction: sorted.isEmpty ? null : () => context.push('/wallet/history'),
      child: sorted.isEmpty
          ? Text(
              'Chưa có giao dịch nào. Nạp tiền hoặc mở khóa tập sẽ hiện ở đây.',
              style: PfText.bodySm.copyWith(color: c.onSurfaceMeta),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Text(
                      'Tháng ${latest!.month}',
                      style: PfText.labelMd.copyWith(color: c.onSurface, fontWeight: FontWeight.w700),
                    ),
                    const Spacer(),
                    Text(
                      'Nạp vào ${PfFormat.vnd(income, signed: true)}  ·  Đã chi ${PfFormat.vnd(-spent)}',
                      style: PfText.labelMd.copyWith(color: c.onSurfaceMeta, fontFeatures: PfText.tabular),
                    ),
                  ],
                ),
                const SizedBox(height: PfSpace.xs),
                for (final tx in month.take(maxRows)) _TxRow(tx: tx),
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
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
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
