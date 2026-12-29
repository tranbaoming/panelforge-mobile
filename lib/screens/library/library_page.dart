import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../design/pf_ui.dart';
import '../../models/comic_model.dart';
import '../../models/wallet_models.dart';
import '../../navigation/read_guard.dart';
import '../../providers/api_providers.dart';
import '../../providers/catalog_providers.dart';
import '../../providers/library_sync_provider.dart';
import '../../services/cbz_package_service.dart';
import '../../services/monetization_service.dart';
import '../../services/preferences_service.dart';

/// Sáu tab của M7.
enum LibraryTab {
  continueReading('Đọc tiếp'),
  following('Theo dõi'),
  readLater('Đọc sau'),
  favorites('Yêu thích'),
  purchased('Đã mua'),
  downloaded('Đã tải');

  const LibraryTab(this.label);
  final String label;
}

/// Tab Thư viện (M7): gom Đọc tiếp / Theo dõi / Đọc sau / Yêu thích / Đã mua / Đã tải.
/// "Sửa" bật chế độ xóa mục (Đọc tiếp xóa cả lịch sử vì máy chủ chỉ hỗ trợ xóa hết).
class LibraryPage extends ConsumerStatefulWidget {
  const LibraryPage({super.key, this.initialTab = LibraryTab.continueReading});

  final LibraryTab initialTab;

  @override
  ConsumerState<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends ConsumerState<LibraryPage> {
  late LibraryTab _tab = widget.initialTab;
  bool _editing = false;

  bool get _editable => _tab != LibraryTab.purchased;

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    // Đổi Theo dõi / Đọc sau / lịch sử ở nơi khác (hoặc đồng bộ máy chủ) → vẽ lại.
    ref.watch(librarySyncProvider.select((s) => s.version));
    final catalog = {for (final s in ref.watch(catalogSeriesProvider).asData?.value ?? const <SeriesItem>[]) s.id: s};
    return Scaffold(
      backgroundColor: c.surfaceContainer,
      appBar: PfRootTopBar(
        title: 'Thư viện',
        actions: [
          if (_editable)
            PfLinkButton(
              key: const ValueKey('library-edit'),
              label: _editing ? 'Xong' : 'Sửa',
              onPressed: () => setState(() => _editing = !_editing),
            ),
          const SizedBox(width: PfSpace.sm),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PfUnderlineTabs(
            scrollable: true,
            labels: [for (final t in LibraryTab.values) t.label],
            selectedIndex: _tab.index,
            onChanged: (i) => setState(() {
              _tab = LibraryTab.values[i];
              if (!_editable) _editing = false;
            }),
          ),
          Expanded(
            child: switch (_tab) {
              LibraryTab.continueReading => _ContinueReadingList(catalog: catalog, editing: _editing),
              LibraryTab.following => _SeriesIdList(
                tab: _tab,
                ids: PreferencesService.getFollows(),
                catalog: catalog,
                editing: _editing,
                onRemove: PreferencesService.toggleFollow,
                empty: 'Chưa theo dõi bộ nào. Bấm Theo dõi ở trang truyện để nhận tập mới.',
              ),
              LibraryTab.readLater => _SeriesIdList(
                tab: _tab,
                ids: PreferencesService.getBookmarks(),
                catalog: catalog,
                editing: _editing,
                onRemove: PreferencesService.toggleBookmark,
                empty: 'Danh sách Đọc sau đang trống.',
              ),
              LibraryTab.favorites => _SeriesIdList(
                tab: _tab,
                ids: PreferencesService.getFavorites(),
                catalog: catalog,
                editing: _editing,
                onRemove: PreferencesService.toggleFavorite,
                empty: 'Chưa có truyện yêu thích.',
              ),
              LibraryTab.purchased => _PurchasedList(catalog: catalog),
              LibraryTab.downloaded => _DownloadedList(catalog: catalog, editing: _editing),
            },
          ),
        ],
      ),
    );
  }
}

