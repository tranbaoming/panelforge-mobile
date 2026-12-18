import 'dart:async';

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

/// M1 — Trang chủ "Truyện": hero charcoal (truyện nổi bật tuần), thẻ "Đọc tiếp" chồng lên hero,
/// thẻ tab Mới cập nhật / Dành cho bạn / Xếp hạng, thẻ Thể loại, Phổ biến hôm nay và Lịch ra tập.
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
        _HeroWithContinue(
          featured: featured,
          continueEntry: continueEntry,
          onOpenSeries: _openSeries,
          onContinue: (s, e) => context.push(readerPath(s.id, e.chapterId, language: e.language)),
        ),
        const SizedBox(height: PfSpace.cardGap),
        pad(
          _DiscoverCard(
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
          const SizedBox(height: PfSpace.cardGap),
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

/// Hero 260px (lướt ngang tối đa 3 bộ, chấm trang) + thẻ "Đọc tiếp" chồng lên hero 32px.
class _HeroWithContinue extends StatefulWidget {
  const _HeroWithContinue({
    required this.featured,
    required this.continueEntry,
    required this.onOpenSeries,
    required this.onContinue,
  });

  final List<SeriesItem> featured;
  final ({SeriesItem series, ReadingHistoryEntry entry})? continueEntry;
  final ValueChanged<SeriesItem> onOpenSeries;
  final void Function(SeriesItem, ReadingHistoryEntry) onContinue;

  @override
  State<_HeroWithContinue> createState() => _HeroWithContinueState();
}

class _HeroWithContinueState extends State<_HeroWithContinue> {
  final _controller = PageController();
  int _page = 0;
  Timer? _autoplay;

  @override
  void initState() {
    super.initState();
    if (widget.featured.length > 1) {
      _autoplay = Timer.periodic(const Duration(seconds: 6), (_) {
        if (!mounted || !_controller.hasClients) return;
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
    final hero = SizedBox(
      height: PfSpace.heroHeight,
      child: widget.featured.isEmpty
          ? PfStage(child: const SizedBox.expand())
          : Stack(
              children: [
                PageView.builder(
                  controller: _controller,
                  itemCount: widget.featured.length,
                  onPageChanged: (i) => setState(() => _page = i),
                  itemBuilder: (context, i) => _HeroSlide(
                    series: widget.featured[i],
                    bottomInset: widget.continueEntry == null ? PfSpace.lg : 48,
                    onOpen: () => widget.onOpenSeries(widget.featured[i]),
                  ),
                ),
                if (widget.featured.length > 1)
                  Positioned(
                    left: PfSpace.screenMargin,
                    bottom: widget.continueEntry == null ? PfSpace.sm : 40,
                    child: _Dots(count: widget.featured.length, index: _page),
                  ),
              ],
            ),
    );
    final entry = widget.continueEntry;
    if (entry == null) return hero;
    return Stack(
      children: [
        hero,
        Padding(
          padding: const EdgeInsets.fromLTRB(
            PfSpace.screenMargin,
            PfSpace.heroHeight - PfSpace.xxl,
            PfSpace.screenMargin,
            0,
          ),
          child: _ContinueCard(
            series: entry.series,
            entry: entry.entry,
            onTap: () => widget.onContinue(entry.series, entry.entry),
          ),
        ),
      ],
    );
  }
}

class _HeroSlide extends StatelessWidget {
  const _HeroSlide({required this.series, required this.bottomInset, required this.onOpen});

  final SeriesItem series;
  final double bottomInset;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final meta = [if (series.genres.isNotEmpty) series.genres.first, series.author].join(' · ');
    final url = series.coverUrl;
    return Semantics(
      label: 'Truyện nổi bật',
      child: GestureDetector(
        onTap: onOpen,
        child: PfStage(
          background: url == null || url.isEmpty
              ? null
              : Opacity(
                  opacity: 0.85,
                  child: Image.network(url, fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox()),
                ),
          padding: EdgeInsets.fromLTRB(PfSpace.screenMargin, PfSpace.lg, PfSpace.screenMargin, bottomInset + 16),
          child: Align(
            alignment: Alignment.bottomLeft,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        meta,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: PfText.labelMd.copyWith(color: PfColors.onStageMeta),
                      ),
                      const SizedBox(height: PfSpace.xs),
                      Text(
                        series.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: PfText.displayMd.copyWith(color: PfColors.onStage),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: PfSpace.md),
                PfPrimaryButton(label: 'Đọc ngay', compact: true, onPressed: onOpen),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Dots extends StatelessWidget {
  const _Dots({required this.count, required this.index});

  final int count;
  final int index;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Trang ${index + 1} trên $count',
      child: Row(
        children: [
          for (var i = 0; i < count; i++)
            AnimatedContainer(
              duration: PfMotion.stateChange,
              margin: const EdgeInsets.only(right: 6),
              width: i == index ? 16 : 6,
              height: 6,
              decoration: BoxDecoration(
                color: i == index ? PfColors.accent : PfColors.onStage.withValues(alpha: 0.35),
                borderRadius: PfRadius.pill,
              ),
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
          PfCover(title: series.title, imageUrl: series.coverUrl, width: 64, aspectRatio: 1),
          const SizedBox(width: PfSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('ĐỌC TIẾP', style: PfText.labelSm.copyWith(color: c.primary, letterSpacing: 0.6)),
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

/// Thẻ tab Mới cập nhật / Dành cho bạn / Xếp hạng.
class _DiscoverCard extends StatelessWidget {
  const _DiscoverCard({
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
    return PfCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PfUnderlineTabs(
            labels: const ['Mới cập nhật', 'Dành cho bạn', 'Xếp hạng'],
            selectedIndex: tab,
            onChanged: onTab,
          ),
          const SizedBox(height: PfSpace.md),
          AnimatedSwitcher(
            duration: PfMotion.stateChange,
            child: KeyedSubtree(key: ValueKey(tab), child: content),
          ),
        ],
      ),
    );
  }

  /// Chip ngày: Hôm nay, Hôm qua, rồi thứ của 5 ngày trước đó.
  List<String> _dayLabels() => [
    'Hôm nay',
    'Hôm qua',
    for (var d = 2; d < 7; d++) PfFormat.weekdayShort(now.subtract(Duration(days: d)).weekday),
  ];

  Widget _updatesPanel(BuildContext context) {
    final start = DateTime(now.year, now.month, now.day).subtract(Duration(days: dayChip));
    final end = start.add(const Duration(days: 1));
    final list = sections.recentlyUpdated.where((s) {
      final p = s.latestPublishedAt?.toLocal();
      return p != null && !p.isBefore(start) && p.isBefore(end);
    }).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PfChipBar(padding: EdgeInsets.zero, labels: _dayLabels(), selectedIndex: dayChip, onChanged: onDayChip),
        const SizedBox(height: PfSpace.md),
        _grid(context, list.take(_maxTiles).toList(), empty: 'Chưa có truyện cập nhật trong ngày này.'),
      ],
    );
  }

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
    if (list.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: PfSpace.xl),
        child: Text(
          empty,
          textAlign: TextAlign.center,
          style: PfText.bodyMd.copyWith(color: context.pf.onSurfaceMeta),
        ),
      );
    }
    return PfCoverGrid(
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
        height: 120 * 4 / 3 + 56,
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
              subtitleWidget: Row(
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

/// Lịch ra tập theo thứ: các bộ có tập phát hành vào thứ đó trong 7 ngày qua, kèm giờ phát hành thật.
/// (Lịch hẹn của nhà phát hành chưa có trong API catalog — TASK-41.)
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
    final weekAgo = now.subtract(const Duration(days: 7));
    final list =
        sections.all.where((s) {
          final p = s.latestPublishedAt?.toLocal();
          return p != null && p.isAfter(weekAgo) && p.weekday == weekday;
        }).toList()..sort((a, b) {
          final ta = a.latestPublishedAt!.toLocal();
          final tb = b.latestPublishedAt!.toLocal();
          return (ta.hour * 60 + ta.minute).compareTo(tb.hour * 60 + tb.minute);
        });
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
            PfCoverGrid(
              columns: 4,
              columnSpacing: PfSpace.sm,
              children: [
                for (final s in list.take(4))
                  PfCoverTile(
                    title: s.title,
                    imageUrl: s.coverUrl,
                    bottomShade: false,
                    subtitleMaxLines: 2,
                    subtitle: [
                      if (s.totalChapters > 0) PfFormat.episode(s.totalChapters),
                      PfFormat.time(s.latestPublishedAt!.toLocal()),
                    ].join(' · '),
                    onTap: () => onOpenSeries(s),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

/// Chip thứ vuông-tròn: đang chọn nền xanh đặc.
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
        borderRadius: PfRadius.tileAll,
        child: AnimatedContainer(
          duration: PfMotion.stateChange,
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? c.primary : c.surfaceContainerLow,
            borderRadius: PfRadius.tileAll,
            border: Border.all(color: selected ? c.primary : c.outline),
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
              PfStage(
                padding: const EdgeInsets.all(PfSpace.xl),
                child: Row(
                  children: [
                    PfCover(title: series.title, imageUrl: series.coverUrl, width: 72),
                    const SizedBox(width: PfSpace.lg),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const PfTag.newTag(),
                          const SizedBox(height: PfSpace.sm),
                          Text(series.title, style: PfText.headlineLg.copyWith(color: PfColors.onStage)),
                          Text(series.author, style: PfText.labelMd.copyWith(color: PfColors.onStageMeta)),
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
