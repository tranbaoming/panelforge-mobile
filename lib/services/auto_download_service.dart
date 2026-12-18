import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/comic_model.dart';
import '../providers/api_providers.dart';
import '../providers/connectivity_provider.dart';
import '../providers/notification_providers.dart';
import 'preferences_service.dart';

/// "Tự tải tập mới của truyện theo dõi" (M13): khi có tập mới ở bộ đang theo dõi, máy đang dùng Wi-Fi và
/// độc giả đã đăng nhập, tải ngầm gói CBZ tập mới nhất nếu tập đó đọc được (miễn phí / đã mua vĩnh viễn).
class AutoDownloadController {
  AutoDownloadController(this._ref);

  final Ref _ref;
  final _attempted = <String>{};
  bool _running = false;

  Future<void> run(List<SeriesItem> updates) async {
    if (_running || updates.isEmpty || !PreferencesService.getAutoDownloadFollowed()) return;
    if (!_ref.read(authStateProvider).isAuthenticated || !await isOnUnmeteredNetwork()) return;
    _running = true;
    try {
      final language = PreferencesService.getContentLanguage();
      for (final series in updates) {
        try {
          await _downloadLatest(series, language);
        } catch (e) {
          debugPrint('[AutoDownload] ${series.id}: $e');
        }
      }
    } finally {
      _running = false;
    }
  }

  Future<void> _downloadLatest(SeriesItem series, String language) async {
    final detail = SeriesItem.fromPublicDetailDto(await _ref.read(publicSeriesDetailProvider(series.id).future));
    if (detail.chapters.isEmpty) return;
    final latest = detail.chapters.reduce((a, b) => a.chapterNumber >= b.chapterNumber ? a : b);
    if (!_attempted.add(latest.id) || _ref.read(downloadedChaptersProvider).contains(latest.id)) return;
    if (!latest.canReadEdition(language, _ref.read(unlockedChaptersProvider))) return;
    final entitlement = PreferencesService.getChapterEntitlement(latest.id);
    if (entitlement != null && !entitlement.isPermanent) return;
    await _ref
        .read(cbzPackageServiceProvider)
        .downloadAndExtractCbzPackage(chapterId: latest.id, customDownloadUrl: latest.cbzPackageUrl);
    await PreferencesService.saveOfflineChapterInfo(
      OfflineChapterInfo(
        chapterId: latest.id,
        seriesId: detail.id,
        seriesTitle: detail.title,
        chapterNumber: latest.chapterNumber,
        chapterTitle: latest.title,
        downloadedAt: DateTime.now(),
      ),
    );
    _ref.read(downloadedChaptersProvider.notifier).add(latest.id);
  }
}

/// Theo dõi danh sách tập mới và chạy tự tải; được giữ sống bởi khung 5 tab.
final autoDownloadProvider = Provider<AutoDownloadController>((ref) {
  final controller = AutoDownloadController(ref);
  ref.listen(followUpdatesProvider, (_, next) => controller.run(next), fireImmediately: true);
  return controller;
});