/// Tab trống: tranh minh hoạ, lời nhắn và nút (mặc định "Xem truyện" về Trang chủ).
class _Empty extends StatelessWidget {
  const _Empty(this.message, {this.action});

  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    return ListView(
      padding: const EdgeInsets.all(PfSpace.screenMargin),
      children: [
        PfCard(
          padding: EdgeInsets.zero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                decoration: BoxDecoration(
                  color: PfColors.paper,
                  border: Border(
                    bottom: BorderSide(color: c.pen, width: PfStroke.panel),
                  ),
                ),
                child: Image.asset(
                  'assets/images/thu-vien-trong.webp',
                  fit: BoxFit.cover,
                  cacheWidth: 1080,
                  excludeFromSemantics: true,
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(PfSpace.xl),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(message, style: PfText.bodyMd.copyWith(color: c.onSurfaceMeta)),
                    const SizedBox(height: PfSpace.lg),
                    action ?? PfPrimaryButton(label: 'Xem truyện', onPressed: () => context.go('/')),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Thẻ truyện trong lưới 2 cột: khung mực 3, bìa, tên, thông tin và một hành động.
class _BookCard extends StatelessWidget {
  const _BookCard({
    super.key,
    required this.title,
    required this.meta,
    required this.actionLabel,
    required this.onAction,
    this.imageUrl,
    this.onTap,
    this.removeKey,
    this.removeLabel,
    this.onRemove,
  });

  final String title;
  final String? imageUrl;
  final String meta;
  final String actionLabel;
  final VoidCallback onAction;
  final VoidCallback? onTap;

  /// Khác null khi đang "Sửa": thay hành động bằng nút Xóa.
  final VoidCallback? onRemove;
  final Key? removeKey;
  final String? removeLabel;

  static const _titleLines = 2;
  static const _metaLines = 2;

  /// Chiều cao thẻ theo bề rộng cột và cỡ chữ của máy, để hai thẻ cùng hàng luôn bằng nhau.
  static double heightFor(BuildContext context, double width) {
    final scaler = MediaQuery.textScalerOf(context);
    double lines(TextStyle s, int n) => (scaler.scale(s.fontSize!) * (s.height ?? 1.5)).ceilToDouble() * n;
    final cover = (width - 2 * (PfStroke.panel + PfSpace.md)) * 3 / 2;
    final action = lines(PfText.bodySm, 1) + PfSpace.xl;
    return 2 * PfStroke.panel +
        PfSpace.md +
        cover +
        PfSpace.sm +
        lines(PfText.titleMd, _titleLines) +
        lines(PfText.labelMd, _metaLines) +
        (action < 48 ? 48 : action) +
        PfSpace.sm;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    return PfCard(
      padding: const EdgeInsets.fromLTRB(PfSpace.md, PfSpace.md, PfSpace.md, 0),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PfCover(title: title, imageUrl: imageUrl),
          const SizedBox(height: PfSpace.sm),
          Text(
            title,
            maxLines: _titleLines,
            overflow: TextOverflow.ellipsis,
            style: PfText.titleMd.copyWith(color: c.onSurface),
          ),
          Text(
            meta,
            maxLines: _metaLines,
            overflow: TextOverflow.ellipsis,
            style: PfText.labelMd.copyWith(color: c.onSurfaceMeta),
          ),
          const Spacer(),
          onRemove == null
              ? PfLinkButton(label: actionLabel, onPressed: onAction)
              : IconButton(
                  key: removeKey,
                  tooltip: 'Xóa ${removeLabel ?? title}',
                  icon: Icon(Icons.remove_circle_rounded, color: c.errorFg),
                  onPressed: onRemove,
                ),
        ],
      ),
    );
  }
}

Widget _grid(List<Widget> cards) => LayoutBuilder(
  builder: (context, constraints) {
    const gap = PfSpace.md;
    // Điện thoại 2 cột; máy bảng thêm cột để bìa không quá to.
    final columns = (constraints.maxWidth / 240).ceil().clamp(2, 5);
    final width = (constraints.maxWidth - 2 * PfSpace.screenMargin - gap * (columns - 1)) / columns;
    return GridView.builder(
      padding: const EdgeInsets.all(PfSpace.screenMargin),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columns,
        crossAxisSpacing: gap,
        mainAxisSpacing: gap,
        mainAxisExtent: _BookCard.heightFor(context, width),
      ),
      itemCount: cards.length,
      itemBuilder: (_, i) => cards[i],
    );
  },
);

class _ContinueReadingList extends ConsumerWidget {
  const _ContinueReadingList({required this.catalog, required this.editing});

  final Map<String, SeriesItem> catalog;
  final bool editing;

  Future<void> _clear(BuildContext context) async {
    final ok = await showPfSheet<bool>(
      context,
      title: 'Xóa lịch sử đọc?',
      builder: (sheetContext) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Toàn bộ danh sách Đọc tiếp trên mọi thiết bị sẽ bị xóa. Không thể hoàn tác.',
            style: PfText.bodySm.copyWith(color: sheetContext.pf.onSurfaceMeta),
          ),
          const SizedBox(height: PfSpace.lg),
          PfPrimaryButton(
            key: const ValueKey('library-clear-history-confirm'),
            label: 'Xóa lịch sử đọc',
            expand: true,
            onPressed: () => Navigator.of(sheetContext).pop(true),
          ),
        ],
      ),
    );
    if (ok == true) await PreferencesService.clearReadingHistory();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final history = [...PreferencesService.getReadingHistory()]..sort((a, b) => b.readAt.compareTo(a.readAt));
    if (history.isEmpty) return const _Empty('Truyện bạn đang đọc sẽ hiện ở đây.');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (editing)
          Padding(
            padding: const EdgeInsets.fromLTRB(PfSpace.screenMargin, PfSpace.md, PfSpace.screenMargin, 0),
            child: PfOutlineButton(
              key: const ValueKey('library-clear-history'),
              label: 'Xóa lịch sử đọc',
              icon: const Icon(Icons.delete_outline_rounded, size: 18),
              onPressed: () => _clear(context),
            ),
          ),
        Expanded(
          child: _grid([
            for (final e in history)
              _BookCard(
                key: ValueKey('library-continue-${e.seriesId}'),
                title: catalog[e.seriesId]?.title ?? e.seriesTitle,
                imageUrl: catalog[e.seriesId]?.coverUrl,
                meta: '${PfFormat.episode(e.chapterNumber)} · trang ${e.lastPageNumber}/${e.totalPages}',
                onTap: () => context.push('/series/${e.seriesId}'),
                actionLabel: 'Đọc tiếp ›',
                onAction: () => openReaderGuarded(context, ref, e.seriesId, e.chapterId),
              ),
          ]),
        ),
      ],
    );
  }
}

