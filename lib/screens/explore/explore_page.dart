import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../design/pf_ui.dart';
import '../../models/comic_model.dart';
import '../../navigation/read_guard.dart';
import '../../providers/api_providers.dart';
import '../../providers/catalog_providers.dart';
import '../../providers/library_sync_provider.dart';
import '../../providers/notification_providers.dart';
import '../../services/preferences_service.dart';
import 'schedule_page.dart';

/// M1 — Trang chủ "Truyện": truyện nổi bật tuần (bìa nghiêng), khung "Đọc tiếp",
/// tab Mới cập nhật / Dành cho bạn / Xếp hạng, khung Thể loại, Phổ biến hôm nay và Lịch ra tập.
/// Mọi khối dùng số liệu thật của catalog (lượt đọc, ngày phát hành) — không có số liệu giả.
class ExplorePage extends ConsumerStatefulWidget {
  const ExplorePage({super.key, this.now});

  /// Cố định "bây giờ" trong test.
  final DateTime? now;

  @override
  ConsumerState<ExplorePage> createState() => _ExplorePageState();
}

class _ExplorePageState extends ConsumerState<ExplorePage> {
  int _tab = 0;
  int _dayChip = 0;
  late int _scheduleWeekday = (widget.now ?? DateTime.now()).weekday;

  @override
  void initState() {
    super.initState();
    ref.listenManual<AsyncValue<List<SeriesItem>>>(catalogSeriesProvider, (_, next) {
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
    final promo = CatalogSections(items, now: widget.now).newSeriesPromo;
    if (promo == null || PreferencesService.getPromoSeenSeriesId() == promo.id) return;
    if (!(ModalRoute.of(context)?.isCurrent ?? false)) return;
    await PreferencesService.setPromoSeenSeriesId(promo.id);
    if (!mounted) return;
    final open = await showDialog<bool>(
      context: context,
      builder: (_) => _NewSeriesDialog(series: promo),
    );
    if (open == true && mounted) _openSeries(promo);
  }

  void _openSeries(SeriesItem s) => context.push('/series/${s.id}');

  @override
  Widget build(BuildContext context) {
    ref.watch(librarySyncProvider.select((state) => state.version));
    final catalog = ref.watch(catalogSeriesProvider);
    final items = catalog.asData?.value;
    final fromCache = ref.watch(catalogFromCacheProvider) && items != null;
    final unread = ref.watch(unreadNotificationCountProvider);

    final Widget body;
    if (items == null || items.isEmpty) {
      body = _EmptyBody(
        state: catalog.hasError && items == null
            ? _EmptyState.error
            : catalog.isLoading && items == null
            ? _EmptyState.loading
            : _EmptyState.empty,
        onRetry: _refresh,
      );
    } else {
      body = _buildCatalog(context, items, fromCache);
    }

    return Scaffold(
      appBar: PfRootTopBar(
        actions: [
          PfCircleIconButton(icon: Icons.search_rounded, tooltip: 'Tìm kiếm', onPressed: () => context.push('/search')),
          PfCircleIconButton(
            icon: Icons.notifications_outlined,
            tooltip: 'Thông báo',
            badgeCount: unread,
            onPressed: () => context.go('/notifications'),
          ),
        ],
      ),
      body: RefreshIndicator(onRefresh: _refresh, color: context.pf.primary, child: body),
    );
  }

  Widget _buildCatalog(BuildContext context, List<SeriesItem> items, bool fromCache) {
    final sections = CatalogSections(items, now: widget.now);
    final continueEntry = _continueReading(items);
    final featured = _featured(sections);

    Widget pad(Widget child) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: PfSpace.screenMargin),
      child: child,
    );

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: PfSpace.xxl),
      children: [
        if (fromCache)
          const PfOfflineBanner(
            key: ValueKey('offline-banner'),
            message: 'Không có kết nối — đang hiển thị danh sách đã lưu. Kéo xuống để thử lại.',
          ),
        if (featured.isNotEmpty) _FeaturedCarousel(featured: featured, onOpenSeries: _openSeries),
        if (continueEntry case (:final series, :final entry)) ...[
          const SizedBox(height: PfSpace.cardGap),
          pad(
            _ContinueCard(
              series: series,
              entry: entry,
              onTap: () => context.push(readerPath(series.id, entry.chapterId, language: entry.language)),
            ),
          ),
        ],
        const SizedBox(height: PfSpace.lg),
        pad(
          _DiscoverSection(
            key: const ValueKey('home-discover'),
            sections: sections,
            tab: _tab,
            dayChip: _dayChip,
            now: widget.now ?? DateTime.now(),
            onTab: (i) => setState(() => _tab = i),
            onDayChip: (i) => setState(() => _dayChip = i),
            onOpenSeries: _openSeries,
          ),
        ),
        if (sections.genres.isNotEmpty) ...[
          const SizedBox(height: PfSpace.xxl),
          pad(_GenresCard(genres: sections.genres.map((g) => g.genre).take(8).toList())),
        ],
        const SizedBox(height: PfSpace.cardGap),
        pad(_PopularTodayCard(sections: sections, onOpenSeries: _openSeries)),
        const SizedBox(height: PfSpace.cardGap),
        pad(
          _ScheduleCard(
            sections: sections,
            weekday: _scheduleWeekday,
            now: widget.now ?? DateTime.now(),
            onWeekday: (d) => setState(() => _scheduleWeekday = d),
            onOpenSeries: _openSeries,
          ),
        ),
      ],
    );
  }

  /// Bộ đọc gần nhất còn trong catalog.
  ({SeriesItem series, ReadingHistoryEntry entry})? _continueReading(List<SeriesItem> items) {
    final byId = {for (final s in items) s.id: s};
    for (final h in PreferencesService.getReadingHistory()) {
      final s = byId[h.seriesId];
      if (s != null) return (series: s, entry: h);
    }
    return null;
  }

  /// Tối đa 3 bộ cho hero: đọc nhiều nhất 7 ngày, chưa có thì nhiều lượt đọc nhất.
  List<SeriesItem> _featured(CatalogSections sections) {
    final week = sections.topBy((s) => s.viewsLast7Days);
    return (week.isNotEmpty ? week : sections.byViews).take(3).toList();
  }
}

