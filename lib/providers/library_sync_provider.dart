import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/comic_model.dart';
import '../services/library_sync_service.dart';
import '../services/preferences_service.dart';
import 'api_providers.dart';
import 'catalog_providers.dart';
import 'notification_providers.dart';

final librarySyncServiceProvider = Provider<LibrarySyncService>(
  (ref) => LibrarySyncService(ref.watch(apiClientProvider)),
);

/// Trạng thái đồng bộ thư viện cá nhân (Đọc sau / Theo dõi / Yêu thích / Lịch sử) với server.
class LibrarySyncState {
  final bool syncing;
  final DateTime? lastSyncedAt;
  final String? error;

  /// Tăng mỗi lần thư viện trên máy thay đổi (ghi đè từ server, hoặc thao tác trên máy như đọc chương,
  /// thêm Đọc sau) — màn hình watch để vẽ lại.
  final int version;

  const LibrarySyncState({this.syncing = false, this.lastSyncedAt, this.error, this.version = 0});

  LibrarySyncState copyWith({
    bool? syncing,
    DateTime? lastSyncedAt,
    String? error,
    bool clearError = false,
    int? version,
  }) => LibrarySyncState(
    syncing: syncing ?? this.syncing,
    lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
    error: clearError ? null : (error ?? this.error),
    version: version ?? this.version,
  );
}

/// Đăng nhập (hoặc mở app khi đã đăng nhập) → gộp thư viện trên máy với server rồi ghi đè bản trên máy.
/// Sau đó mỗi thay đổi trên máy được gửi ngay lên server; tiến độ đọc gửi gộp sau [progressDebounce].
/// Gửi lỗi (mất mạng) thì lần gộp kế tiếp sẽ bù — riêng thao tác bỏ khỏi danh sách khi offline có thể bị khôi phục.
final librarySyncProvider = NotifierProvider<LibrarySyncNotifier, LibrarySyncState>(LibrarySyncNotifier.new);

class LibrarySyncNotifier extends Notifier<LibrarySyncState> {
  static const progressDebounce = Duration(seconds: 3);

  final _pendingProgress = <String, ({Timer timer, ReadingHistoryEntry entry})>{};
  Future<void>? _running;
  Future<void>? _readingRefresh;
  int _historyGeneration = 0;

  LibrarySyncService get _service => ref.read(librarySyncServiceProvider);

  bool get _signedIn => ref.read(authStateProvider).isAuthenticated;

  @override
  LibrarySyncState build() {
    PreferencesService.onLibraryChanged = _onLocalChange;
    ref.onDispose(() {
      if (PreferencesService.onLibraryChanged == _onLocalChange) PreferencesService.onLibraryChanged = null;
      _cancelPendingProgress();
    });
    ref.listen(authStateProvider.select((auth) => auth.isAuthenticated ? auth.user?.id : null), (previous, userId) {
      if (previous == userId) return;
      _cancelPendingProgress();
      if (userId != null) unawaited(syncNow());
    });
    if (_signedIn) Future.microtask(syncNow);
    return const LibrarySyncState();
  }

  /// Gộp hai chiều với server. Gọi đồng thời nhiều lần chỉ chạy một lượt.
  Future<void> syncNow() => _running ??= _sync().whenComplete(() => _running = null);

  Future<void> refreshReadingHistory() {
    if (!_signedIn) return Future.value();
    return _running ?? (_readingRefresh ??= _refreshHistory().whenComplete(() => _readingRefresh = null));
  }

  Future<void> _refreshHistory() async {
    final userId = ref.read(authStateProvider).user?.id;
    final generation = _historyGeneration;
    final titles = {
      for (final series in ref.read(catalogSeriesProvider).asData?.value ?? const <SeriesItem>[])
        series.id: series.title,
      for (final entry in PreferencesService.getReadingHistory()) entry.seriesId: entry.seriesTitle,
    };
    try {
      final remote = await _service.getReadingHistory();
      if (!ref.mounted ||
          !_signedIn ||
          ref.read(authStateProvider).user?.id != userId ||
          generation != _historyGeneration) {
        return;
      }
      final changed = await PreferencesService.mergeReadingHistoryFromServer(
        remote.map((entry) => entry.toEntry(titles[entry.seriesId] ?? '')),
      );
      if (changed && ref.mounted) state = state.copyWith(version: state.version + 1);
    } catch (e) {
      debugPrint('[LibrarySync] Không tải được lịch sử đọc: $e');
    }
  }

  /// Gửi ngay trang cuối khi rời Reader hoặc chuyển app xuống nền.
  void flushReadingProgress(String seriesId) {
    final pending = _pendingProgress.remove(seriesId);
    pending?.timer.cancel();
    if (pending != null && ref.mounted && _signedIn) {
      _send(() => _service.saveProgress(pending.entry));
    }
  }

  void _cancelPendingProgress() {
    for (final pending in _pendingProgress.values) {
      pending.timer.cancel();
    }
    _pendingProgress.clear();
  }

  Future<void> _sync() async {
    if (!_signedIn) return;
    final userId = ref.read(authStateProvider).user?.id;
    final startedAt = DateTime.now();
    state = state.copyWith(syncing: true, clearError: true);
    try {
      final local = LocalLibrarySnapshot.fromPreferences();
      final server = await _service.merge(local);
      if (!ref.mounted) return;
      if (!_signedIn || ref.read(authStateProvider).user?.id != userId) {
        state = state.copyWith(syncing: false);
        if (_signedIn) unawaited(Future<void>(() async => syncNow()));
        return;
      }
      final titles = <String, String>{
        for (final s in ref.read(catalogSeriesProvider).asData?.value ?? const <SeriesItem>[]) s.id: s.title,
        for (final h in local.history) h.seriesId: h.seriesTitle,
      };
      await PreferencesService.replaceLibraryFromServer(
        readLater: server.readLater,
        following: server.following,
        favorites: server.favorites,
        history: [for (final p in server.history) p.toEntry(titles[p.seriesId] ?? '')],
        preserveProgressSince: startedAt,
      );
      ref.read(followUpdatesProvider.notifier).recompute();
      state = state.copyWith(syncing: false, lastSyncedAt: DateTime.now(), version: state.version + 1);
    } catch (e) {
      debugPrint('[LibrarySync] Không đồng bộ được thư viện: $e');
      if (ref.mounted) state = state.copyWith(syncing: false, error: e.toString());
    }
  }

  void _onLocalChange(LibraryChange change) {
    // Tab Cá nhân nằm trong shell (giữ trạng thái) nên không tự vẽ lại khi đóng Reader;
    // báo thay đổi để Lịch sử / Đọc sau / Theo dõi hiện ngay mục vừa đọc.
    state = state.copyWith(version: state.version + 1);
    if (!_signedIn) return;
    if (change.progress != null) {
      final entry = change.progress!;
      _pendingProgress.remove(entry.seriesId)?.timer.cancel();
      _pendingProgress[entry.seriesId] = (
        entry: entry,
        timer: Timer(progressDebounce, () => flushReadingProgress(entry.seriesId)),
      );
      return;
    }
    if (change.clearHistory) {
      _historyGeneration++;
      _cancelPendingProgress();
      _send(_service.clearHistory);
      return;
    }
    _send(() => _service.setItem(change.list!, change.seriesId!, added: change.added, lastSeenAt: change.lastSeenAt));
  }

  void _send(Future<void> Function() call) {
    unawaited(
      call().catchError((Object e) {
        debugPrint('[LibrarySync] Gửi thay đổi thất bại, sẽ gộp lại ở lần đồng bộ sau: $e');
      }),
    );
  }
}
