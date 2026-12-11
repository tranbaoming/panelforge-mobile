import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/theme/web_reader_colors.dart';
import '../../models/comic_model.dart';
import '../../navigation/read_guard.dart';
import '../../providers/api_providers.dart';
import '../../providers/catalog_providers.dart';
import '../../providers/library_sync_provider.dart';
import '../../services/preferences_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/forge_ui.dart';
import '../../widgets/motion.dart';
import '../../widgets/wallet_chip.dart';
import 'ranking_page.dart';
import 'series_grid_page.dart';
import 'updates_by_day_page.dart';

/// Trang chủ: banner truyện nổi bật full-bleed, popup giới thiệu truyện mới, các hàng bìa lớn cuộn ngang,
/// thể loại dạng ảnh tròn, khối "Đề xuất" nổi bật và hàng "Truyện mới".
class ExplorePage extends ConsumerStatefulWidget {
  const ExplorePage({super.key});

  @override
  ConsumerState<ExplorePage> createState() => _ExplorePageState();
}

class _ExplorePageState extends ConsumerState<ExplorePage> {
  @override
  void initState() {
    super.initState();
    ref.listenManual<AsyncValue<List<SeriesItem>>>(catalogSeriesProvider, (
      _,
      next,
    ) {
      next.whenOrNull(
        data: (items) {
          ref.read(walletNotifierProvider.notifier).refresh(silent: true);
          WidgetsBinding.instance.addPostFrameCallback(
            (_) => _maybeShowNewSeriesPromo(items),
          );
        },
        error: (e, _) {
          debugPrint('[Catalog Load Error] $e');
          ref.read(isServerConnectedProvider.notifier).setConnected(false);
        },
      );
    }, fireImmediately: true);
  }

  Future<void> _refresh() async {
    ref.invalidate(catalogSeriesProvider);
    try {
      await Future.wait([
        ref.read(catalogSeriesProvider.future),
        ref.read(librarySyncProvider.notifier).refreshReadingHistory(),
      ]);
    } catch (_) {
      // Trạng thái lỗi đã hiển thị qua provider.
    }
  }

  /// Popup "Truyện mới" — mỗi bộ mới (tạo trong 30 ngày) chỉ hiện một lần.
  Future<void> _maybeShowNewSeriesPromo(List<SeriesItem> items) async {
    if (!mounted) return;
    final promo = CatalogSections(items).newSeriesPromo;
    if (promo == null || PreferencesService.getPromoSeenSeriesId() == promo.id) {
      return;
    }
    if (!(ModalRoute.of(context)?.isCurrent ?? false)) return;
    await PreferencesService.setPromoSeenSeriesId(promo.id);
    if (!mounted) return;
    final open = await showDialog<bool>(
      context: context,
      builder: (_) => _NewSeriesPromoDialog(series: promo),
    );
    if (open == true && mounted) _openSeries(promo);
  }

  void _openSeries(SeriesItem s) => context.push('/series/${s.id}');

  void _openGrid(
    String title,
    List<SeriesItem> list,
    CatalogSections sections,
  ) => SeriesGridPage.open(
    context,
    title: title,
    series: list,
    hotIds: sections
        .topBy((s) => s.viewsLast7Days)
        .take(3)
        .map((s) => s.id)
        .toSet(),
  );

