import 'package:flutter/material.dart';
import '../design/pf_ui.dart';
import 'package:flutter/services.dart';
import '../models/api_dtos.dart';
import '../services/monetization_service.dart';

String _two(int v) => v.toString().padLeft(2, '0');

String formatTxTime(DateTime t) {
  final l = t.toLocal();
  return '${_two(l.day)}/${_two(l.month)}/${l.year} ${_two(l.hour)}:${_two(l.minute)}';
}

/// Lịch sử giao dịch Ví (dữ liệu `GET /api/wallet/me`): lọc theo tháng, tổng nạp / chi của tháng,
/// chạm một giao dịch để xem biên lai.
class WalletHistoryList extends StatefulWidget {
  final List<WalletTransactionDto> transactions;
  const WalletHistoryList({super.key, required this.transactions});

  @override
  State<WalletHistoryList> createState() => _WalletHistoryListState();
}

class _WalletHistoryListState extends State<WalletHistoryList> {
  /// null = tất cả; ngược lại (năm, tháng).
  (int, int)? _month;

  List<(int, int)> get _months {
    final set = <(int, int)>{
      for (final t in widget.transactions) (t.createdAt.toLocal().year, t.createdAt.toLocal().month),
    };
    return set.toList()..sort((a, b) => a.$1 != b.$1 ? b.$1.compareTo(a.$1) : b.$2.compareTo(a.$2));
  }

  @override
  Widget build(BuildContext context) {
    final list = [
      for (final t in widget.transactions)
        if (_month == null || (t.createdAt.toLocal().year, t.createdAt.toLocal().month) == _month) t,
    ]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final income = list.where((t) => t.amountVnd > 0).fold<int>(0, (a, t) => a + t.amountVnd);
    final spent = list.where((t) => t.amountVnd < 0).fold<int>(0, (a, t) => a - t.amountVnd);

    final c = context.pf;
    final amountStyle = PfText.titleMd.copyWith(fontFeatures: PfText.tabular);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PfChipBar(
          padding: EdgeInsets.zero,
          labels: ['Tất cả', for (final m in _months) 'Tháng ${m.$2}/${m.$1}'],
          selectedIndex: _month == null ? 0 : _months.indexOf(_month!) + 1,
          onChanged: (i) => setState(() => _month = i == 0 ? null : _months[i - 1]),
        ),
        const SizedBox(height: PfSpace.md),
        PfCard(
          padding: EdgeInsets.zero,
          child: PfCellGrid(
            ruleColor: c.pen,
            ruleWidth: PfStroke.panel,
            children: [
              PfInfoCell(label: 'Nạp vào', value: formatVnd(income), center: false, valueStyle: amountStyle),
              PfInfoCell(label: 'Đã chi', value: formatVnd(spent), center: false, valueStyle: amountStyle),
            ],
          ),
        ),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(vertical: PfSpace.sm),
            itemCount: list.length,
            separatorBuilder: (context, index) => Divider(color: c.outline, height: 1),
            itemBuilder: (context, index) => _TxRow(tx: list[index]),
          ),
        ),
      ],
    );
  }
}