enum _EmptyState { loading, error, empty }

class _EmptyBody extends StatelessWidget {
  const _EmptyBody({required this.state, required this.onRetry});

  final _EmptyState state;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(PfSpace.screenMargin),
      children: [
        switch (state) {
          _EmptyState.loading => const PfCard(child: PfCoverGridSkeleton()),
          _EmptyState.error => PfMessageCard.loadError(onAction: onRetry),
          _EmptyState.empty => const PfMessageCard(
            tone: PfTone.info,
            icon: Icons.menu_book_outlined,
            title: 'Chưa có bộ truyện nào được phát hành.',
          ),
        },
      ],
    );
  }
}

/// Truyện nổi bật (lướt ngang tối đa 3 bộ, chấm trang): bìa nghiêng bên trái, tên Bangers, nút "Đọc ngay".
class _FeaturedCarousel extends StatefulWidget {
  const _FeaturedCarousel({required this.featured, required this.onOpenSeries});

  final List<SeriesItem> featured;
  final ValueChanged<SeriesItem> onOpenSeries;

  @override
  State<_FeaturedCarousel> createState() => _FeaturedCarouselState();
}

class _FeaturedCarouselState extends State<_FeaturedCarousel> {
  final _controller = PageController();
  int _page = 0;
  Timer? _autoplay;

  @override
  void initState() {
    super.initState();
    if (widget.featured.length > 1) {
      _autoplay = Timer.periodic(const Duration(seconds: 6), (_) {
        if (!mounted || !_controller.hasClients || MediaQuery.disableAnimationsOf(context)) return;
        final next = (_page + 1) % widget.featured.length;
        _controller.animateToPage(next, duration: PfMotion.sheetEnter, curve: PfMotion.sheetEnterCurve);
      });
    }
  }

