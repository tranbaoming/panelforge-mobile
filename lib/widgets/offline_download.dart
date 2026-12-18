import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../design/pf_ui.dart';
import '../models/comic_model.dart';
import '../navigation/read_guard.dart';
import '../providers/api_providers.dart';
import '../providers/connectivity_provider.dart';
import '../services/preferences_service.dart';
import 'unlock_chapter_bottom_sheet.dart';

/// Tải gói CBZ của một tập để đọc offline (M4 danh sách tập, M5 nút "Tải về").
///
/// Cần đăng nhập; tập trả phí phải mở khóa vĩnh viễn ở ấn bản [language] (thuê theo lượt không tải được).
Future<void> downloadChapterForOffline(
  BuildContext context,
  WidgetRef ref, {
  required SeriesItem series,
  required ChapterItem chapter,
  required String language,
  VoidCallback? onUnlocked,
}) async {
  if (!await ensureLoggedInForReading(context, ref, series: series)) return;
  if (!context.mounted) return;
  if (ref.read(downloadedChaptersProvider).contains(chapter.id)) {
    showPfToast(context, 'Tập này đã có trên máy');
    return;
  }
  if (!chapter.canReadEdition(language, ref.read(unlockedChaptersProvider))) {
    showPfToast(context, 'Mở khóa tập trước khi tải offline');
    UnlockChapterBottomSheet.show(context, chapter: chapter, series: series, onUnlocked: onUnlocked ?? () {});
    return;
  }
  final ent = PreferencesService.getChapterEntitlement(chapter.id);
  if (ent != null && !ent.isPermanent) {
    showPfToast(context, 'Tập thuê theo lượt không tải offline được');
    return;
  }
  if (PreferencesService.getDownloadWifiOnly() && !await isOnUnmeteredNetwork()) {
    if (context.mounted) showPfToast(context, 'Đang dùng dữ liệu di động. Tải về chỉ khi có Wi-Fi đang bật ở Hồ sơ.');
    return;
  }
  if (!context.mounted) return;
  final cbz = ref.read(cbzPackageServiceProvider);
  try {
    ref.read(downloadStatusProvider.notifier).setStatus(chapter.id, DownloadStatus.downloading);
    await cbz.downloadAndExtractCbzPackage(
      chapterId: chapter.id,
      customDownloadUrl: chapter.cbzPackageUrl,
      onProgress: (p, received, total) => ref.read(downloadProgressProvider.notifier).setProgress(chapter.id, p),
      onStatusChanged: (status) => ref.read(downloadStatusProvider.notifier).setStatus(chapter.id, status),
    );
    await PreferencesService.saveOfflineChapterInfo(
      OfflineChapterInfo(
        chapterId: chapter.id,
        seriesId: series.id,
        seriesTitle: series.title,
        chapterNumber: chapter.chapterNumber,
        chapterTitle: chapter.title,
        downloadedAt: DateTime.now(),
      ),
    );
    ref.read(downloadedChaptersProvider.notifier).add(chapter.id);
    if (context.mounted) showPfToast(context, 'Đã tải ${PfFormat.episode(chapter.chapterNumber)} để đọc offline');
  } catch (e) {
    ref.read(downloadStatusProvider.notifier).setStatus(chapter.id, DownloadStatus.failed);
    if (context.mounted) showPfToast(context, 'Không tải được gói offline: $e');
  }
}
