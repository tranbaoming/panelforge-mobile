import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/notification_model.dart';
import '../models/api_dtos.dart';
import 'secure_storage_service.dart';

class PreferencesService {
  static const String _keyBaseUrl = 'panelforge_custom_base_url';
  static const String _keyReadingMode = 'panelforge_reading_mode';
  static const String _keyReaderTheme = 'panelforge_reader_theme';
  static const String _keyReaderSeriesSettings = 'panelforge_reader_series_settings';
  static const String _keyAutoNextChapter = 'panelforge_auto_next_chapter';
  static const String _keyContentLanguage = 'panelforge_content_language';
  static const String _keyBookmarks = 'panelforge_bookmarks';
  static const String _keyReadingHistory = 'panelforge_reading_history';
  static const String _keyFavorites = 'panelforge_favorites';
  static const String _keyAppThemeMode = 'panelforge_app_theme_mode';
  static const String _keyFollows = 'panelforge_follows';
  static const String _keyFollowSeenAt = 'panelforge_follow_seen_at';
  static const String _keyNotificationPrefs = 'panelforge_notification_prefs';
  static const String _keyDefaultNightMode = 'panelforge_default_night_mode';
  static const String _keyDownloadWifiOnly = 'panelforge_download_wifi_only';
  static const String _keyAutoDownloadFollowed = 'panelforge_auto_download_followed';
  static const String _keySeenWalletNotices = 'panelforge_seen_wallet_notices';
  static const String _keyKeepScreenOn = 'panelforge_keep_screen_on';
  static const String _keyLastSyncAt = 'panelforge_last_sync_at';
  static const String _keyPromoSeenSeries = 'panelforge_promo_seen_series';
  static const String _keyRecentTokens = 'panelforge_recent_tokens';
  static const String _keyRecentSearches = 'panelforge_recent_searches';
  static const String _keyOfflineChapters = 'panelforge_offline_chapters';
  static const String _keyOfflineChapterMeta = 'panelforge_offline_chapter_meta';
  static const String _keyUnlockedChapters = 'panelforge_unlocked_chapters';
  static const String _keyChapterEntitlements = 'panelforge_chapter_entitlements';
  static const String _keyWalletBalance = 'panelforge_wallet_balance';
  static const String _keyWalletBalanceVnd = 'panelforge_wallet_balance_vnd';
  static const String _keyWalletTransactions = 'panelforge_wallet_transactions';
  static const String _pendingTopupPrefix = 'panelforge_pending_topup_';
  static const String _keyCatalogCache = 'panelforge_catalog_cache';
  static const String _keyCrashLog = 'panelforge_crash_log';
  static const String _keyTextScale = 'panelforge_text_scale';

  // ─── Authentication & Session Keys ─────────────────────────────────────────
  static const String _keyAuthUser = 'panelforge_auth_user';
  static const String _keyRememberDeviceToken = 'panelforge_remember_device_token';
  static const String _keyIsRestrictedReader = 'panelforge_is_restricted_reader';
  static const String _keyRestrictionNotice = 'panelforge_restriction_notice';

  static SharedPreferences? _prefs;

  static TopupResponse? getPendingTopup(String userId) {
    final raw = _prefs?.getString('$_pendingTopupPrefix$userId');
    if (raw == null) return null;
    try {
      final order = TopupResponse.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      return order.orderId.isNotEmpty && !order.isCompleted ? order : null;
    } catch (_) {
      return null;
    }
  }

  static Future<void> savePendingTopup(String userId, TopupResponse order) async {
    try {
      await _prefs?.setString('$_pendingTopupPrefix$userId', jsonEncode(order.toJson()));
    } catch (_) {
      // The open wallet can still use the order returned by the API.
    }
  }

  static Future<void> clearPendingTopup(String userId, String orderId) async {
    try {
      if (getPendingTopup(userId)?.orderId == orderId) {
        await _prefs?.remove('$_pendingTopupPrefix$userId');
      }
    } catch (_) {
      // The API remains the source of truth for the saved order's status.
    }
  }

  /// Được gọi mỗi khi độc giả đổi thư viện cá nhân trên máy (Đọc sau / Theo dõi / Yêu thích / Lịch sử),
  /// để `LibrarySyncNotifier` gửi thay đổi lên server khi đã đăng nhập. Ghi dữ liệu tải từ server thì không gọi.
  static void Function(LibraryChange change)? onLibraryChanged;