  @override
  void dispose() {
    _autoplay?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    // PageView cần chiều cao cố định: phần chữ cao theo cỡ chữ hệ thống, không thấp hơn bìa.
    final textHeight = MediaQuery.textScalerOf(context).scale(180);
    final height = PfSpace.xl + math.max(_FeaturedSlide.coverHeight + PfSpace.md, textHeight) + PfSpace.lg + 60;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: height,
          child: PageView.builder(
            controller: _controller,
            itemCount: widget.featured.length,
            onPageChanged: (i) => setState(() => _page = i),
            itemBuilder: (context, i) =>
                _FeaturedSlide(series: widget.featured[i], onOpen: () => widget.onOpenSeries(widget.featured[i])),
          ),
        ),
        if (widget.featured.length > 1) ...[
          const SizedBox(height: PfSpace.xs),
          _Dots(count: widget.featured.length, index: _page),
        ],
        Container(
          margin: const EdgeInsets.fromLTRB(PfSpace.screenMargin, PfSpace.md, PfSpace.screenMargin, 0),
          height: PfStroke.control,
          color: c.pen,
        ),
      ],
    );
  }
}

class _FeaturedSlide extends StatelessWidget {
  const _FeaturedSlide({required this.series, required this.onOpen});

  static const double coverWidth = 124;
  static const double coverHeight = coverWidth * 3 / 2;

  final SeriesItem series;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    final meta = [if (series.genres.isNotEmpty) series.genres.first, series.author].join(' · ');
    return Semantics(
      label: 'Truyện nổi bật',
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(PfSpace.screenMargin, PfSpace.xl, PfSpace.screenMargin, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Row(
                  children: [
                    const SizedBox(width: PfSpace.sm),
                    PfCover(title: series.title, imageUrl: series.coverUrl, width: coverWidth, tilted: true),
                    const SizedBox(width: PfSpace.xl),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.local_fire_department_outlined, size: 18, color: c.accentText),
                              const SizedBox(width: PfSpace.xs),
                              Expanded(
                                child: Text(
                                  series.viewsLast7Days > 0 ? 'ĐỌC NHIỀU TUẦN NÀY' : 'ĐỌC NHIỀU NHẤT',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: PfText.labelSm.copyWith(color: c.accentText, fontWeight: FontWeight.w800),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: PfSpace.xs),
                          Text(
                            series.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: PfText.featureTitle.copyWith(color: c.onSurface),
                          ),
                          const SizedBox(height: PfSpace.xs),
                          Text(
                            meta,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: PfText.bodySm.copyWith(fontSize: 13, color: c.onSurface),
                          ),
                          const SizedBox(height: PfSpace.xs),
                          _CountLine(series: series),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: PfSpace.lg),
              PfPrimaryButton(label: 'Đọc ngay', icon: Icons.play_arrow_outlined, expand: true, onPressed: onOpen),
              const SizedBox(height: PfSpace.xs),
            ],
          ),
        ),
      ),
    );
  }
}

/// "36 tập · 1,2 Tr lượt xem".
class _CountLine extends StatelessWidget {
  const _CountLine({required this.series});

  final SeriesItem series;

  @override
  Widget build(BuildContext context) => Text(
    [
      if (series.totalChapters > 0) '${PfFormat.grouped(series.totalChapters)} tập',
      '${PfFormat.compact(series.views)} lượt xem',
    ].join(' · '),
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: PfText.labelMd.copyWith(color: context.pf.onSurfaceMeta, fontFeatures: PfText.tabular),
  );
}

class _Dots extends StatelessWidget {
  const _Dots({required this.count, required this.index});

  final int count;
  final int index;

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    return Semantics(
      label: 'Trang ${index + 1} trên $count',
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 0; i < count; i++)
            AnimatedContainer(
              duration: PfMotion.stateChange,
              margin: const EdgeInsets.symmetric(horizontal: 3),
              width: i == index ? 20 : 8,
              height: 6,
              color: i == index ? c.marker : c.outlineStrong,
            ),
        ],
      ),
    );
  }
}

