import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../design/pf_ui.dart';
import '../../models/wallet_models.dart';
import '../../navigation/read_guard.dart';
import '../../providers/api_providers.dart';
import '../../providers/notification_providers.dart';
import '../../services/monetization_service.dart';
import '../wallet/wallet_history_page.dart' show resumeWalletOrder;

/// M12 "Thông báo": Đọc hết; chip Tất cả / Tập mới / Giao dịch / Hệ thống có số đếm; Chỉ chưa đọc; nhóm theo ngày.
class NotificationsPage extends ConsumerStatefulWidget {
  const NotificationsPage({super.key, this.now});

  /// Mốc "bây giờ" cố định cho test / ảnh chụp.
  final DateTime? now;

  @override
  ConsumerState<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends ConsumerState<NotificationsPage> {
  /// null = Tất cả.
  NoticeCategory? _category;
  bool _unreadOnly = false;

  Future<void> _open(ReaderNotice n) async {
    await markNoticesRead(ref, [n]);
    if (!mounted) return;
    if (n.series != null) {
      context.push('/series/${n.series!.id}');
    } else if (n.order != null) {
      final order = n.order!;
      if (order.canResume) {
        await resumeWalletOrder(context, ref, order);
      } else {
        context.push('/wallet/history');
      }
    } else if (n.server case final server?) {
      if (server.seriesId != null && server.chapterId != null) {
        await openReaderGuarded(context, ref, server.seriesId!, server.chapterId!);
      } else if (server.seriesId != null) {
        context.push('/series/${server.seriesId}');
      } else if (server.orderCode != null) {
        context.push('/wallet/history');
      }
    }
  }

  Future<void> _refresh() async {
    ref.invalidate(walletOrdersProvider);
    await ref.read(notificationsProvider.notifier).refresh();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    final feed = ref.watch(noticeFeedProvider);
    final signedIn = ref.watch(authStateProvider.select((a) => a.isAuthenticated));
    final serverFailed = signedIn && ref.watch(notificationsProvider).hasError;
    final anyUnread = feed.any((n) => n.unread);
    final visible = [
      for (final n in feed)
        if ((_category == null || n.category == _category) && (!_unreadOnly || n.unread)) n,
    ];
    final now = widget.now ?? DateTime.now();

    return Scaffold(
      backgroundColor: c.surface,
      appBar: PfRootTopBar(
        title: 'Thông báo',
        actions: [
          PfLinkButton(
            key: const ValueKey('notices-read-all'),
            label: 'Đọc hết',
            onPressed: anyUnread ? () => markNoticesRead(ref, feed) : null,
          ),
          IconButton(
            key: const ValueKey('notices-settings'),
            tooltip: 'Cài đặt thông báo',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => context.push('/notifications/settings'),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          padding: const EdgeInsets.only(bottom: PfSpace.xl),
          children: [
            const SizedBox(height: PfSpace.md),
            PfChipBar(
              labels: ['Tất cả', for (final cat in NoticeCategory.values) cat.label],
              counts: [
                feed.length,
                for (final cat in NoticeCategory.values) feed.where((n) => n.category == cat).length,
              ],
              selectedIndex: _category == null ? 0 : _category!.index + 1,
              onChanged: (i) => setState(() => _category = i == 0 ? null : NoticeCategory.values[i - 1]),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: PfSpace.screenMargin),
              child: Row(
                children: [
                  Expanded(
                    child: Text('Chỉ chưa đọc', style: PfText.bodySm.copyWith(color: c.onSurface)),
                  ),
                  Switch(
                    key: const ValueKey('notices-unread-only'),
                    value: _unreadOnly,
                    onChanged: (v) => setState(() => _unreadOnly = v),
                  ),
                ],
              ),
            ),
            if (!signedIn)
              Padding(
                padding: const EdgeInsets.fromLTRB(PfSpace.screenMargin, 0, PfSpace.screenMargin, PfSpace.md),
                child: PfStatusStrip(
                  message: 'Đăng nhập để nhận thông báo Ví và hệ thống.',
                  tone: PfTone.info,
                  action: PfLinkButton(
                    label: 'Đăng nhập',
                    onPressed: () => context.push('/login?redirect=/notifications'),
                  ),
                ),
              ),
            if (serverFailed)
              Padding(
                padding: const EdgeInsets.fromLTRB(PfSpace.screenMargin, 0, PfSpace.screenMargin, PfSpace.md),
                child: PfStatusStrip(
                  message: 'Không tải được thông báo hệ thống.',
                  tone: PfTone.warning,
                  action: PfLinkButton(label: 'Thử lại', onPressed: _refresh),
                ),
              ),
            if (visible.isEmpty)
              Padding(
                padding: const EdgeInsets.all(PfSpace.xl),
                child: Text(
                  feed.isEmpty
                      ? 'Chưa có thông báo. Theo dõi truyện để nhận tin tập mới.'
                      : 'Không có thông báo phù hợp.',
                  textAlign: TextAlign.center,
                  style: PfText.bodySm.copyWith(color: c.onSurfaceMeta),
                ),
              )
            else
              for (final (heading, group) in _groupByDay(visible, now)) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    PfSpace.screenMargin,
                    PfSpace.md,
                    PfSpace.screenMargin,
                    PfSpace.sm,
                  ),
                  child: Text(heading, style: PfText.labelSm.copyWith(color: c.onSurfaceMeta, letterSpacing: 0.8)),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: PfSpace.screenMargin),
                  child: PfDividedCard(
                    horizontalPadding: 0,
                    children: [for (final n in group) _NoticeTile(notice: n, now: now, onTap: () => _open(n))],
                  ),
                ),
              ],
          ],
        ),
      ),
    );
  }

  List<(String, List<ReaderNotice>)> _groupByDay(List<ReaderNotice> items, DateTime now) {
    final groups = <String, List<ReaderNotice>>{};
    for (final n in items) {
      groups.putIfAbsent(PfFormat.dayHeading(n.at, now: now), () => []).add(n);
    }
    return [for (final e in groups.entries) (e.key, e.value)];
  }
}

class _NoticeTile extends StatelessWidget {
  const _NoticeTile({required this.notice, required this.now, required this.onTap});

  final ReaderNotice notice;
  final DateTime now;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    final (IconData icon, Color tint) = switch (notice.category) {
      NoticeCategory.newEpisode => (Icons.menu_book_rounded, PfColors.accent),
      NoticeCategory.transaction => (
        Icons.payments_outlined,
        notice.order?.status == WalletOrderStatus.rejected ? context.pf.errorFg : context.pf.successFg,
      ),
      NoticeCategory.system => (Icons.campaign_outlined, c.onSurfaceMeta),
    };
    return InkWell(
      key: ValueKey('notice-${notice.id}'),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: PfSpace.lg, vertical: PfSpace.md),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(color: tint.withValues(alpha: 0.12), shape: BoxShape.circle),
              child: Icon(icon, size: 18, color: tint),
            ),
            const SizedBox(width: PfSpace.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    notice.message,
                    style: PfText.bodySm.copyWith(
                      color: c.onSurface,
                      fontWeight: notice.unread ? FontWeight.w600 : FontWeight.w400,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    PfFormat.ago(notice.at, now: now),
                    style: PfText.labelMd.copyWith(color: c.onSurfaceMeta),
                  ),
                ],
              ),
            ),
            if (notice.unread)
              Padding(
                padding: const EdgeInsets.only(left: PfSpace.sm, top: 6),
                child: Container(
                  key: ValueKey('notice-unread-${notice.id}'),
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(color: PfColors.accent, shape: BoxShape.circle),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