  static Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    // Màn hình cấu hình máy chủ đã bị gỡ: xóa địa chỉ tùy chỉnh còn lưu từ trước để app luôn dùng ApiConfig mặc định.
    if (_prefs?.containsKey(_keyBaseUrl) ?? false) {
      await _prefs?.remove(_keyBaseUrl);
    }
    // Khởi tạo secure storage và di chuyển an toàn phiên/device token cũ từ SharedPreferences (AUD-FL-02).
    await SecureStorageService.init();
    await _migrateLegacyAuthFromSharedPreferences();
  }

  static Future<void> _migrateLegacyAuthFromSharedPreferences() async {
    final legacyAuth = _prefs?.getString(_keyAuthUser);
    if (legacyAuth != null && legacyAuth.isNotEmpty) {
      if (SecureStorageService.getAuthUserJsonSync() == null) {
        await SecureStorageService.setAuthUserJson(legacyAuth);
      }
      await _prefs?.remove(_keyAuthUser);
    }
    final legacyDeviceToken = _prefs?.getString(_keyRememberDeviceToken);
    if (legacyDeviceToken != null && legacyDeviceToken.isNotEmpty) {
      if (SecureStorageService.getRememberDeviceTokenSync() == null) {
        await SecureStorageService.setRememberDeviceToken(legacyDeviceToken);
      }
      await _prefs?.remove(_keyRememberDeviceToken);
    }
  }

  // ─── Bookmarks ────────────────────────────────────────────────────────────
  static Set<String> getBookmarks() {
    final list = _prefs?.getStringList(_keyBookmarks) ?? [];
    return list.toSet();
  }

  static Future<bool> toggleBookmark(String seriesId) async {
    final current = getBookmarks();
    final isBookmarked = current.contains(seriesId);
    if (isBookmarked) {
      current.remove(seriesId);
    } else {
      current.add(seriesId);
    }
    await _prefs?.setStringList(_keyBookmarks, current.toList());
    onLibraryChanged?.call(LibraryChange.list(LibraryListKind.readLater, seriesId, added: !isBookmarked));
    return !isBookmarked;
  }

  static bool isBookmarked(String seriesId) {
    return getBookmarks().contains(seriesId);
  }

  // ─── Chế độ Sáng / Tối của ứng dụng ─────────────────────────────────────
  /// 'dark' (mặc định) | 'light' | 'system'.
  static String getAppThemeMode() => _prefs?.getString(_keyAppThemeMode) ?? 'light';

  static Future<void> setAppThemeMode(String mode) async => _prefs?.setString(_keyAppThemeMode, mode);

  // ─── Theo dõi (🔔) — tách khỏi Bookmark "Đọc sau" (🔖) ─────────────────
  static Set<String> getFollows() => (_prefs?.getStringList(_keyFollows) ?? const <String>[]).toSet();

  static bool isFollowing(String seriesId) => getFollows().contains(seriesId);

  static Future<bool> toggleFollow(String seriesId) async {
    final current = getFollows();
    final added = current.add(seriesId);
    if (!added) current.remove(seriesId);
    await _prefs?.setStringList(_keyFollows, current.toList());
    // Bắt đầu theo dõi → chỉ báo các chương phát hành sau thời điểm này.
    if (added) await _writeFollowSeenAt(seriesId, DateTime.now());
    onLibraryChanged?.call(
      LibraryChange.list(LibraryListKind.following, seriesId, added: added, lastSeenAt: added ? DateTime.now() : null),
    );
    return added;
  }

  /// Lần cuối độc giả đã "thấy" chương mới của từng bộ đang theo dõi (seriesId → thời điểm).
  static Map<String, DateTime> getFollowSeenAt() {
    final raw = _prefs?.getString(_keyFollowSeenAt);
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final result = <String, DateTime>{};
      for (final e in decoded.entries) {
        final t = DateTime.tryParse(e.value.toString());
        if (t != null) result[e.key] = t;
      }
      return result;
    } catch (_) {
      return {};
    }
  }

  static Future<void> setFollowSeenAt(String seriesId, DateTime at) async {
    await _writeFollowSeenAt(seriesId, at);
    if (isFollowing(seriesId)) {
      onLibraryChanged?.call(LibraryChange.list(LibraryListKind.following, seriesId, added: true, lastSeenAt: at));
    }
  }

  static Future<void> _writeFollowSeenAt(String seriesId, DateTime at) async {
    final map = getFollowSeenAt()..[seriesId] = at;
    await _prefs?.setString(_keyFollowSeenAt, jsonEncode(map.map((k, v) => MapEntry(k, v.toIso8601String()))));
  }

  // ─── Thông báo (M12 / M18) ──────────────────────────────────────────────
  static NotificationPrefs getNotificationPrefs() {
    final raw = _prefs?.getString(_keyNotificationPrefs);
    if (raw == null || raw.isEmpty) return const NotificationPrefs();
    try {
      return NotificationPrefs.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return const NotificationPrefs();
    }
  }

  static Future<void> setNotificationPrefs(NotificationPrefs prefs) async =>
      _prefs?.setString(_keyNotificationPrefs, jsonEncode(prefs.toJson()));

  /// Thông báo Ví (mã đơn + trạng thái) độc giả đã đọc; máy chủ chưa lưu trạng thái đọc cho loại này.
  static Set<String> getSeenWalletNotices() => (_prefs?.getStringList(_keySeenWalletNotices) ?? const []).toSet();

  static Future<void> addSeenWalletNotices(Iterable<String> keys) async {
    final next = {...getSeenWalletNotices(), ...keys};
    // Giữ gọn: chỉ 200 mục gần nhất.
    await _prefs?.setStringList(_keySeenWalletNotices, next.toList().reversed.take(200).toList().reversed.toList());
  }

  // ─── Cài đặt màn Cá nhân ────────────────────────────────────────────────
  static bool getKeepScreenOn() => _prefs?.getBool(_keyKeepScreenOn) ?? false;

  static Future<void> setKeepScreenOn(bool value) async => _prefs?.setBool(_keyKeepScreenOn, value);

  /// Bộ truyện mới cuối cùng đã hiện popup giới thiệu ở Trang chủ (mỗi bộ chỉ hiện một lần).
  static String? getPromoSeenSeriesId() => _prefs?.getString(_keyPromoSeenSeries);

  static Future<void> setPromoSeenSeriesId(String id) async => _prefs?.setString(_keyPromoSeenSeries, id);

  static DateTime? getLastSyncAt() => DateTime.tryParse(_prefs?.getString(_keyLastSyncAt) ?? '');

  static Future<void> setLastSyncAt(DateTime time) async => _prefs?.setString(_keyLastSyncAt, time.toIso8601String());

  // ─── Favorites (Yêu thích) ──────────────────────────────────────────────
  static Set<String> getFavorites() => (_prefs?.getStringList(_keyFavorites) ?? const <String>[]).toSet();

  static bool isFavorite(String seriesId) => getFavorites().contains(seriesId);

  static Future<bool> toggleFavorite(String seriesId) async {
    final current = getFavorites();
    final added = current.add(seriesId);
    if (!added) current.remove(seriesId);
    await _prefs?.setStringList(_keyFavorites, current.toList());
    onLibraryChanged?.call(LibraryChange.list(LibraryListKind.favorites, seriesId, added: added));
    return added;
  }

  // ─── Reading History (Tiếp tục đọc) ───────────────────────────────────────
  /// Lịch sử đọc mới nhất trước, mỗi bộ truyện một mục, tối đa 30 mục.
  static List<ReadingHistoryEntry> getReadingHistory() {
    final list = _prefs?.getStringList(_keyReadingHistory) ?? const [];
    final result = <ReadingHistoryEntry>[];
    for (final raw in list) {
      try {
        result.add(ReadingHistoryEntry.fromJson(jsonDecode(raw) as Map<String, dynamic>));
      } catch (_) {}
    }
    return result;
  }

  static ReadingHistoryEntry? getReadingHistoryFor(String seriesId) {
    for (final e in getReadingHistory()) {
      if (e.seriesId == seriesId) return e;
    }
    return null;
  }

  static Future<void> clearReadingHistory() async {
    await _prefs?.remove(_keyReadingHistory);
    onLibraryChanged?.call(const LibraryChange.clearHistory());
  }

  static Future<void> saveReadingProgress(ReadingHistoryEntry entry) async {
    final rest = getReadingHistory().where((e) => e.seriesId != entry.seriesId);
    final next = [entry, ...rest].take(30).map((e) => jsonEncode(e.toJson())).toList();
    await _prefs?.setStringList(_keyReadingHistory, next);
    onLibraryChanged?.call(LibraryChange.progress(entry));
  }

  /// Nhập tiến độ mới hơn từ web mà không gửi ngược lại server.
  static Future<bool> mergeReadingHistoryFromServer(Iterable<ReadingHistoryEntry> incoming) async {
    final bySeries = {for (final entry in getReadingHistory()) entry.seriesId: entry};
    var changed = false;
    for (final entry in incoming) {
      final local = bySeries[entry.seriesId];
      if (local == null || entry.readAt.isAfter(local.readAt)) {
        bySeries[entry.seriesId] = entry;
        changed = true;
      }
    }
    if (changed) await _writeReadingHistory(bySeries.values);
    return changed;
  }

  static Future<void> _writeReadingHistory(Iterable<ReadingHistoryEntry> entries) async {
    final sorted = entries.toList()..sort((a, b) => b.readAt.compareTo(a.readAt));
    await _prefs?.setStringList(_keyReadingHistory, sorted.take(30).map((e) => jsonEncode(e.toJson())).toList());
  }

  /// Ghi đè thư viện trên máy bằng bản đã gộp từ server (không phát [onLibraryChanged]).
  static Future<void> replaceLibraryFromServer({
    required Set<String> readLater,
    required Map<String, DateTime?> following,
    required Set<String> favorites,
    required List<ReadingHistoryEntry> history,
    DateTime? preserveProgressSince,
  }) async {
    await _prefs?.setStringList(_keyBookmarks, readLater.toList());
    await _prefs?.setStringList(_keyFollows, following.keys.toList());
    await _prefs?.setStringList(_keyFavorites, favorites.toList());
    final seen = getFollowSeenAt();
    following.forEach((id, at) {
      if (at != null && (seen[id] == null || at.isAfter(seen[id]!))) seen[id] = at;
    });
    seen.removeWhere((id, _) => !following.containsKey(id));
    await _prefs?.setString(_keyFollowSeenAt, jsonEncode(seen.map((k, v) => MapEntry(k, v.toIso8601String()))));
    final bySeries = {for (final entry in history) entry.seriesId: entry};
    if (preserveProgressSince != null) {
      for (final entry in getReadingHistory()) {
        final serverEntry = bySeries[entry.seriesId];
        if (!entry.readAt.isBefore(preserveProgressSince) &&
            (serverEntry == null || entry.readAt.isAfter(serverEntry.readAt))) {
          bySeries[entry.seriesId] = entry;
        }
      }
    }
    await _writeReadingHistory(bySeries.values);
  }

  // ─── Reading Mode & Theme ─────────────────────────────────────────────────
  static String? getReadingMode() {
    return _prefs?.getString(_keyReadingMode);
  }

  static Future<void> setReadingMode(String mode) async {
    await _prefs?.setString(_keyReadingMode, mode);
  }

  /// Ngôn ngữ bản phát hành độc giả muốn đọc (vi/en/ja); mặc định bản gốc tiếng Việt.
  static String getContentLanguage() {
    final code = _prefs?.getString(_keyContentLanguage);
    return code != null && kContentLanguages.contains(code) ? code : 'vi';
  }

  static Future<void> setContentLanguage(String code) async => _prefs?.setString(_keyContentLanguage, code);

  static String? getReaderTheme() {
    return _prefs?.getString(_keyReaderTheme);
  }

  static Future<void> setReaderTheme(String theme) async {
    await _prefs?.setString(_keyReaderTheme, theme);
  }

  /// Cài đặt đọc riêng của từng bộ truyện (chế độ đọc, nền, độ sáng).
  static ReaderSeriesSettings getReaderSeriesSettings(String seriesId) {
    // Bộ chưa có cài đặt riêng → theo mặc định ở Hồ sơ (M13).
    final fallback = ReaderSeriesSettings(nightMode: getDefaultNightMode());
    final raw = _prefs?.getString(_keyReaderSeriesSettings);
    if (raw == null || raw.isEmpty) return fallback;
    try {
      final all = jsonDecode(raw) as Map<String, dynamic>;
      final one = all[seriesId];
      return one is Map<String, dynamic> ? ReaderSeriesSettings.fromJson(one) : fallback;
    } catch (_) {
      return fallback;
    }
  }

  static Future<void> saveReaderSeriesSettings(String seriesId, ReaderSeriesSettings settings) async {
    Map<String, dynamic> all = {};
    try {
      all = jsonDecode(_prefs?.getString(_keyReaderSeriesSettings) ?? '{}') as Map<String, dynamic>;
    } catch (_) {}
    all[seriesId] = settings.toJson();
    await _prefs?.setString(_keyReaderSeriesSettings, jsonEncode(all));
  }

  /// Đọc ban đêm mặc định cho bộ truyện chưa chỉnh riêng (M13).
  static bool getDefaultNightMode() => _prefs?.getBool(_keyDefaultNightMode) ?? false;

  static Future<void> setDefaultNightMode(bool value) async => _prefs?.setBool(_keyDefaultNightMode, value);

  /// Chỉ tải gói offline khi máy đang dùng Wi-Fi / mạng có dây (M13).
  static bool getDownloadWifiOnly() => _prefs?.getBool(_keyDownloadWifiOnly) ?? false;

  static Future<void> setDownloadWifiOnly(bool value) async => _prefs?.setBool(_keyDownloadWifiOnly, value);

  /// Tự tải tập mới của truyện đang theo dõi (chỉ qua Wi-Fi, tập đã được đọc) (M13).
  static bool getAutoDownloadFollowed() => _prefs?.getBool(_keyAutoDownloadFollowed) ?? false;

  static Future<void> setAutoDownloadFollowed(bool value) async => _prefs?.setBool(_keyAutoDownloadFollowed, value);

  /// Tự sang chương sau khi độc giả bật tùy chọn này.
  static bool getAutoNextChapter() => _prefs?.getBool(_keyAutoNextChapter) ?? false;

  static Future<void> setAutoNextChapter(bool value) async => _prefs?.setBool(_keyAutoNextChapter, value);

  // ─── Lịch sử tìm kiếm ────────────────────────────────────────────────────
  /// Từ khóa đã tìm, mới nhất trước, tối đa 10, không trùng (không phân biệt hoa thường).
  static List<String> getRecentSearches() => _prefs?.getStringList(_keyRecentSearches) ?? const [];

  static Future<void> addRecentSearch(String query) async {
    final clean = query.trim();
    if (clean.isEmpty) return;
    final rest = getRecentSearches().where((q) => q.toLowerCase() != clean.toLowerCase());
    await _prefs?.setStringList(_keyRecentSearches, [clean, ...rest].take(10).toList());
  }

  static Future<void> removeRecentSearch(String query) async =>
      _prefs?.setStringList(_keyRecentSearches, getRecentSearches().where((q) => q != query).toList());

  static Future<void> clearRecentSearches() async => _prefs?.remove(_keyRecentSearches);

  // ─── Offline Downloaded Chapters ──────────────────────────────────────────
  static Set<String> getOfflineChapterIds() {
    final list = _prefs?.getStringList(_keyOfflineChapters) ?? [];
    return list.toSet();
  }

  static Future<void> addOfflineChapterId(String chapterId) async {
    final clean = chapterId.trim();
    if (clean.isEmpty) return;
    final current = getOfflineChapterIds();
    current.add(clean);
    await _prefs?.setStringList(_keyOfflineChapters, current.toList());
  }

  static Future<void> removeOfflineChapterId(String chapterId) async {
    final clean = chapterId.trim();
    final current = getOfflineChapterIds();
    current.remove(clean);
    await _prefs?.setStringList(_keyOfflineChapters, current.toList());
    final meta = getOfflineChapterMeta()..remove(clean);
    await _saveOfflineMeta(meta);
  }

  /// Thông tin hiển thị của chương đã tải (tên bộ, số chương...) cho màn "Đã tải".
  static Map<String, OfflineChapterInfo> getOfflineChapterMeta() {
    final raw = _prefs?.getString(_keyOfflineChapterMeta);
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return decoded.map((k, v) => MapEntry(k, OfflineChapterInfo.fromJson(v as Map<String, dynamic>)));
    } catch (_) {
      return {};
    }
  }

  static Future<void> saveOfflineChapterInfo(OfflineChapterInfo info) async {
    final meta = getOfflineChapterMeta()..[info.chapterId] = info;
    await _saveOfflineMeta(meta);
  }

  static Future<void> _saveOfflineMeta(Map<String, OfflineChapterInfo> meta) async =>
      _prefs?.setString(_keyOfflineChapterMeta, jsonEncode(meta.map((k, v) => MapEntry(k, v.toJson()))));

  static bool isChapterDownloaded(String chapterId) {
    return getOfflineChapterIds().contains(chapterId.trim());
  }

  // ─── Unlocked Chapters & Entitlements ─────────────────────────────────────
  static Set<String> getUnlockedChapterIds() {
    final list = _prefs?.getStringList(_keyUnlockedChapters) ?? [];
    return list.toSet();
  }

  static Future<void> addUnlockedChapterId(String chapterId, {String? language}) async {
    final clean = chapterId.trim();
    if (clean.isEmpty) return;
    final current = getUnlockedChapterIds();
    current.add(clean);
    if (!clean.contains(':')) {
      current.add(ChapterEntitlement.editionKey(clean, language));
    }
    await _prefs?.setStringList(_keyUnlockedChapters, current.toList());
  }

  static Future<void> removeUnlockedChapterId(String chapterId, {String? language}) async {
    final clean = chapterId.trim();
    final current = getUnlockedChapterIds();
    current.remove(clean);
    if (!clean.contains(':')) {
      current.remove(ChapterEntitlement.editionKey(clean, language));
    }
    await _prefs?.setStringList(_keyUnlockedChapters, current.toList());
  }

  static Map<String, ChapterEntitlement> getChapterEntitlements() {
    final rawStr = _prefs?.getString(_keyChapterEntitlements);
    if (rawStr == null || rawStr.isEmpty) return {};
    try {
      final decoded = jsonDecode(rawStr) as Map<String, dynamic>;
      return decoded.map((key, value) => MapEntry(key, ChapterEntitlement.fromJson(value as Map<String, dynamic>)));
    } catch (_) {
      return {};
    }
  }

  static ChapterEntitlement? getChapterEntitlement(String chapterId, {String? language}) {
    final entitlements = getChapterEntitlements();
    final clean = chapterId.trim();
    if (language != null && language.trim().isNotEmpty) {
      final key = ChapterEntitlement.editionKey(clean, language);
      if (entitlements.containsKey(key)) return entitlements[key];
    }
    return entitlements[clean] ?? entitlements[ChapterEntitlement.editionKey(clean, language)];
  }

  static Future<void> saveChapterEntitlement(ChapterEntitlement entitlement) async {
    final entitlements = getChapterEntitlements();
    final cleanId = entitlement.chapterId.trim();
    final editionKey = ChapterEntitlement.editionKey(cleanId, entitlement.language);
    entitlements[cleanId] = entitlement;
    entitlements[editionKey] = entitlement;
    final encoded = jsonEncode(entitlements.map((k, v) => MapEntry(k, v.toJson())));
    await _prefs?.setString(_keyChapterEntitlements, encoded);

    if (entitlement.isValid) {
      await addUnlockedChapterId(cleanId, language: entitlement.language);
    } else {
      await removeUnlockedChapterId(cleanId, language: entitlement.language);
    }
  }

  static Future<void> removeChapterEntitlement(String chapterId, {String? language}) async {
    final cleanId = chapterId.trim();
    final entitlements = getChapterEntitlements();
    entitlements.remove(cleanId);
    entitlements.remove(ChapterEntitlement.editionKey(cleanId, language));
    final encoded = jsonEncode(entitlements.map((k, v) => MapEntry(k, v.toJson())));
    await _prefs?.setString(_keyChapterEntitlements, encoded);
    await removeUnlockedChapterId(cleanId, language: language);
  }

  /// Ghi đè cache chương đã mở khóa bằng danh sách quyền sở hữu thật từ `GET /api/wallet/me`
  /// (server là nguồn sự thật; tránh cache của tài khoản cũ còn sót trên thiết bị).
  static Future<void> replaceUnlockedChapterIds(Set<String> serverIds) async {
    final clean = serverIds.map((e) => e.trim()).where((e) => e.isNotEmpty).toSet();
    final entitlements = <String, ChapterEntitlement>{
      for (final id in clean)
        id:
            getChapterEntitlement(id) ??
            ChapterEntitlement(
              chapterId: id.contains(':') ? id.split(':').first : id,
              language: id.contains(':') ? id.split(':').last : null,
              isPermanent: true,
              unlockedAt: DateTime.now(),
            ),
    };
    final encoded = jsonEncode(entitlements.map((k, v) => MapEntry(k, v.toJson())));
    await _prefs?.setString(_keyChapterEntitlements, encoded);
    await _prefs?.setStringList(_keyUnlockedChapters, clean.toList());
  }

  static bool isChapterUnlocked(String chapterId, {String? language}) {
    final clean = chapterId.trim();
    final unlocked = getUnlockedChapterIds();
    if (language != null && language.trim().isNotEmpty) {
      final key = ChapterEntitlement.editionKey(clean, language);
      if (unlocked.contains(key)) return true;
      // Nếu trong danh sách đã có khóa theo ngôn ngữ khác của cùng chương (vd "ch1:vi"),
      // thì không tự coi bản "ch1:en" là đã mở khóa (BR-33/Q10: mua ngôn ngữ nào đọc ngôn ngữ đó).
      final hasAnyLanguageSpecific = unlocked.any((id) => id.startsWith('$clean:'));
      if (hasAnyLanguageSpecific) return false;
    }
    final ent = getChapterEntitlement(clean, language: language);
    if (ent != null) {
      return ent.isValid;
    }
    return unlocked.contains(clean);
  }

  // ─── Local Wallet Cache ───────────────────────────────────────────────────
  static int? getLocalBalanceVnd() {
    final vnd = _prefs?.getInt(_keyWalletBalanceVnd);
    if (vnd != null) return vnd;
    final coins = _prefs?.getInt(_keyWalletBalance);
    if (coins != null && coins > 0) return coins * 100;
    return null;
  }

  static Future<void> setLocalBalanceVnd(int amount) async {
    await _prefs?.setInt(_keyWalletBalanceVnd, amount);
    await _prefs?.setInt(_keyWalletBalance, amount ~/ 100);
  }

  static Future<void> clearLocalWallet() async {
    await _prefs?.remove(_keyWalletBalanceVnd);
    await _prefs?.remove(_keyWalletBalance);
    await _prefs?.remove(_keyWalletTransactions);
  }

  static int? getLocalBalanceCoins() {
    final vnd = getLocalBalanceVnd();
    return vnd == null ? null : vnd ~/ 100;
  }

  static Future<void> setLocalBalanceCoins(int coins) async {
    await setLocalBalanceVnd(coins * 100);
  }

  static List<WalletTransactionDto> getWalletTransactions() {
    final strList = _prefs?.getStringList(_keyWalletTransactions) ?? [];
    final list = <WalletTransactionDto>[];
    for (final str in strList) {
      try {
        final map = jsonDecode(str) as Map<String, dynamic>;
        list.add(WalletTransactionDto.fromJson(map));
      } catch (_) {}
    }
    return list;
  }

  static Future<void> addWalletTransaction(WalletTransactionDto tx) async {
    final list = getWalletTransactions();
    list.insert(0, tx);
    final encoded = list.take(50).map((t) => jsonEncode(t.toJson())).toList();
    await _prefs?.setStringList(_keyWalletTransactions, encoded);
  }

  // ─── Catalog đã lưu (mở app khi không có mạng) ────────────────────────────
  /// JSON thô của trang catalog `pageIndex/pageSize` lần tải thành công gần nhất.
  static Map<String, dynamic>? getCachedCatalogPage(int pageIndex, int pageSize) {
    try {
      final all = jsonDecode(_prefs?.getString(_keyCatalogCache) ?? '{}') as Map<String, dynamic>;
      final page = all['$pageIndex/$pageSize'];
      return page is Map<String, dynamic> ? page : null;
    } catch (_) {
      return null;
    }
  }

  static Future<void> cacheCatalogPage(int pageIndex, int pageSize, Map<String, dynamic> json) async {
    Map<String, dynamic> all = {};
    try {
      all = jsonDecode(_prefs?.getString(_keyCatalogCache) ?? '{}') as Map<String, dynamic>;
    } catch (_) {}
    all['$pageIndex/$pageSize'] = json;
    await _prefs?.setString(_keyCatalogCache, jsonEncode(all));
  }

  // ─── Nhật ký lỗi (crash log) trên máy ────────────────────────────────────
  /// Lỗi chưa bắt được gần nhất trước, tối đa 20 mục. Chỉ lưu trên máy; độc giả tự sao chép gửi hỗ trợ.
  static List<CrashLogEntry> getCrashLog() {
    final list = <CrashLogEntry>[];
    for (final raw in _prefs?.getStringList(_keyCrashLog) ?? const <String>[]) {
      try {
        list.add(CrashLogEntry.fromJson(jsonDecode(raw) as Map<String, dynamic>));
      } catch (_) {}
    }
    return list;
  }

  static Future<void> addCrashLog(CrashLogEntry entry) async {
    final next = [entry, ...getCrashLog()].take(20).map((e) => jsonEncode(e.toJson())).toList();
    await _prefs?.setStringList(_keyCrashLog, next);
  }

  static Future<void> clearCrashLog() async => _prefs?.remove(_keyCrashLog);

  // ─── Cỡ chữ ứng dụng ────────────────────────────────────────────────────
  /// Hệ số nhân cỡ chữ (1.0 = theo hệ thống). Áp lên cỡ chữ hệ thống của thiết bị.
  static double getTextScale() => _prefs?.getDouble(_keyTextScale) ?? 1.0;

  static Future<void> setTextScale(double value) async => _prefs?.setDouble(_keyTextScale, value);

  // ─── Authentication & Session Storage (backed by SecureStorageService) ─────
  static Map<String, dynamic>? getAuthUser() {
    final str = SecureStorageService.getAuthUserJsonSync();
    if (str == null || str.isEmpty) return null;
    try {
      final decoded = jsonDecode(str);
      if (decoded is Map<String, dynamic>) {
        return decoded;
      }
    } catch (_) {}
    return null;
  }

  static Future<void> saveAuthUser(Map<String, dynamic> userMap) async {
    final previousId = getAuthUser()?['id']?.toString();
    final nextId = userMap['id']?.toString();
    if (previousId != null && previousId.isNotEmpty && nextId != null && nextId.isNotEmpty && previousId != nextId) {
      await clearUserScopedData();
    }
    await SecureStorageService.setAuthUserJson(jsonEncode(userMap));
    // Bảo đảm không bao giờ còn bản rõ trong SharedPreferences.
    await _prefs?.remove(_keyAuthUser);
  }

  static String? getRememberDeviceToken() {
    return SecureStorageService.getRememberDeviceTokenSync();
  }

  static Future<void> setRememberDeviceToken(String? token) async {
    await SecureStorageService.setRememberDeviceToken(token);
    await _prefs?.remove(_keyRememberDeviceToken);
  }

  static bool getIsRestrictedReader() {
    return _prefs?.getBool(_keyIsRestrictedReader) ?? false;
  }

  static Future<void> setIsRestrictedReader(bool isRestricted) async {
    await _prefs?.setBool(_keyIsRestrictedReader, isRestricted);
  }

  static String? getRestrictionNotice() {
    return _prefs?.getString(_keyRestrictionNotice);
  }

  static Future<void> setRestrictionNotice(String? notice) async {
    if (notice == null || notice.trim().isEmpty) {
      await _prefs?.remove(_keyRestrictionNotice);
    } else {
      await _prefs?.setString(_keyRestrictionNotice, notice.trim());
    }
  }

  static Future<void> clearAuthSession() async {
    await SecureStorageService.clearAuthCredentials();
    await _prefs?.remove(_keyAuthUser);
    await _prefs?.remove(_keyIsRestrictedReader);
    await _prefs?.remove(_keyRestrictionNotice);
  }

  /// Xóa toàn bộ dữ liệu gắn với người dùng hiện tại khi đăng xuất hoặc đổi tài khoản (AUD-FL-05).
  /// Giữ nguyên các cài đặt mức thiết bị (giao diện sáng/tối, cỡ chữ, ngôn ngữ đọc, cache catalog công khai).
  static Future<void> clearUserScopedData() async {
    await SecureStorageService.clearAllCredentials();
    await clearAuthSession();
    const userKeys = [
      _keyRememberDeviceToken,
      _keyWalletBalance,
      _keyWalletBalanceVnd,
      _keyWalletTransactions,
      _keyUnlockedChapters,
      _keyChapterEntitlements,
      _keyBookmarks,
      _keyReadingHistory,
      _keyFavorites,
      _keyFollows,
      _keyFollowSeenAt,
      _keyLastSyncAt,
      _keyRecentSearches,
      _keyRecentTokens,
      _keyOfflineChapters,
      _keyOfflineChapterMeta,
    ];
    await Future.wait([
      for (final key in userKeys)
        if (_prefs != null) _prefs!.remove(key),
    ]);
  }
}

