import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../models/comic_model.dart';
import '../../navigation/read_guard.dart';
import '../../providers/api_providers.dart';
import '../../providers/catalog_providers.dart';
import '../../providers/library_sync_provider.dart';
import '../../services/preferences_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/forge_ui.dart';
import '../../widgets/motion.dart';
import 'ranking_page.dart';
import 'series_grid_page.dart';
import 'updates_by_day_page.dart';

/// Trang chủ của catalog công khai.
class ExplorePage extends ConsumerStatefulWidget {
  const ExplorePage({super.key});

  @override
  ConsumerState<ExplorePage> createState() => _ExplorePageState();
}

class _ExplorePageState extends ConsumerState<ExplorePage> {
  @override
  void initState() {
    super.initState();
    ref.listenManual<AsyncValue<List<SeriesItem>>>(catalogSeriesProvider, (_, next) {
      next.whenOrNull(
        data: (_) => ref.read(walletNotifierProvider.notifier).refresh(silent: true),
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

  void _openSeries(SeriesItem s) => context.push('/series/${s.id}');

  void _openGrid(String title, List<SeriesItem> list, CatalogSections sections) => SeriesGridPage.open(
    context,
    title: title,
    series: list,
    hotIds: sections.topBy((s) => s.viewsLast7Days).take(3).map((s) => s.id).toSet(),
  );

  @override
  Widget build(BuildContext context) {
    ref.watch(librarySyncProvider.select((state) => state.version));
    final catalog = ref.watch(catalogSeriesProvider);
    final items = catalog.asData?.value;

    final fromCache = ref.watch(catalogFromCacheProvider) && items != null;

    return Scaffold(
      backgroundColor: ForgeColors.bg,
      bottomNavigationBar: fromCache ? const _OfflineBanner() : null,
      body: RefreshIndicator(
        onRefresh: _refresh,
        color: ForgeColors.accent,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
          slivers: [
            const SliverToBoxAdapter(child: _TopBar()),
            if (items == null || items.isEmpty) ...[
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: catalog.hasError && items == null
                      ? ForgeEmptyState(
                          icon: Icons.cloud_off_rounded,
                          message: 'Không thể kết nối đến máy chủ',
                          actionLabel: 'Thử lại',
                          onAction: _refresh,
                        )
                      : catalog.isLoading && items == null
                      ? const HomeSkeleton()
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
    );
  }

  List<Widget> _buildSections(CatalogSections sections) {
    final hero = sections.featured;
    final spotlight = sections.spotlight;
    final genres = sections.genres;
    return [
      if (hero != null)
        SliverToBoxAdapter(
          child: _HeroBanner(series: hero, onOpen: () => _openSeries(hero)),
        ),
      SliverToBoxAdapter(child: _ContinueReading(all: sections.all)),
      SliverToBoxAdapter(
        child: _row(
          'Phổ biến',
          sections.topBy((series) => series.views),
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
              ForgeBlockTitle(title: 'Thể loại', onMore: () => context.push('/genres')),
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
                      onTap: () => _openGrid(genreLabel(genres[i].genre), genres[i].series, sections),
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
        child: _row('Truyện mới', sections.newest, onMore: () => _openGrid('Truyện mới', sections.newest, sections)),
      ),
      SliverToBoxAdapter(child: _ForYouTeaser(onTap: () => context.go('/for-you'))),
      const SliverToBoxAdapter(child: SizedBox(height: 24)),
    ];
  }

  Widget _row(String title, List<SeriesItem> list, {VoidCallback? onMore}) {
    if (list.isEmpty) return const SizedBox.shrink();

    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 740
            ? 4
            : constraints.maxWidth >= 540
            ? 3
            : 2;
        final cardWidth = (constraints.maxWidth - 32 - (columns - 1) * 12) / columns;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ForgeBlockTitle(title: title, onMore: onMore),
            SizedBox(
              height: cardWidth * 4 / 3 + 46 + textScaleExtra(context, 38),
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                scrollDirection: Axis.horizontal,
                itemCount: list.length.clamp(0, 12),
                separatorBuilder: (_, _) => const SizedBox(width: 12),
                itemBuilder: (context, i) => CoverTitleCard(
                  series: list[i],
                  width: cardWidth,
                  showStudio: false,
                  onTap: () => _openSeries(list[i]),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar();

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Material(
        color: ForgeColors.masthead,
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 12, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'PanelForge',
                        semanticsLabel: 'PANELFORGE',
                        style: ForgeText.heading(size: 34, color: ForgeColors.onMasthead),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Tìm truyện',
                      color: ForgeColors.onMasthead,
                      icon: const Icon(Icons.search_rounded, size: 26),
                      onPressed: () => context.go('/search'),
                    ),
                  ],
                ),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      Semantics(
                        selected: true,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                          decoration: BoxDecoration(color: ForgeColors.action, borderRadius: BorderRadius.circular(22)),
                          child: const Text(
                            'Trang truyện',
                            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                      TextButton(
                        style: TextButton.styleFrom(foregroundColor: ForgeColors.onMasthead),
                        onPressed: () => UpdatesByDayPage.open(context),
                        child: const Text('Mới cập nhật'),
                      ),
                      TextButton(
                        style: TextButton.styleFrom(foregroundColor: ForgeColors.onMasthead),
                        onPressed: () => RankingPage.open(context),
                        child: const Text('Xếp hạng'),
                      ),
                    ],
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

class _HeroBanner extends StatelessWidget {
  final SeriesItem series;
  final VoidCallback onOpen;
  const _HeroBanner({required this.series, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => SizedBox(
        height: (constraints.maxWidth * 0.83).clamp(282.0, 440.0) + textScaleExtra(context, 95),
        child: Stack(
          fit: StackFit.expand,
          children: [
            SeriesCover(series: series, radius: 0),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: [0.20, 0.52, 1],
                  colors: [Colors.transparent, Color(0x33251820), Color(0xFF251820)],
                ),
              ),
            ),
            Positioned(
              left: 22,
              right: 20,
              bottom: 16,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    series.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: ForgeText.heading(size: 37, color: ForgeColors.onMasthead),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    [
                      series.author,
                      '${series.totalChapters} chương',
                    ].where((text) => text.trim().isNotEmpty).join(' · '),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 14, color: ForgeColors.onMasthead),
                  ),
                  const SizedBox(height: 8),
                  FilledButton(
                    onPressed: onOpen,
                    style: FilledButton.styleFrom(
                      backgroundColor: ForgeColors.action,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                    ),
                    child: const Text('Xem bộ truyện'),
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

    final subtitle = e.lastPageNumber > 1
        ? 'Chương ${e.chapterNumberLabel} · Trang ${e.lastPageNumber}'
        : 'Chương ${e.chapterNumberLabel}';
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
      child: Material(
        color: ForgeColors.chip,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => context.push(readerPath(s.id, e.chapterId, language: e.language)),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Tiếp tục đọc', style: ForgeText.heading(size: 24)),
                const SizedBox(height: 6),
                Row(
                  children: [
                    SizedBox(width: 72, height: 54, child: SeriesCover(series: s, radius: 8)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: ForgeText.heading(size: 21),
                          ),
                          const SizedBox(height: 3),
                          Text(subtitle, style: TextStyle(color: ForgeColors.textSoft, fontSize: 13)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    Icon(Icons.chevron_right_rounded, color: ForgeColors.text),
                  ],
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
                    style: GoogleFonts.plusJakartaSans(fontSize: 14.5, color: ForgeColors.textSoft, height: 1.5),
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
                        style: GoogleFonts.bebasNeue(fontSize: 26, color: ForgeColors.text, letterSpacing: 1),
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
                const Icon(Icons.auto_stories_rounded, size: 44, color: ForgeColors.accent),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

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
          const Icon(Icons.cloud_off_rounded, size: 18, color: ForgeColors.muted),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Không có kết nối — đang hiển thị danh sách đã lưu. Kéo xuống để thử lại.',
              style: GoogleFonts.plusJakartaSans(fontSize: 12.5, color: ForgeColors.textSoft),
            ),
          ),
        ],
      ),
    );
  }
}
