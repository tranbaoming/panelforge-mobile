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
      // fireImmediately chạy ngay trong initState (lúc cây đang dựng): mọi lần ghi provider
      // phải đợi sau frame, nếu không Riverpod báo "modify a provider while building".
      next.whenOrNull(
        data: (items) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            ref.read(walletNotifierProvider.notifier).refresh(silent: true);
            _maybeShowNewSeriesPromo(items);
          });
        },
        error: (e, _) {
          debugPrint('[Catalog Load Error] $e');
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) ref.read(isServerConnectedProvider.notifier).setConnected(false);
          });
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
    if (promo == null ||
        PreferencesService.getPromoSeenSeriesId() == promo.id) {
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
      backgroundColor: WebCatalogColors.panel,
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
                  SliverToBoxAdapter(child: _TopBar()),
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(
                      child: catalog.hasError && items == null
                          ? _CatalogEmpty(
                              icon: Icons.cloud_off_rounded,
                              message: 'Không thể kết nối đến máy chủ',
                              actionLabel: 'Thử lại',
                              onAction: _refresh,
                            )
                          : catalog.isLoading && items == null
                          ? const HomeSkeleton()
                          : const _CatalogEmpty(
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
      SliverToBoxAdapter(child: _TopBar()),
      SliverToBoxAdapter(
        child: ColoredBox(
          color: WebCatalogColors.header,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(12, 2, 12, 8),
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
                  style: TextButton.styleFrom(
                    foregroundColor: WebCatalogColors.onNight,
                  ),
                  child: const Text('Mới cập nhật'),
                ),
                TextButton(
                  onPressed: () => RankingPage.open(context),
                  style: TextButton.styleFrom(
                    foregroundColor: WebCatalogColors.onNight,
                  ),
                  child: const Text('Xếp hạng'),
                ),
                TextButton(
                  onPressed: () =>
                      _openGrid('Danh mục truyện', sections.all, sections),
                  style: TextButton.styleFrom(
                    foregroundColor: WebCatalogColors.onNight,
                  ),
                  child: const Text('Danh mục'),
                ),
              ],
            ),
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
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
                child: _CatalogHeading(
                  title: 'Thể loại',
                  onMore: () => context.push('/genres'),
                ),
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
                      labelColor: WebCatalogColors.ink,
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
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
          child: _CatalogHeading(title: title, onMore: onMore),
        ),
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
                    SizedBox(
                      width: cardWidth,
                      child: Semantics(
                        button: true,
                        child: InkWell(
                          onTap: () => _openSeries(series),
                          borderRadius: BorderRadius.circular(10),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              AspectRatio(
                                aspectRatio: 3 / 4,
                                child: _CatalogCover(
                                  series: series,
                                  radius: 10,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                series.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: WebCatalogColors.ink,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                '${series.totalChapters} chương',
                                style: const TextStyle(
                                  color: WebCatalogColors.muted,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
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

class _TopBar extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: WebCatalogColors.header,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 2, 8, 0),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'PanelForge',
                  style: GoogleFonts.newsreader(
                    fontSize: 34,
                    fontWeight: FontWeight.w700,
                    color: WebCatalogColors.onNight,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Tìm truyện',
                onPressed: () => context.push('/search'),
                icon: const Icon(
                  Icons.search_rounded,
                  color: WebCatalogColors.onNight,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Editorial art for the featured catalog story. Other series use their published covers.
class _CatalogCover extends StatelessWidget {
  const _CatalogCover({required this.series, this.radius = 0});

  final SeriesItem series;
  final double radius;

  @override
  Widget build(BuildContext context) {
    if (series.title != 'Bàn Cờ Trắng Đen') {
      return SeriesCover(series: series, radius: radius);
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Image.asset(
        'assets/catalog/ban-co-trang-den-hero.jpg',
        fit: BoxFit.cover,
      ),
    );
  }
}

class _HeroBanner extends StatelessWidget {
  const _HeroBanner({required this.series, required this.onOpen});

  final SeriesItem series;
  final ValueChanged<SeriesItem> onOpen;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        return Stack(
          children: [
            Positioned.fill(child: _CatalogCover(series: series)),
            const Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: [0.28, 0.64, 1],
                    colors: [
                      Colors.transparent,
                      Color(0xC030202A),
                      Color(0xF030202A),
                    ],
                  ),
                ),
              ),
            ),
            ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: (width * 0.88).clamp(330.0, 470.0),
              ),
              child: Align(
                alignment: Alignment.bottomLeft,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    width >= 680 ? 32 : 20,
                    104,
                    20,
                    20,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        series.title,
                        style: GoogleFonts.newsreader(
                          color: WebCatalogColors.onNight,
                          fontSize: width >= 680 ? 48 : 37,
                          fontWeight: FontWeight.w700,
                          height: 1.0,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '${series.author} · ${series.totalChapters} chương',
                        style: const TextStyle(
                          color: WebCatalogColors.onNight,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: () => onOpen(series),
                        style: FilledButton.styleFrom(
                          backgroundColor: WebCatalogColors.primary,
                          foregroundColor: WebCatalogColors.onNight,
                          minimumSize: const Size(44, 44),
                        ),
                        child: const Text('Xem bộ truyện'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _CatalogEmpty extends StatelessWidget {
  const _CatalogEmpty({
    required this.icon,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(24),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: WebCatalogColors.muted, size: 32),
        const SizedBox(height: 12),
        Text(
          message,
          textAlign: TextAlign.center,
          style: const TextStyle(color: WebCatalogColors.ink),
        ),
        if (actionLabel != null)
          TextButton(onPressed: onAction, child: Text(actionLabel!)),
      ],
    ),
  );
}

class _CatalogHeading extends StatelessWidget {
  const _CatalogHeading({required this.title, this.onMore});
  final String title;
  final VoidCallback? onMore;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: GoogleFonts.newsreader(
              color: WebCatalogColors.ink,
              fontSize: 27,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        if (onMore != null)
          TextButton(
            onPressed: onMore,
            style: TextButton.styleFrom(
              foregroundColor: WebCatalogColors.primary,
            ),
            child: const Text('Xem thêm'),
          ),
      ],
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
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      child: Material(
        color: WebCatalogColors.inset,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () =>
              context.push(readerPath(s.id, e.chapterId, language: e.language)),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _CatalogHeading(title: 'Tiếp tục đọc'),
                const SizedBox(height: 8),
                Row(
                  children: [
                    SizedBox(
                      width: 70,
                      height: 54,
                      child: _CatalogCover(series: s, radius: 8),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.newsreader(
                              color: WebCatalogColors.ink,
                              fontSize: 19,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            'Chương ${e.chapterNumberLabel}',
                            style: const TextStyle(
                              color: WebCatalogColors.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Icon(
                      Icons.chevron_right_rounded,
                      color: WebCatalogColors.ink,
                    ),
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
        color: WebCatalogColors.inset,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: WebCatalogColors.primary.withValues(alpha: 0.45),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      padding: const EdgeInsets.only(bottom: 18),
      child: InkWell(
        onTap: () => onOpen(series),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: _CatalogHeading(title: 'Đề xuất'),
            ),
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
                      color: WebCatalogColors.ink,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    series.fullSynopsis,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 14.5,
                      color: WebCatalogColors.muted,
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
        color: WebCatalogColors.inset,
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
                          color: WebCatalogColors.ink,
                          letterSpacing: 1,
                        ),
                      ),
                      Text(
                        'Xem gợi ý dành riêng cho bạn',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: WebCatalogColors.primary,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.auto_stories_rounded,
                  size: 44,
                  color: WebCatalogColors.primary,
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
      backgroundColor: WebCatalogColors.inset,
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
                  color: WebCatalogColors.primary,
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
                  color: WebCatalogColors.ink,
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
                  color: WebCatalogColors.muted,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 18),
              SizedBox(
                height: 50,
                child: ElevatedButton(
                  onPressed: () => Navigator.of(context).pop(true),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: WebCatalogColors.primary,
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