/// Một mục lịch sử đọc: chương gần nhất của một bộ truyện, kèm trang đang đọc dở và ngôn ngữ.
class ReadingHistoryEntry {
  final String seriesId;
  final String seriesTitle;
  final String chapterId;
  final double chapterNumber;
  final int lastPageNumber;
  final int totalPages;
  final String language;
  final DateTime readAt;

  const ReadingHistoryEntry({
    required this.seriesId,
    required this.seriesTitle,
    required this.chapterId,
    required num chapterNumber,
    this.lastPageNumber = 1,
    this.totalPages = 0,
    this.language = 'vi',
    required this.readAt,
  }) : chapterNumber = chapterNumber is double ? chapterNumber : (chapterNumber as int) * 1.0;

  String get chapterNumberLabel {
    if (chapterNumber == chapterNumber.truncateToDouble()) {
      return chapterNumber.toInt().toString();
    }
    return chapterNumber.toString().replaceAll(RegExp(r'\.?0+$'), '');
  }

  factory ReadingHistoryEntry.fromJson(Map<String, dynamic> json) => ReadingHistoryEntry(
    seriesId: json['seriesId'] as String,
    seriesTitle: json['seriesTitle'] as String? ?? '',
    chapterId: json['chapterId'] as String,
    chapterNumber: (json['chapterNumber'] as num?)?.toDouble() ?? 1.0,
    lastPageNumber: (json['lastPageNumber'] as num?)?.toInt() ?? 1,
    totalPages: (json['totalPages'] as num?)?.toInt() ?? 0,
    language: json['language'] as String? ?? 'vi',
    readAt: DateTime.tryParse(json['readAt'] as String? ?? '') ?? DateTime.now(),
  );