class _ContinueCard extends StatelessWidget {
  const _ContinueCard({required this.series, required this.entry, required this.onTap});

  final SeriesItem series;
  final ReadingHistoryEntry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    final hasPages = entry.totalPages > 0;
    final progress = hasPages ? entry.lastPageNumber / entry.totalPages : 0.0;
    final episode = 'Tập ${entry.chapterNumberLabel}';
    return PfCard(
      onTap: onTap,
      child: Row(
        children: [
          PfCover(title: series.title, imageUrl: series.coverUrl, width: 56),
          const SizedBox(width: PfSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('ĐỌC TIẾP', style: PfText.labelSm.copyWith(color: c.accentText, letterSpacing: 0.6)),
                const SizedBox(height: 2),
                Text(
                  series.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: PfText.titleMd.copyWith(color: c.onSurface),
                ),
                Text(
                  hasPages ? '$episode · trang ${entry.lastPageNumber}/${entry.totalPages}' : episode,
                  style: PfText.labelMd.copyWith(color: c.onSurfaceMeta, fontFeatures: PfText.tabular),
                ),
                if (hasPages) ...[const SizedBox(height: PfSpace.sm), PfProgressBar(value: progress)],
              ],
            ),
          ),
          const SizedBox(width: PfSpace.md),
          PfCircleIconButton(
            icon: Icons.play_arrow_rounded,
            tooltip: 'Đọc tiếp $episode',
            filled: true,
            onPressed: onTap,
          ),
        ],
      ),
    );
  }
}

/// Tab Mới cập nhật / Dành cho bạn / Xếp hạng.
class _DiscoverSection extends StatelessWidget {
  const _DiscoverSection({
    super.key,
    required this.sections,
    required this.tab,
    required this.dayChip,
    required this.now,
    required this.onTab,
    required this.onDayChip,
    required this.onOpenSeries,
  });

  final CatalogSections sections;
  final int tab;
  final int dayChip;
  final DateTime now;
  final ValueChanged<int> onTab;
  final ValueChanged<int> onDayChip;
  final ValueChanged<SeriesItem> onOpenSeries;

  static const _maxTiles = 6;