class _TxRow extends StatelessWidget {
  final WalletTransactionDto tx;
  const _TxRow({required this.tx});

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    final isPositive = tx.amountVnd > 0;
    return InkWell(
      key: ValueKey('tx-${tx.id}'),
      onTap: () => showTransactionReceipt(context, tx),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            Icon(
              isPositive ? Icons.add_circle_outline_rounded : Icons.remove_circle_outline_rounded,
              color: isPositive ? c.successFg : c.accentText,
              size: 22,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tx.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: PfText.bodySm.copyWith(color: c.onSurface, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${formatTxTime(tx.createdAt)} • Sau GD: ${formatVnd(tx.balanceAfter)}',
                    style: PfText.labelMd.copyWith(color: c.onSurfaceMeta, fontFeatures: PfText.tabular),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              formatVnd(tx.amountVnd, showSign: true),
              style: PfText.bodySm.copyWith(
                color: isPositive ? c.successFg : c.onSurface,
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

/// Biên lai một giao dịch Ví: mã, loại, thời gian, số tiền, số dư sau giao dịch; sao chép mã để đối soát.
Future<void> showTransactionReceipt(BuildContext context, WalletTransactionDto tx) {
  final isPositive = tx.amountVnd > 0;
  final kind = isPositive ? 'Nạp vào Ví' : 'Thanh toán từ Ví';
  // Ưu tiên mã đơn (OrderCode) — đúng mã Backend dùng để đối soát; dữ liệu cũ không có thì dùng Id.
  final code = tx.orderCode.isNotEmpty ? tx.orderCode : tx.id;
  return showPfSheet<void>(
    context,
    title: 'Biên lai giao dịch',
    builder: (ctx) {
      final c = ctx.pf;
      Widget line(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: PfSpace.sm),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 2,
              child: Text(label, style: PfText.bodySm.copyWith(color: c.onSurfaceMeta)),
            ),
            Expanded(
              flex: 3,
              child: Text(
                value,
                textAlign: TextAlign.right,
                style: PfText.bodySm.copyWith(
                  color: c.onSurface,
                  fontWeight: FontWeight.w700,
                  fontFeatures: PfText.tabular,
                ),
              ),
            ),
          ],
        ),
      );
      return SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              formatVnd(tx.amountVnd, showSign: true),
              key: const ValueKey('receipt-amount'),
              style: PfText.displayLg.copyWith(
                color: isPositive ? c.successFg : c.onSurface,
                fontWeight: FontWeight.w800,
                fontFeatures: PfText.tabular,
              ),
            ),
            Divider(color: c.outline, height: PfSpace.xl),
            line('Nội dung', tx.title),
            line('Loại', kind),
            line('Thời gian', formatTxTime(tx.createdAt)),
            line('Số dư sau GD', formatVnd(tx.balanceAfter)),
            line('Mã giao dịch', code.isEmpty ? '—' : code),
            const SizedBox(height: PfSpace.md),
            if (code.isNotEmpty) ...[
              PfOutlineButton(
                expand: true,
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: code));
                  if (ctx.mounted) {
                    showPfToast(ctx, 'Đã sao chép mã giao dịch.');
                  }
                },
                icon: const Icon(Icons.copy_rounded, size: 18),
                label: 'Sao chép mã giao dịch',
              ),
              const SizedBox(height: PfSpace.sm),
              TextButton.icon(
                style: TextButton.styleFrom(foregroundColor: c.errorFg),
                onPressed: () async {
                  Navigator.of(ctx).pop();
                  if (context.mounted) {
                    await showTransactionDisputeDialog(context, code);
                  }
                },
                icon: const Icon(Icons.report_problem_outlined, size: 18),
                label: const Text('Báo lỗi / Đối soát giao dịch'),
              ),
            ],
          ],
        ),
      );
    },
  );
}

/// Hộp thoại gửi báo cáo lỗi giao dịch (`POST /api/wallet/transactions/{orderCode}/dispute`).
Future<void> showTransactionDisputeDialog(BuildContext context, String orderCode) async {
  final controller = TextEditingController();
  var submitting = false;

  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        title: const Text('Báo lỗi giao dịch'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Mã đơn: $orderCode',
              style: PfText.labelMd.copyWith(color: ctx.pf.accentText, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: controller,
              maxLines: 3,
              decoration: const InputDecoration(
                hintText: 'Mô tả vấn đề bạn gặp phải (vd: đã trừ tiền nhưng chưa cộng Ví)...',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: submitting ? null : () => Navigator.of(ctx).pop(), child: const Text('Huỷ')),
          FilledButton(
            onPressed: submitting
                ? null
                : () async {
                    final reason = controller.text.trim();
                    if (reason.length < 5) {
                      showPfToast(ctx, 'Vui lòng nhập mô tả tối thiểu 5 ký tự.');
                      return;
                    }
                    setState(() => submitting = true);
                    try {
                      final msg = await MonetizationService().reportTransactionIssue(
                        orderCode: orderCode,
                        reason: reason,
                      );
                      if (ctx.mounted) Navigator.of(ctx).pop();
                      if (context.mounted) {
                        showPfToast(context, msg);
                      }
                    } catch (e) {
                      setState(() => submitting = false);
                      if (ctx.mounted) {
                        showPfToast(ctx, 'Gửi báo lỗi thất bại: $e');
                      }
                    }
                  },
            child: submitting
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('Gửi yêu cầu'),
          ),
        ],
      ),
    ),
  );
  controller.dispose();
}