  Map<String, dynamic> toJson() => {
    'seriesId': seriesId,
    'seriesTitle': seriesTitle,
    'chapterId': chapterId,
    'chapterNumber': chapterNumber,
    'lastPageNumber': lastPageNumber,
    'totalPages': totalPages,
    'language': language,
    'readAt': readAt.toIso8601String(),
  };

  ReadingHistoryEntry copyWith({int? lastPageNumber, int? totalPages, String? language, DateTime? readAt}) =>
      ReadingHistoryEntry(
        seriesId: seriesId,
        seriesTitle: seriesTitle,
        chapterId: chapterId,
        chapterNumber: chapterNumber,
        lastPageNumber: lastPageNumber ?? this.lastPageNumber,
        totalPages: totalPages ?? this.totalPages,
        language: language ?? this.language,
        readAt: readAt ?? this.readAt,
      );
}

/// Chương đã tải offline: đủ để hiện trong màn "Đã tải" mà không cần mạng.
class OfflineChapterInfo {
  final String chapterId;
  final String seriesId;
  final String seriesTitle;
  final double chapterNumber;
  final String chapterTitle;
  final DateTime downloadedAt;

  const OfflineChapterInfo({
    required this.chapterId,
    required this.seriesId,
    required this.seriesTitle,
    required this.chapterNumber,
    required this.chapterTitle,
    required this.downloadedAt,
  });