  @override
  Widget build(BuildContext context) {
    final Widget content = switch (tab) {
      0 => _updatesPanel(context),
      1 => _grid(
        context,
        sections.recommendedFor(PreferencesService.getReadingHistory()).take(_maxTiles).toList(),
        empty: 'Đọc vài bộ truyện để nhận đề xuất theo gu của bạn.',
      ),
      _ => _rankingPanel(context),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PfUnderlineTabs(
          labels: const ['Mới cập nhật', 'Dành cho bạn', 'Xếp hạng'],
          selectedIndex: tab,
          onChanged: onTab,
        ),
        const SizedBox(height: PfSpace.lg),
        AnimatedSwitcher(
          duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : PfMotion.stateChange,
          child: KeyedSubtree(key: ValueKey(tab), child: content),
        ),
      ],
    );
  }

  /// Ô lọc ngày: Tất cả, Hôm nay, Hôm qua, rồi thứ của 5 ngày trước đó.
  List<String> _dayLabels() => [
    'Tất cả',
    'Hôm nay',
    'Hôm qua',
    for (var d = 2; d < 7; d++) PfFormat.weekdayShort(now.subtract(Duration(days: d)).weekday),
  ];

  /// Mỗi ngày phát hành một khung, ngày mới trước.
  Widget _updatesPanel(BuildContext context) {
    final today = DateUtils.dateOnly(now);
    final only = dayChip == 0 ? null : DateUtils.addDaysToDate(today, 1 - dayChip);
    final byDay = <DateTime, List<SeriesItem>>{};
    for (final s in sections.recentlyUpdated) {
      final p = s.latestPublishedAt?.toLocal();
      if (p == null) continue;
      final day = DateUtils.dateOnly(p);
      if (only == null || day == only) byDay.putIfAbsent(day, () => []).add(s);
    }
    var left = _maxTiles;
    final panels = <Widget>[];
    for (final MapEntry(key: day, value: list) in byDay.entries) {
      if (left <= 0) break;
      if (panels.isNotEmpty) panels.add(const SizedBox(height: PfSpace.cardGap));
      panels.add(
        _DayPanel(day: day, total: list.length, children: [for (final s in list.take(left)) _updateRow(context, s)]),
      );
      left -= list.length;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PfChipBar(padding: EdgeInsets.zero, labels: _dayLabels(), selectedIndex: dayChip, onChanged: onDayChip),
        const SizedBox(height: PfSpace.lg),
        if (panels.isEmpty) _empty(context, 'Chưa có truyện cập nhật trong ngày này.') else ...panels,
      ],
    );
  }

  Widget _updateRow(BuildContext context, SeriesItem s) {
    final c = context.pf;
    final at = s.latestPublishedAt!.toLocal();
    return PfSeriesRow(
      title: s.title,
      imageUrl: s.coverUrl,
      tag: _tagFor(s),
      meta: [if (s.author.isNotEmpty) s.author, if (s.genres.isNotEmpty) s.genres.first].join(' · '),
      detail: Wrap(
        spacing: PfSpace.md,
        runSpacing: 2,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (s.totalChapters > 0)
            Text(PfFormat.episode(s.totalChapters), style: PfText.bodySm.copyWith(color: c.accentText)),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.schedule_outlined, size: 15, color: c.onSurfaceMeta),
              const SizedBox(width: PfSpace.xs),
              Text(
                PfFormat.time(at),
                style: PfText.labelMd.copyWith(color: c.onSurfaceMeta, fontFeatures: PfText.tabular),
              ),
            ],
          ),
        ],
      ),
      trailing: Icon(Icons.chevron_right_rounded, color: c.penText),
      onTap: () => onOpenSeries(s),
    );
  }

  Widget _empty(BuildContext context, String text) => PfCard(
    padding: const EdgeInsets.symmetric(horizontal: PfSpace.lg, vertical: PfSpace.xxl),
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: PfText.bodyMd.copyWith(color: context.pf.onSurfaceMeta),
    ),
  );

  Widget _rankingPanel(BuildContext context) {
    final week = sections.topBy((s) => s.viewsLast7Days);
    final list = (week.isNotEmpty ? week : sections.byViews).take(_maxTiles).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _grid(context, list, ranked: true, empty: 'Chưa có số liệu xếp hạng.'),
        Align(
          alignment: Alignment.centerRight,
          child: PfLinkButton(label: 'Xem bảng xếp hạng ›', onPressed: () => context.push('/ranking')),
        ),
      ],
    );
  }

  Widget _grid(BuildContext context, List<SeriesItem> list, {required String empty, bool ranked = false}) {
    if (list.isEmpty) return _empty(context, empty);
    return PfCoverGrid(
      columns: 2,
      columnSpacing: PfSpace.lg,
      rowSpacing: PfSpace.xl,
      children: [
        for (var i = 0; i < list.length; i++)
          PfCoverTile(
            title: list[i].title,
            imageUrl: list[i].coverUrl,
            subtitle: list[i].totalChapters > 0 ? PfFormat.episode(list[i].totalChapters) : null,
            tag: ranked ? PfTag('#${i + 1}') : _tagFor(list[i]),
            onTap: () => onOpenSeries(list[i]),
          ),
      ],
    );
  }

  Widget? _tagFor(SeriesItem s) {
    if (sections.isNew(s)) return const PfTag.newTag();
    if (sections.isUpdated(s)) return const PfTag.up();
    return null;
  }
}

/// Khung của một ngày phát hành: dải đầu ghi số ngày cỡ 24 màu cam, tháng năm và số truyện.
class _DayPanel extends StatelessWidget {
  const _DayPanel({required this.day, required this.total, required this.children});