  @override
  Widget build(BuildContext context) {
    ref.watch(librarySyncProvider.select((state) => state.version));
    final catalog = ref.watch(catalogSeriesProvider);
    final items = catalog.asData?.value;

    final fromCache = ref.watch(catalogFromCacheProvider) && items != null;

    return Scaffold(
      backgroundColor: ForgeColors.isDark
          ? WebCatalogColors.night
          : WebCatalogColors.paper,
      bottomNavigationBar: fromCache ? const _OfflineBanner() : null,
      body: RefreshIndicator(
        onRefresh: _refresh,
        color: ForgeColors.accent,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1600),
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(
                parent: BouncingScrollPhysics(),
              ),
              slivers: [
                if (items == null || items.isEmpty) ...[
                  SliverToBoxAdapter(
                    child: SafeArea(bottom: false, child: _TopBar()),
                  ),
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(
                      child: catalog.isLoading && items == null
                          ? const HomeSkeleton()
                          : catalog.hasError && items == null
                          ? ForgeEmptyState(
                              icon: Icons.cloud_off_rounded,
                              message: 'Không thể kết nối đến máy chủ',
                              actionLabel: 'Thử lại',
                              onAction: _refresh,
                            )
                          : const ForgeEmptyState(
                              icon: Icons.menu_book_outlined,
                              message: 'Chưa có bộ truyện nào được phát hành.',
                            ),
                    ),
                  ),
                ] else
                  ..._buildSections(CatalogSections(items)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _buildSections(CatalogSections sections) {
    final hero = sections.featured;
    final spotlight = sections.spotlight;
    final genres = sections.genres;
    return [
      SliverToBoxAdapter(child: SafeArea(bottom: false, child: _TopBar())),
      SliverToBoxAdapter(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          child: Row(
            children: [
              Semantics(
                selected: true,
                child: const Chip(
                  backgroundColor: WebCatalogColors.primary,
                  side: BorderSide.none,
                  shape: StadiumBorder(),
                  label: Text(
                    'Trang truyện',
                    style: TextStyle(color: WebCatalogColors.onNight),
                  ),
                ),
              ),
              TextButton(
                onPressed: () => UpdatesByDayPage.open(context),
                child: const Text('Mới cập nhật'),
              ),
              TextButton(
                onPressed: () => RankingPage.open(context),
                child: const Text('Xếp hạng'),
              ),
              TextButton(
                onPressed: () =>
                    _openGrid('Danh mục truyện', sections.all, sections),
                child: const Text('Danh mục'),
              ),
            ],
          ),
        ),
      ),
      if (hero != null)
        SliverToBoxAdapter(
          child: _HeroBanner(series: hero, onOpen: _openSeries),
        ),
      SliverToBoxAdapter(child: _ContinueReading(all: sections.all)),
      SliverToBoxAdapter(
        child: _row(
          'Phổ biến',
          sections.byViews,
          // Giống tab "Xếp hạng" bản web: lượt đọc Ngày / Tuần / Tháng.
          onMore: () => RankingPage.open(context),
        ),
      ),
      SliverToBoxAdapter(
        child: _row(
          'Mới cập nhật',
          sections.recentlyUpdated,
          // Giống tab "Mới cập nhật" bản web: nhóm theo ngày ra chương.
          onMore: () => UpdatesByDayPage.open(context),
        ),
      ),
      if (genres.isNotEmpty)
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ForgeBlockTitle(
                title: 'Thể loại',
                onMore: () => context.push('/genres'),
              ),
              SizedBox(
                height: 132 + textScaleExtra(context, 40),
                child: ListView.separated(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  scrollDirection: Axis.horizontal,
                  itemCount: genres.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (_, i) => FadeSlideIn(
                    index: i,
                    horizontal: true,
                    child: GenreAvatar(
                      genre: genres[i].genre,
                      cover: genres[i].series.first,
                      onTap: () => _openGrid(
                        genreLabel(genres[i].genre),
                        genres[i].series,
                        sections,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      if (spotlight != null)
        SliverToBoxAdapter(
          child: _SpotlightBlock(series: spotlight, onOpen: _openSeries),
        ),
      SliverToBoxAdapter(
        child: _row(
          'Truyện mới',
          sections.newest,
          onMore: () => _openGrid('Truyện mới', sections.newest, sections),
        ),
      ),
      SliverToBoxAdapter(
        child: _ForYouTeaser(onTap: () => context.go('/for-you')),
      ),
      const SliverToBoxAdapter(child: SizedBox(height: 24)),
    ];
  }

  Widget _row(String title, List<SeriesItem> list, {VoidCallback? onMore}) {
    if (list.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ForgeBlockTitle(title: title, onMore: onMore),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              final columns = switch (width + 32) {
                >= 1024 => 6,
                >= 768 => 4,
                >= 640 => 3,
                _ => 2,
              };
              final cardWidth = (width - 16 * (columns - 1)) / columns;
              return Wrap(
                spacing: 16,
                runSpacing: 24,
                children: [
                  for (final series in list.take(columns == 2 ? 4 : columns))
                    CoverTitleCard(
                      width: cardWidth,
                      series: series,
                      showStudio: false,
                      pillLabel: '${series.totalChapters} chương',
                      onTap: () => _openSeries(series),
                    ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

/// Thanh trên cùng (logo + Ví) khi chưa có banner (đang tải / lỗi / trống).
class _TopBar extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authed = ref.watch(authStateProvider).isAuthenticated;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      child: Row(
        children: [
          const ForgeBrandLogo(),
          const Spacer(),
          if (authed) const WalletChip(isServerConnected: true),
        ],
      ),
    );
  }
}

class _HeroBanner extends StatelessWidget {
  final SeriesItem series;
  final void Function(SeriesItem) onOpen;
  const _HeroBanner({required this.series, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final genre = series.genres.firstOrNull;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Material(
        color: WebCatalogColors.stage,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: WebCatalogColors.edgeDark),
        ),
        clipBehavior: Clip.antiAlias,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 720;
            final cover = AspectRatio(
              aspectRatio: wide ? 1.6 : 1.9,
              child: SeriesCover(series: series, radius: 0),
            );
            final details = Padding(
              padding: EdgeInsets.all(wide ? 28 : 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    series.title,
                    style: GoogleFonts.newsreader(
                      color: WebCatalogColors.onNight,
                      fontSize: wide ? 40 : 30,
                      fontWeight: FontWeight.w700,
                      height: 1.05,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    [
                      series.author,
                      ?genre,
                      '${series.totalChapters} chương',
                    ].where((part) => part.isNotEmpty).join(' · '),
                    style: const TextStyle(
                      color: WebCatalogColors.onNightMuted,
                      fontSize: 13,
                    ),
                  ),
                  if (series.fullSynopsis.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text(
                      series.fullSynopsis,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: WebCatalogColors.onNightMuted,
                        height: 1.45,
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: () => onOpen(series),
                    style: FilledButton.styleFrom(
                      backgroundColor: WebCatalogColors.primary,
                      foregroundColor: WebCatalogColors.onNight,
                      minimumSize: const Size(44, 44),
                    ),
                    icon: const Icon(Icons.menu_book_outlined, size: 16),
                    label: const Text('Xem bộ truyện'),
                  ),
                ],
              ),
            );
            return wide
                ? Row(
                    children: [
                      Expanded(flex: 5, child: cover),
                      Expanded(flex: 4, child: details),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [cover, details],
                  );
          },
        ),
      ),
    );
  }
}

/// "Tiếp tục đọc" gọn: chỉ hiện khi lịch sử đọc có bộ còn trong catalog.
class _ContinueReading extends StatelessWidget {
  final List<SeriesItem> all;
  const _ContinueReading({required this.all});

  @override
  Widget build(BuildContext context) {
    ReadingHistoryEntry? entry;
    SeriesItem? series;
    for (final h in PreferencesService.getReadingHistory()) {
      final match = all.where((s) => s.id == h.seriesId);
      if (match.isNotEmpty) {
        entry = h;
        series = match.first;
        break;
      }
    }
    if (entry == null || series == null) return const SizedBox.shrink();
    final e = entry;
    final s = series;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Material(
        color: ForgeColors.surface,
        shape: ContinuousRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: ForgeColors.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => context.push(readerPath(s.id, e.chapterId)),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              children: [
                SizedBox(
                  width: 48,
                  height: 64,
                  child: SeriesCover(series: s, radius: 6),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Tiếp tục đọc',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: ForgeColors.muted,
                        ),
                      ),
                      Text(
                        s.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: ForgeColors.text,
                        ),
                      ),
                      Text(
                        e.lastPageNumber > 1
                            ? 'Chương ${e.chapterNumberLabel} • Trang ${e.lastPageNumber} • ${timeAgo(e.readAt)}'
                            : 'Chương ${e.chapterNumberLabel} • ${timeAgo(e.readAt)}',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          color: ForgeColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: ForgeColors.chip,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.play_arrow_rounded,
                    color: ForgeColors.text,
                    size: 22,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Khối "Đề xuất": thẻ nền #1E2330 viền cam mảnh — ảnh lớn + tên + đoạn giới thiệu ngắn.
class _SpotlightBlock extends StatelessWidget {
  final SeriesItem series;
  final void Function(SeriesItem) onOpen;
  const _SpotlightBlock({required this.series, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 24, 16, 0),
      decoration: BoxDecoration(
        color: ForgeColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: ForgeColors.accent.withValues(alpha: 0.45)),
      ),
      clipBehavior: Clip.antiAlias,
      padding: const EdgeInsets.only(bottom: 18),
      child: InkWell(
        onTap: () => onOpen(series),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const ForgeBlockTitle(title: 'Đề xuất'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AspectRatio(
                    aspectRatio: 16 / 10,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: SeriesCover(series: series, radius: 0),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    series.title,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: ForgeColors.text,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    series.fullSynopsis,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 14.5,
                      color: ForgeColors.textSoft,
                      height: 1.5,
                    ),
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

/// Banner cuối trang dẫn sang tab "Dành cho bạn".
class _ForYouTeaser extends StatelessWidget {
  final VoidCallback onTap;
  const _ForYouTeaser({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 28, 16, 0),
      child: Material(
        color: ForgeColors.surface,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'CHƯA BIẾT ĐỌC GÌ?',
                        style: GoogleFonts.bebasNeue(
                          fontSize: 26,
                          color: ForgeColors.text,
                          letterSpacing: 1,
                        ),
                      ),
                      Text(
                        'Xem gợi ý dành riêng cho bạn',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: ForgeColors.accent,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.auto_stories_rounded,
                  size: 44,
                  color: ForgeColors.accent,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Popup giới thiệu truyện mới: ảnh bìa, "TRUYỆN MỚI 📣", tên truyện, một nút "Đọc".
class _NewSeriesPromoDialog extends StatelessWidget {
  final SeriesItem series;
  const _NewSeriesPromoDialog({required this.series});

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: ForgeColors.surface,
      insetPadding: const EdgeInsets.symmetric(horizontal: 32, vertical: 40),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Stack(
                children: [
                  AspectRatio(
                    aspectRatio: 4 / 3,
                    child: SeriesCover(series: series, radius: 12),
                  ),
                  Positioned(
                    top: 6,
                    right: 6,
                    child: IconButton.filledTonal(
                      tooltip: 'Đóng',
                      style: IconButton.styleFrom(
                        backgroundColor: Colors.black54,
                      ),
                      icon: const Icon(
                        Icons.close_rounded,
                        color: Colors.white,
                        size: 18,
                      ),
                      onPressed: () => Navigator.of(context).pop(false),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                'TRUYỆN MỚI 📣',
                textAlign: TextAlign.center,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: ForgeColors.accent,
                  letterSpacing: 0.5,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '“${series.title}”',
                textAlign: TextAlign.center,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  color: ForgeColors.text,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                series.fullSynopsis,
                textAlign: TextAlign.center,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 14,
                  color: ForgeColors.textSoft,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 18),
              SizedBox(
                height: 50,
                child: ElevatedButton(
                  onPressed: () => Navigator.of(context).pop(true),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: ForgeColors.accent,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(25),
                    ),
                    textStyle: GoogleFonts.plusJakartaSans(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  child: const Text('Đọc'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Đang xem catalog đã lưu vì không kết nối được máy chủ.
class _OfflineBanner extends StatelessWidget {
  const _OfflineBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('offline-banner'),
      color: ForgeColors.surface,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          const Icon(
            Icons.cloud_off_rounded,
            size: 18,
            color: ForgeColors.muted,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Không có kết nối — đang hiển thị danh sách đã lưu. Kéo xuống để thử lại.',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12.5,
                color: ForgeColors.textSoft,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
