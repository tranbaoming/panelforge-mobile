import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/comic_model.dart';
import '../models/notification_model.dart';
import '../services/notification_service.dart';
import '../design/pf_ui.dart';
import '../models/wallet_models.dart';
import '../services/monetization_service.dart';
import '../services/preferences_service.dart';
import 'api_providers.dart';
import 'catalog_providers.dart';

final notificationServiceProvider = Provider<NotificationService>(
  (ref) => NotificationService(ref.watch(apiClientProvider)),
);

/// Thông báo của người dùng đang đăng nhập. Khách → [NotificationPage.empty], không gọi API.
/// Tự tải lại khi đăng nhập / đăng xuất. Tắt retry tự động để hiện lỗi ngay khi mất mạng (TASK-437).
final notificationsProvider = AsyncNotifierProvider<NotificationsNotifier, NotificationPage>(
  NotificationsNotifier.new,
  retry: (_, _) => null,
);

/// Số thông báo chưa đọc cho chấm đỏ trên chuông (0 khi chưa tải được).
final unreadNotificationCountProvider = Provider<int>(
  (ref) => ref.watch(notificationsProvider).asData?.value.unreadCount ?? 0,
);

class NotificationsNotifier extends AsyncNotifier<NotificationPage> {
  NotificationService get _service => ref.read(notificationServiceProvider);

  @override
  Future<NotificationPage> build() async {
    final signedIn = ref.watch(authStateProvider.select((a) => a.isAuthenticated));
    if (!signedIn) return NotificationPage.empty;
    return _service.getMine();
  }

  Future<void> refresh() async {
    ref.invalidateSelf();
    await future;
  }

  /// Đánh dấu một thông báo đã đọc: cập nhật ngay trên màn hình, rồi báo server.
  Future<void> markRead(String id) async {
    final page = state.asData?.value;
    if (page == null) return;
    final target = page.items.where((n) => n.id == id).firstOrNull;
    if (target == null || target.isRead) return;
    final now = DateTime.now();
    state = AsyncData(
      NotificationPage(
        items: [for (final n in page.items) n.id == id ? n.markedRead(now) : n],
        totalCount: page.totalCount,
        unreadCount: (page.unreadCount - 1).clamp(0, page.totalCount),
      ),
    );
    try {
      await _service.markRead(id);
    } catch (_) {
      state = AsyncData(page);
      rethrow;
    }
  }

  Future<void> markAllRead() async {
    final page = state.asData?.value;
    if (page == null || page.unreadCount == 0) return;
    final now = DateTime.now();
    state = AsyncData(
      NotificationPage(
        items: [for (final n in page.items) n.markedRead(now)],
        totalCount: page.totalCount,
        unreadCount: 0,
      ),
    );
    try {
      await _service.markAllRead();
    } catch (_) {
      state = AsyncData(page);
      rethrow;
    }
  }
}

/// Bộ truyện đang theo dõi có chương phát hành sau lần cuối độc giả xem (tính tại máy từ catalog thật).
/// Backend chưa gửi thông báo cho độc giả nên app tự so `latestPublishedAt` với mốc đã xem.
final followUpdatesProvider = NotifierProvider<FollowUpdatesNotifier, List<SeriesItem>>(FollowUpdatesNotifier.new);

class FollowUpdatesNotifier extends Notifier<List<SeriesItem>> {
  @override
  List<SeriesItem> build() {
    final catalog = ref.watch(catalogSeriesProvider).asData?.value ?? const <SeriesItem>[];
    return _compute(catalog, ref.watch(notificationPrefsProvider));
  }

  List<SeriesItem> _compute(List<SeriesItem> catalog, NotificationPrefs prefs) {
    final follows = PreferencesService.getFollows();
    if (follows.isEmpty || !prefs.newEpisodes) return const [];
    final seen = PreferencesService.getFollowSeenAt();
    final now = DateTime.now();
    final updates = <SeriesItem>[];
    for (final s in catalog) {
      if (!follows.contains(s.id) || !prefs.allowsSeries(s.id)) continue;
      final seenAt = seen[s.id];
      if (seenAt == null) {
        // Theo dõi từ trước khi có tính năng này: lấy mốc hiện tại, không báo dồn chương cũ.
        PreferencesService.setFollowSeenAt(s.id, now);
        continue;
      }
      final latest = s.latestPublishedAt;
      if (latest != null && latest.isAfter(seenAt)) updates.add(s);
    }
    updates.sort((a, b) => b.latestPublishedAt!.compareTo(a.latestPublishedAt!));
    return updates;
  }