class _SeriesIdList extends StatelessWidget {
  const _SeriesIdList({
    required this.tab,
    required this.ids,
    required this.catalog,
    required this.editing,
    required this.onRemove,
    required this.empty,
  });

  final LibraryTab tab;
  final Set<String> ids;
  final Map<String, SeriesItem> catalog;
  final bool editing;
  final Future<bool> Function(String seriesId) onRemove;
  final String empty;

  @override
  Widget build(BuildContext context) {
    if (ids.isEmpty) return _Empty(empty);
    final history = {for (final e in PreferencesService.getReadingHistory()) e.seriesId: e};
    return _grid([
      for (final id in ids)
        Builder(
          builder: (context) {
            final series = catalog[id];
            final title = series?.title ?? history[id]?.seriesTitle ?? 'Truyện';
            final latest = series?.chapters.isEmpty ?? true
                ? null
                : series!.chapters.map((c) => c.chapterNumber).reduce((a, b) => a > b ? a : b);
            final read = history[id];
            return _BookCard(
              key: ValueKey('library-${tab.name}-$id'),
              title: title,
              imageUrl: series?.coverUrl,
              meta: [
                if (latest != null) 'Mới nhất ${PfFormat.episode(latest)}',
                if (read != null) 'Đang đọc ${PfFormat.episode(read.chapterNumber)}',
                if (latest == null && read == null && series != null) series.author,
              ].join(' · '),
              onTap: () => context.push('/series/$id'),
              actionLabel: 'Xem ›',
              onAction: () => context.push('/series/$id'),
              removeKey: ValueKey('library-remove-$id'),
              onRemove: editing ? () => onRemove(id) : null,
            );
          },
        ),
    ]);
  }
}