  final DateTime day;
  final int total;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    return PfCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: PfSpace.lg, vertical: PfSpace.sm),
            decoration: BoxDecoration(
              color: c.surfaceContainerLow,
              border: Border(
                bottom: BorderSide(color: c.pen, width: PfStroke.panel),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text.rich(
                      TextSpan(
                        text: '${day.day}'.padLeft(2, '0'),
                        style: PfText.displayMd.copyWith(color: c.accentText, fontFeatures: PfText.tabular),
                        children: [
                          TextSpan(
                            text: '  tháng ${day.month} năm ${day.year}',
                            style: PfText.bodySm.copyWith(color: c.onSurface, fontWeight: FontWeight.w800),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Text('$total truyện', style: PfText.labelMd.copyWith(color: c.onSurface)),
              ],
            ),
          ),
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) Divider(height: 1, thickness: 1, color: c.outline),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: PfSpace.lg),
              child: children[i],
            ),
          ],
        ],
      ),
    );
  }
}

class _GenresCard extends StatelessWidget {
  const _GenresCard({required this.genres});

  final List<String> genres;

  @override
  Widget build(BuildContext context) {
    return PfSectionCard(
      title: 'Thể loại',
      onAction: () => context.push('/genres'),
      child: Wrap(
        spacing: PfSpace.sm,
        runSpacing: PfSpace.sm,
        children: [
          for (final g in genres)
            PfChip(
              label: g,
              onTap: () => context.push(Uri(path: '/genres', queryParameters: {'genre': g}).toString()),
            ),
        ],
      ),
    );
  }
}

class _PopularTodayCard extends StatelessWidget {
  const _PopularTodayCard({required this.sections, required this.onOpenSeries});

  final CatalogSections sections;
  final ValueChanged<SeriesItem> onOpenSeries;

  @override
  Widget build(BuildContext context) {
    final today = sections.popularToday;
    // Chưa ai đọc trong 24h → dùng tổng lượt đọc để khối không trống.
    final usingToday = today.isNotEmpty;
    final list = (usingToday ? today : sections.byViews).take(10).toList();
    final c = context.pf;
    return PfSectionCard(
      title: 'Phổ biến hôm nay',
      onAction: () => context.push('/ranking'),
      child: SizedBox(
        // Phần chữ dưới bìa cao theo cỡ chữ hệ thống.
        height: 120 * 3 / 2 + 18 + MediaQuery.textScalerOf(context).scale(42),
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: list.length,
          separatorBuilder: (_, _) => const SizedBox(width: PfSpace.md),
          itemBuilder: (context, i) {
            final s = list[i];
            final views = usingToday ? s.viewsLast1Day : s.views;
            return PfCoverTile(
              width: 120,
              title: s.title,
              imageUrl: s.coverUrl,
              titleMaxLines: 1,
              bottomShade: false,
              onTap: () => onOpenSeries(s),
              // Có đánh giá thì hiện sao như mockup; chưa ai chấm thì hiện lượt đọc.
              subtitleWidget: s.ratingCount > 0
                  ? PfRatingText(rating: s.ratingAverage)
                  : Row(
                      children: [
                        Icon(Icons.visibility_outlined, size: 15, color: c.onSurfaceMeta),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            PfFormat.compact(views),
                            maxLines: 1,
                            style: PfText.labelMd.copyWith(color: c.onSurfaceMeta, fontFeatures: PfText.tabular),
                          ),
                        ),
                      ],
                    ),
            );
          },
        ),
      ),
    );
  }
}

/// Lịch ra tập theo thứ: lịch hẹn của nhà phát hành + bộ có tập phát hành vào thứ đó trong 7 ngày qua ([slotsOn]).
class _ScheduleCard extends StatelessWidget {
  const _ScheduleCard({
    required this.sections,
    required this.weekday,
    required this.now,
    required this.onWeekday,
    required this.onOpenSeries,
  });

  final CatalogSections sections;
  final int weekday;
  final DateTime now;
  final ValueChanged<int> onWeekday;
  final ValueChanged<SeriesItem> onOpenSeries;