  /// Độc giả đã xem bộ truyện (mở trang chi tiết / chạm thông báo) → bỏ khỏi danh sách.
  Future<void> markSeen(String seriesId) async {
    await PreferencesService.setFollowSeenAt(seriesId, DateTime.now());
    state = state.where((s) => s.id != seriesId).toList();
  }

  /// Gọi lại sau khi bật / tắt theo dõi.
  void recompute() =>
      state = _compute(ref.read(catalogSeriesProvider).asData?.value ?? const [], ref.read(notificationPrefsProvider));
}

/// Tổng số trên chuông và tab Thông báo: mục chưa đọc của feed M12 (theo tùy chọn M18).
final bellBadgeCountProvider = Provider<int>((ref) => ref.watch(noticeFeedProvider).where((n) => n.unread).length);

/// Tùy chọn thông báo M18 (lưu trên máy, TASK-43 sẽ đưa lên máy chủ).
final notificationPrefsProvider = NotifierProvider<NotificationPrefsNotifier, NotificationPrefs>(
  NotificationPrefsNotifier.new,
);

class NotificationPrefsNotifier extends Notifier<NotificationPrefs> {
  @override
  NotificationPrefs build() => PreferencesService.getNotificationPrefs();

  Future<void> update(NotificationPrefs Function(NotificationPrefs) change) async {
    state = change(state);
    await PreferencesService.setNotificationPrefs(state);
  }

  Future<void> setSeriesMuted(String seriesId, bool muted) => update(
    (p) =>
        p.copyWith(mutedSeriesIds: muted ? {...p.mutedSeriesIds, seriesId} : ({...p.mutedSeriesIds}..remove(seriesId))),
  );
}

/// Thông báo Ví (mã đơn:trạng thái) đã đọc — máy chủ chưa lưu trạng thái đọc cho loại này (TASK-43).
final walletNoticeSeenProvider = NotifierProvider<WalletNoticeSeenNotifier, Set<String>>(WalletNoticeSeenNotifier.new);

class WalletNoticeSeenNotifier extends Notifier<Set<String>> {
  @override
  Set<String> build() => PreferencesService.getSeenWalletNotices();

  Future<void> markSeen(Iterable<String> keys) async {
    final fresh = keys.where((k) => !state.contains(k)).toList();
    if (fresh.isEmpty) return;
    state = {...state, ...fresh};
    await PreferencesService.addSeenWalletNotices(fresh);
  }
}

/// Nhóm lọc ở M12.
enum NoticeCategory {
  newEpisode('Tập mới'),
  transaction('Giao dịch'),
  system('Hệ thống');

  const NoticeCategory(this.label);
  final String label;
}

/// Một mục ở M12, gộp từ: bộ đang theo dõi có tập mới, đơn nạp Ví, thông báo máy chủ.
class ReaderNotice {
  final String id;
  final NoticeCategory category;
  final String message;
  final DateTime at;
  final bool unread;
  final SeriesItem? series;
  final WalletOrder? order;
  final AppNotification? server;

  const ReaderNotice({
    required this.id,
    required this.category,
    required this.message,
    required this.at,
    required this.unread,
    this.series,
    this.order,
    this.server,
  });

  /// Khóa đã đọc của thông báo Ví.
  static String walletKey(WalletOrder o) => '${o.orderCode}:${o.status.name}';
}