  String get chapterNumberLabel =>
      chapterNumber == chapterNumber.truncateToDouble() ? chapterNumber.toInt().toString() : chapterNumber.toString();

  factory OfflineChapterInfo.fromJson(Map<String, dynamic> json) => OfflineChapterInfo(
    chapterId: json['chapterId'] as String? ?? '',
    seriesId: json['seriesId'] as String? ?? '',
    seriesTitle: json['seriesTitle'] as String? ?? '',
    chapterNumber: (json['chapterNumber'] as num?)?.toDouble() ?? 0,
    chapterTitle: json['chapterTitle'] as String? ?? '',
    downloadedAt: DateTime.tryParse(json['downloadedAt'] as String? ?? '') ?? DateTime.now(),
  );

  Map<String, dynamic> toJson() => {
    'chapterId': chapterId,
    'seriesId': seriesId,
    'seriesTitle': seriesTitle,
    'chapterNumber': chapterNumber,
    'chapterTitle': chapterTitle,
    'downloadedAt': downloadedAt.toIso8601String(),
  };
}

/// Cài đặt đọc của một bộ truyện. `null` = chưa chọn, dùng mặc định (hướng đọc do server / nền Đêm).
class ReaderSeriesSettings {
  final String? readingMode;
  final String? theme;
  final double brightness;