  @override
  Widget build(BuildContext context) {
    final list = slotsOn(sections.all, lastDateOfWeekday(now, weekday));
    const days = [
      DateTime.monday,
      DateTime.tuesday,
      DateTime.wednesday,
      DateTime.thursday,
      DateTime.friday,
      DateTime.saturday,
      DateTime.sunday,
    ];
    return PfSectionCard(
      title: 'Lịch ra tập',
      actionLabel: 'Xem cả tuần ›',
      onAction: () => context.push('/schedule'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              for (final d in days)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: _WeekdayChip(
                      label: PfFormat.weekdayShort(d),
                      selected: d == weekday,
                      onTap: () => onWeekday(d),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: PfSpace.md),
          if (list.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: PfSpace.lg),
              child: Text(
                'Không có tập nào ra vào ${PfFormat.weekdayShort(weekday) == 'CN' ? 'Chủ nhật' : 'thứ ${weekday + 1}'} tuần này.',
                textAlign: TextAlign.center,
                style: PfText.bodyMd.copyWith(color: context.pf.onSurfaceMeta),
              ),
            )
          else
            for (final (i, x) in list.take(4).indexed) ...[
              if (i > 0) Divider(height: 1, thickness: 1, color: context.pf.outline),
              PfSeriesRow(
                title: x.series.title,
                imageUrl: x.series.coverUrl,
                meta: x.series.genres.isEmpty ? null : x.series.genres.first,
                detail: Text(
                  [
                    if (x.series.totalChapters > 0) PfFormat.episode(x.series.totalChapters),
                    if (x.time != null) PfFormat.time(x.time!),
                  ].join(' · '),
                  style: PfText.bodySm.copyWith(color: context.pf.accentText, fontFeatures: PfText.tabular),
                ),
                trailing: Icon(Icons.chevron_right_rounded, color: context.pf.penText),
                onTap: () => onOpenSeries(x.series),
              ),
            ],
        ],
      ),
    );
  }
}

/// Ô thứ: đang chọn nền cam đặc, viền mực.
class _WeekdayChip extends StatelessWidget {
  const _WeekdayChip({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        borderRadius: PfRadius.controlAll,
        child: AnimatedContainer(
          duration: PfMotion.stateChange,
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? c.primary : c.surfaceContainer,
            borderRadius: PfRadius.controlAll,
            border: Border.all(color: selected ? c.pen : c.outlineStrong, width: PfStroke.control),
          ),
          child: Text(
            label,
            style: PfText.labelMd.copyWith(
              color: selected ? c.onPrimary : c.onSurfaceSecondary,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}

/// Popup giới thiệu bộ truyện mới (một lần mỗi bộ).
class _NewSeriesDialog extends StatelessWidget {
  const _NewSeriesDialog({required this.series});

  final SeriesItem series;

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    return Dialog(
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(PfSpace.xl),
                decoration: BoxDecoration(
                  color: c.surfaceContainerLow,
                  border: Border(
                    bottom: BorderSide(color: c.pen, width: PfStroke.panel),
                  ),
                ),
                child: Row(
                  children: [
                    PfCover(title: series.title, imageUrl: series.coverUrl, width: 88, tilted: true),
                    const SizedBox(width: PfSpace.xl),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const PfTag.newTag(),
                          const SizedBox(height: PfSpace.sm),
                          Text(series.title, style: PfText.featureTitle.copyWith(color: c.onSurface)),
                          Text(series.author, style: PfText.bodySm.copyWith(color: c.onSurface)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(PfSpace.xl),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      series.synopsisQuote,
                      maxLines: 4,
                      overflow: TextOverflow.ellipsis,
                      style: PfText.bodyMd.copyWith(color: c.onSurfaceSecondary),
                    ),
                    const SizedBox(height: PfSpace.xl),
                    PfPrimaryButton(label: 'Đọc', expand: true, onPressed: () => Navigator.of(context).pop(true)),
                    const SizedBox(height: PfSpace.sm),
                    TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Để sau')),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