/// Câu thông báo cho một đơn nạp.
String walletNoticeMessage(WalletOrder o) {
  final amount = PfFormat.vnd(o.amountVnd);
  final reason = o.rejectionReason?.trim();
  final why = reason == null || reason.isEmpty ? '' : ' · lý do: $reason';
  if (o.isRefund) return 'Admin đã hoàn $amount vào Ví$why.';
  return switch (o.status) {
    WalletOrderStatus.pending => 'Đơn nạp ${o.orderCode} ($amount) đang chờ thanh toán.',
    WalletOrderStatus.approved => 'Nạp thành công $amount vào Ví · đơn ${o.orderCode}.',
    WalletOrderStatus.rejected => 'Đơn nạp ${o.orderCode} ($amount) bị từ chối$why.',
    WalletOrderStatus.expired => 'Đơn nạp ${o.orderCode} ($amount) đã hết hạn.',
  };
}

/// Khoảng thời gian feed M12 giữ lại tập mới đã đọc và đơn nạp.
const noticeWindow = Duration(days: 30);

/// Feed M12 sắp xếp mới nhất trước; mỗi nhóm tôn trọng công tắc tương ứng ở M18.
final noticeFeedProvider = Provider<List<ReaderNotice>>((ref) {
  final prefs = ref.watch(notificationPrefsProvider);
  final signedIn = ref.watch(authStateProvider.select((a) => a.isAuthenticated));
  final since = DateTime.now().subtract(noticeWindow);
  final items = <ReaderNotice>[];

  if (prefs.newEpisodes) {
    final unreadIds = {for (final s in ref.watch(followUpdatesProvider)) s.id};
    final follows = PreferencesService.getFollows();
    for (final s in ref.watch(catalogSeriesProvider).asData?.value ?? const <SeriesItem>[]) {
      final latest = s.latestPublishedAt;
      if (!follows.contains(s.id) || !prefs.allowsSeries(s.id) || latest == null || latest.isBefore(since)) continue;
      items.add(
        ReaderNotice(
          id: 'ep-${s.id}',
          category: NoticeCategory.newEpisode,
          message: '${s.title} vừa ra tập mới.',
          at: latest.toLocal(),
          unread: unreadIds.contains(s.id),
          series: s,
        ),
      );
    }
  }

  if (signedIn && prefs.walletTransactions) {
    final seen = ref.watch(walletNoticeSeenProvider);
    for (final o in ref.watch(walletOrdersProvider).asData?.value ?? const <WalletOrder>[]) {
      final at = (o.confirmedAt ?? o.createdAt).toLocal();
      if (at.isBefore(since)) continue;
      items.add(
        ReaderNotice(
          id: 'wallet-${ReaderNotice.walletKey(o)}',
          category: NoticeCategory.transaction,
          message: walletNoticeMessage(o),
          at: at,
          unread: !seen.contains(ReaderNotice.walletKey(o)),
          order: o,
        ),
      );
    }
  }

  if (prefs.system) {
    for (final n in ref.watch(notificationsProvider).asData?.value.items ?? const <AppNotification>[]) {
      items.add(
        ReaderNotice(
          id: 'server-${n.id}',
          category: NoticeCategory.system,
          message: n.message.trim().isEmpty ? n.title : '${n.title} — ${n.message}',
          at: n.createdAt,
          unread: !n.isRead,
          server: n,
        ),
      );
    }
  }

  items.sort((a, b) => b.at.compareTo(a.at));
  return items;
});

/// Đánh dấu một mục / mọi mục của feed là đã đọc, theo nguồn của từng mục.
Future<void> markNoticesRead(WidgetRef ref, Iterable<ReaderNotice> notices) async {
  final unread = notices.where((n) => n.unread).toList();
  if (unread.isEmpty) return;
  final wallet = [
    for (final n in unread)
      if (n.order != null) ReaderNotice.walletKey(n.order!),
  ];
  await ref.read(walletNoticeSeenProvider.notifier).markSeen(wallet);
  for (final n in unread) {
    if (n.series != null) await ref.read(followUpdatesProvider.notifier).markSeen(n.series!.id);
  }
  final server = [
    for (final n in unread)
      if (n.server != null) n.server!.id,
  ];
  final notifications = ref.read(notificationsProvider.notifier);
  if (server.length > 1 && server.length == (ref.read(notificationsProvider).asData?.value.unreadCount ?? -1)) {
    await notifications.markAllRead();
  } else {
    for (final id in server) {
      await notifications.markRead(id);
    }
  }
}