  /// Đọc ban đêm: phủ lớp ánh sáng ấm lên trang (M5 · sheet Độ sáng).
  final bool nightMode;

  /// Độ ấm 0–1 khi bật đọc ban đêm.
  final double warmth;

  static const double minBrightness = 0.1;

  const ReaderSeriesSettings({
    this.readingMode,
    this.theme,
    this.brightness = 1.0,
    this.nightMode = false,
    this.warmth = 0.4,
  });

  ReaderSeriesSettings copyWith({
    String? readingMode,
    String? theme,
    double? brightness,
    bool? nightMode,
    double? warmth,
  }) => ReaderSeriesSettings(
    readingMode: readingMode ?? this.readingMode,
    theme: theme ?? this.theme,
    brightness: brightness ?? this.brightness,
    nightMode: nightMode ?? this.nightMode,
    warmth: warmth ?? this.warmth,
  );

  factory ReaderSeriesSettings.fromJson(Map<String, dynamic> json) => ReaderSeriesSettings(
    readingMode: json['readingMode'] as String?,
    theme: json['theme'] as String?,
    brightness: ((json['brightness'] as num?)?.toDouble() ?? 1.0).clamp(minBrightness, 1.0),
    nightMode: json['nightMode'] == true,
    warmth: ((json['warmth'] as num?)?.toDouble() ?? 0.4).clamp(0.0, 1.0),
  );

