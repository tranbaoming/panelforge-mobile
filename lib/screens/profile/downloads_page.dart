import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../design/pf_ui.dart';
import '../../navigation/read_guard.dart';
import '../../services/cbz_package_service.dart';
import '../../services/preferences_service.dart';
import '../../widgets/forge_ui.dart' show chapterSubtitle, timeAgo;

/// `/downloads` — chương đã tải để đọc offline: nhóm theo bộ truyện, dung lượng, xoá từng chương / xoá hết.
class DownloadsPage extends ConsumerWidget {
  const DownloadsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ids = ref.watch(downloadedChaptersProvider);
    final sizes = ref.watch(downloadSizesProvider).asData?.value ?? const <String, int>{};
    final meta = PreferencesService.getOfflineChapterMeta();
    final total = sizes.values.fold<int>(0, (a, b) => a + b);

    // Nhóm theo bộ truyện; chương tải từ bản cũ chưa có thông tin → nhóm "Chương khác".
    final groups = <String, List<String>>{};
    for (final id in ids) {
      final key = meta[id]?.seriesTitle ?? '';
      groups.putIfAbsent(key, () => []).add(id);
    }
    final keys = groups.keys.toList()
      ..sort((a, b) {
        if (a.isEmpty) return 1;
        if (b.isEmpty) return -1;
        return a.toLowerCase().compareTo(b.toLowerCase());
      });
    for (final list in groups.values) {
      list.sort((a, b) => (meta[a]?.chapterNumber ?? 0).compareTo(meta[b]?.chapterNumber ?? 0));
    }

    final c = context.pf;
    return Scaffold(
      backgroundColor: c.surfaceContainer,
      appBar: const PfPushedTopBar(title: 'Truyện đã tải'),
      body: ListView(
        padding: const EdgeInsets.all(PfSpace.screenMargin),
        children: ids.isEmpty
            ? const [
                PfMessageCard(
                  icon: Icons.download_for_offline_outlined,
                  title: 'Chưa tải chương nào',
                  message: 'Mở một bộ truyện và chọn tải chương để đọc khi không có mạng.',
                  tone: PfTone.info,
                ),
              ]
            : [
                PfCard(
                  child: Row(
                    children: [
                      Icon(Icons.sd_storage_outlined, color: c.accentText),
                      const SizedBox(width: PfSpace.md),
                      Expanded(
                        child: Text('${ids.length} chương', style: PfText.titleMd.copyWith(color: c.onSurface)),
                      ),
                      Text(
                        CbzPackageService.formatBytes(total),
                        key: const ValueKey('downloads-total'),
                        style: PfText.titleMd.copyWith(color: c.onSurface, fontFeatures: PfText.tabular),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: PfSpace.md),
                PfOutlineButton(
                  label: 'Xoá hết',
                  expand: true,
                  foreground: c.errorFg,
                  icon: const Icon(Icons.delete_outline_rounded, size: 20),
                  onPressed: () => _confirmDeleteAll(context, ref, ids.length),
                ),
                for (final key in keys) ...[
                  const SizedBox(height: PfSpace.lg),
                  PfDividedCard(
                    title: key.isEmpty ? 'Chương khác' : key,
                    horizontalPadding: 0,
                    children: [
                      for (final id in groups[key]!) _DownloadTile(chapterId: id, info: meta[id], bytes: sizes[id]),
                    ],
                  ),
                ],
              ],
      ),
    );
  }

  Future<void> _confirmDeleteAll(BuildContext context, WidgetRef ref, int count) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xoá tất cả chương đã tải?'),
        content: Text('$count chương sẽ bị xoá khỏi máy. Bạn vẫn đọc online được và có thể tải lại.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Hủy')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Xoá hết')),
        ],
      ),
    );
    if (ok != true) return;
    await ref.read(cbzPackageServiceProvider).clearAllOfflinePackages();
    ref.read(downloadedChaptersProvider.notifier).refresh();
  }
}

class _DownloadTile extends ConsumerWidget {
  final String chapterId;
  final OfflineChapterInfo? info;
  final int? bytes;
  const _DownloadTile({required this.chapterId, required this.info, required this.bytes});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final title = info == null
        ? 'Chương đã tải'
        : 'Chương ${info!.chapterNumberLabel}${info!.chapterTitle.isEmpty ? '' : ' • ${chapterSubtitle(info!.chapterTitle)}'}';
    final c = context.pf;
    return ListTile(
      key: ValueKey('download-$chapterId'),
      onTap: info == null ? null : () => openReaderGuarded(context, ref, info!.seriesId, chapterId),
      leading: Icon(Icons.offline_pin_outlined, color: c.successFg),
      title: Text(
        title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: PfText.bodySm.copyWith(color: c.onSurface),
      ),
      subtitle: Text(
        [
          if (bytes != null) CbzPackageService.formatBytes(bytes!),
          if (info != null) 'Tải ${timeAgo(info!.downloadedAt)}',
        ].join(' • '),
        style: PfText.labelMd.copyWith(color: c.onSurfaceMeta),
      ),
      trailing: IconButton(
        tooltip: 'Xoá chương đã tải',
        icon: Icon(Icons.delete_outline_rounded, color: c.onSurfaceMeta),
        onPressed: () async {
          await ref.read(cbzPackageServiceProvider).deleteOfflinePackage(chapterId);
          ref.read(downloadedChaptersProvider.notifier).remove(chapterId);
        },
      ),
    );
  }
}