class _PurchasedList extends ConsumerWidget {
  const _PurchasedList({required this.catalog});

  final Map<String, SeriesItem> catalog;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(authStateProvider).isAuthenticated) {
      return _Empty(
        'Đăng nhập để xem các tập bạn đã mua.',
        action: PfPrimaryButton(label: 'Đăng nhập', onPressed: () => context.push('/login?redirect=/library')),
      );
    }
    return ref
        .watch(purchasedEpisodesProvider)
        .when(
          loading: () => const PfListSkeleton(),
          error: (_, _) => ListView(
            padding: const EdgeInsets.all(PfSpace.screenMargin),
            children: [PfMessageCard.loadError(onAction: () => ref.invalidate(purchasedEpisodesProvider))],
          ),
          data: (items) {
            if (items.isEmpty) return const _Empty('Bạn chưa mua tập nào.');
            final bySeries = <String, List<PurchasedEpisode>>{};
            for (final p in items) {
              bySeries.putIfAbsent(p.seriesId, () => []).add(p);
            }
            return _grid([
              for (final MapEntry(key: id, value: eps) in bySeries.entries)
                _BookCard(
                  key: ValueKey('library-purchased-$id'),
                  title: eps.first.seriesTitle,
                  imageUrl: catalog[id]?.coverUrl ?? eps.first.seriesCoverUrl,
                  meta: '${eps.length} tập đã mua · ${PfFormat.vnd(eps.fold<int>(0, (a, p) => a + p.pricePaidVnd))}',
                  onTap: () => context.push('/series/$id'),
                  actionLabel: 'Xem ›',
                  onAction: () => context.push('/wallet/purchased'),
                ),
            ]);
          },
        );
  }
}

class _DownloadedList extends ConsumerWidget {
  const _DownloadedList({required this.catalog, required this.editing});

  final Map<String, SeriesItem> catalog;
  final bool editing;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ids = ref.watch(downloadedChaptersProvider);
    final sizes = ref.watch(downloadSizesProvider).asData?.value ?? const <String, int>{};
    final meta = PreferencesService.getOfflineChapterMeta();
    final items = [for (final id in ids) ?meta[id]]..sort((a, b) => b.downloadedAt.compareTo(a.downloadedAt));
    if (items.isEmpty) return const _Empty('Tải tập về để đọc khi không có mạng.');
    final total = sizes.values.fold<int>(0, (a, b) => a + b);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(PfSpace.screenMargin, PfSpace.md, PfSpace.screenMargin, 0),
          child: Text(
            '${items.length} tập · ${CbzPackageService.formatBytes(total)}',
            key: const ValueKey('library-downloads-total'),
            style: PfText.labelMd.copyWith(color: context.pf.onSurfaceMeta),
          ),
        ),
        Expanded(
          child: _grid([
            for (final info in items)
              _BookCard(
                key: ValueKey('library-download-${info.chapterId}'),
                title: catalog[info.seriesId]?.title ?? info.seriesTitle,
                imageUrl: catalog[info.seriesId]?.coverUrl,
                meta: [PfFormat.episode(info.chapterNumber), ?_bytesLabel(sizes[info.chapterId])].join(' · '),
                actionLabel: 'Đọc ›',
                onAction: () => openReaderGuarded(context, ref, info.seriesId, info.chapterId),
                removeKey: ValueKey('library-remove-download-${info.chapterId}'),
                removeLabel: PfFormat.episode(info.chapterNumber),
                onRemove: !editing
                    ? null
                    : () async {
                        await ref.read(cbzPackageServiceProvider).deleteOfflinePackage(info.chapterId);
                        ref.read(downloadedChaptersProvider.notifier).remove(info.chapterId);
                      },
              ),
          ]),
        ),
      ],
    );
  }
}

String? _bytesLabel(int? bytes) => bytes == null ? null : CbzPackageService.formatBytes(bytes);