  Map<String, dynamic> toJson() => {
    'readingMode': readingMode,
    'theme': theme,
    'brightness': brightness,
    'nightMode': nightMode,
    'warmth': warmth,
  };
}

/// Một lỗi chưa bắt được trong app.
class CrashLogEntry {
  final DateTime time;
  final String error;
  final String stack;

  const CrashLogEntry({required this.time, required this.error, required this.stack});

  factory CrashLogEntry.fromJson(Map<String, dynamic> json) => CrashLogEntry(
    time: DateTime.tryParse(json['time'] as String? ?? '') ?? DateTime.now(),
    error: json['error'] as String? ?? '',
    stack: json['stack'] as String? ?? '',
  );

  Map<String, dynamic> toJson() => {'time': time.toIso8601String(), 'error': error, 'stack': stack};

  @override
  String toString() => '[${time.toIso8601String()}] $error\n$stack';
}

enum LibraryListKind {
  readLater('read-later'),
  following('following'),
  favorites('favorites');

  /// Đoạn đường dẫn trong `/api/users/me/library/{list}/{seriesId}`.
  final String path;
  const LibraryListKind(this.path);
}

/// Một thay đổi thư viện cá nhân trên máy, cần gửi lên server.
class LibraryChange {
  final LibraryListKind? list;
  final String? seriesId;
  final bool added;
  final DateTime? lastSeenAt;
  final ReadingHistoryEntry? progress;
  final bool clearHistory;

  const LibraryChange.list(LibraryListKind this.list, String this.seriesId, {required this.added, this.lastSeenAt})
    : progress = null,
      clearHistory = false;

  const LibraryChange.progress(ReadingHistoryEntry this.progress)
    : list = null,
      seriesId = null,
      added = false,
      lastSeenAt = null,
      clearHistory = false;

  const LibraryChange.clearHistory()
    : list = null,
      seriesId = null,
      added = false,
      lastSeenAt = null,
      progress = null,
      clearHistory = true;
}
