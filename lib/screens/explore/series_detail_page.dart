import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../design/pf_ui.dart';
import '../../models/api_dtos.dart';
import '../../models/comic_model.dart';
import '../../navigation/read_guard.dart';
import '../../providers/api_providers.dart';
import '../../providers/catalog_providers.dart';
import '../../providers/library_sync_provider.dart';
import '../../providers/notification_providers.dart';
import '../../services/api_client.dart';
import '../../services/app_info.dart';
import '../../services/preferences_service.dart';
import '../../widgets/forge_ui.dart' show chapterSubtitle;
import '../../widgets/offline_download.dart';

/// Ấn bản ngôn ngữ của một bộ truyện, tóm tắt cho sheet Ngôn ngữ đọc.
class EditionSummary {
  const EditionSummary({required this.language, required this.isOriginal, this.firstPaid, this.priceVnd = 0});

  final String language;
  final bool isOriginal;

  /// Tập trả phí đầu tiên ở ấn bản này (null = miễn phí toàn bộ).
  final ChapterItem? firstPaid;
  final int priceVnd;

  String get description {
    final parts = <String>[
      if (isOriginal) 'Bản gốc',
      if (firstPaid == null) 'Miễn phí' else 'Trả phí từ ${PfFormat.episode(firstPaid!.chapterNumber).toLowerCase()}',
      if (firstPaid != null && priceVnd > 0) '${PfFormat.vnd(priceVnd)}/tập',
    ];
    return parts.join(' · ');
  }
}

/// Ấn bản đã phát hành (có ít nhất một tập), bản gốc trước.
List<EditionSummary> seriesEditions(List<ChapterItem> chapters, {String? originalLanguage}) {
  final langs = <String>{
    for (final ch in chapters)
      for (final opt in ch.languages) opt.language,
  };
  if (langs.isEmpty) langs.add(originalLanguage ?? 'vi');
  final ascending = [...chapters]..sort((a, b) => a.chapterNumber.compareTo(b.chapterNumber));
  final ordered = orderContentLanguages(langs);
  if (originalLanguage != null && ordered.remove(originalLanguage)) ordered.insert(0, originalLanguage);
  return [
    for (final lang in ordered)
      () {
        final inLang = ascending.where((c) => c.languages.isEmpty || c.optionFor(lang) != null);
        final paid = inLang.where((c) => c.isLockedFor(lang)).firstOrNull;
        return EditionSummary(
          language: lang,
          isOriginal: lang == originalLanguage,
          firstPaid: paid,
          priceVnd: paid?.priceVndFor(lang) ?? 0,
        );
      }(),
  ];
}

/// M4 — Chi tiết truyện (`/series/:id`).
class SeriesDetailPage extends ConsumerStatefulWidget {
  const SeriesDetailPage({super.key, required this.seriesId, this.now});

  final String seriesId;

  /// Mốc giờ cho nhãn UP (test).
  final DateTime? now;

  @override
  ConsumerState<SeriesDetailPage> createState() => _SeriesDetailPageState();
}

class _SeriesDetailPageState extends ConsumerState<SeriesDetailPage> {
  PublicSeriesDetailDto? _detail;
  SeriesItem? _series;
  bool _loading = true;
  bool _failed = false;
  bool _newestFirst = true;
  bool _synopsisExpanded = false;
  bool _ratingSaving = false;
  late double _ratingAverage = 0;
  late int _ratingCount = 0;
  int _myRating = 0;
  String _language = PreferencesService.getContentLanguage();

  @override
  void initState() {
    super.initState();
    _load();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(librarySyncProvider.notifier).refreshReadingHistory();
      if (PreferencesService.isFollowing(widget.seriesId)) {
        ref.read(followUpdatesProvider.notifier).markSeen(widget.seriesId);
      }
    });
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final detail = await ref.read(catalogServiceProvider).getSeriesDetail(widget.seriesId, lang: _language);
      if (!mounted) return;
      setState(() {
        _detail = detail;
        _series = SeriesItem.fromPublicDetailDto(detail);
        _ratingAverage = detail.ratingAverage;
        _ratingCount = detail.ratingCount;
        _myRating = detail.myRating ?? 0;
        _loading = false;
      });
      ref.read(isServerConnectedProvider.notifier).state = true;
    } catch (e) {
      debugPrint('[SeriesDetail API Error] $e');
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
      ref.read(isServerConnectedProvider.notifier).state = false;
    }
  }

  // ── Ấn bản ngôn ngữ ───────────────────────────────────────────────────

  /// Ấn bản dùng cho một tập: ngôn ngữ đang chọn nếu tập có, không thì ấn bản đầu tiên của tập.
  String _editionOf(ChapterItem chapter) {
    if (chapter.optionFor(_language) != null) return _language;
    if (chapter.languages.isNotEmpty) return chapter.languages.first.language;
    return _language;
  }

  Future<void> _pickLanguage(List<EditionSummary> editions) async {
    final picked = await showPfSheet<String>(
      context,
      title: 'Ngôn ngữ đọc',
      builder: (sheetContext) => _LanguageSheet(editions: editions, selected: _language),
    );
    if (picked == null || picked == _language || !mounted) return;
    await PreferencesService.setContentLanguage(picked);
    // Đăng nhập → nhớ theo tài khoản (BR-34). Lỗi mạng không chặn việc đổi ấn bản trên máy.
    if (canReadChapters(ref.read(authStateProvider))) {
      ref.read(catalogServiceProvider).updatePreferredReadingLanguage(picked).catchError((Object e) {
        debugPrint('[SeriesDetail] Không lưu được ngôn ngữ đọc lên tài khoản: $e');
      });
    }
    if (!mounted) return;
    setState(() => _language = picked);
    await _load();
  }

  // ── Thư viện cá nhân ──────────────────────────────────────────────────

  Future<void> _toggleFollow() async {
    final on = await PreferencesService.toggleFollow(widget.seriesId);
    ref.read(followUpdatesProvider.notifier).recompute();
    if (mounted) showPfToast(context, on ? 'Đã theo dõi · báo khi có tập mới' : 'Đã bỏ theo dõi');
  }

  Future<void> _toggleReadLater() async {
    final on = await PreferencesService.toggleBookmark(widget.seriesId);
    if (mounted) showPfToast(context, on ? 'Đã thêm vào Đọc sau' : 'Đã xóa khỏi Đọc sau');
  }

  Future<void> _toggleFavorite() async {
    final on = await PreferencesService.toggleFavorite(widget.seriesId);
    if (mounted) showPfToast(context, on ? 'Đã thêm vào Yêu thích' : 'Đã xóa khỏi Yêu thích');
  }

  Future<void> _share(SeriesItem series) async {
    final link = AppInfo.seriesDeepLink(series.id);
    final text = AppInfo.shareUrl.isEmpty
        ? 'Đọc "${series.title}" trên PanelForge: $link'
        : 'Đọc "${series.title}" trên PanelForge: $link\nTải ứng dụng: ${AppInfo.shareUrl}';
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) showPfToast(context, 'Đã sao chép lời giới thiệu để chia sẻ');
  }

  // ── Chấm sao ─────────────────────────────────────────────────────────

  Future<void> _rate(SeriesItem series, int stars) async {
    if (_ratingSaving) return;
    if (!await ensureLoggedInForReading(context, ref, series: series)) return;
    setState(() => _ratingSaving = true);
    try {
      final result = await ref.read(catalogServiceProvider).rateSeries(series.id, stars, lang: _language);
      if (!mounted) return;
      setState(() {
        _ratingAverage = result.average;
        _ratingCount = result.count;
        _myRating = stars;
      });
      showPfToast(context, 'Đã chấm $stars sao');
    } catch (e) {
      if (mounted) showPfToast(context, e is ApiException ? e.message : 'Không gửi được đánh giá. Vui lòng thử lại.');
    } finally {
      if (mounted) setState(() => _ratingSaving = false);
    }
  }

  // ── Đọc / tải ────────────────────────────────────────────────────────

  void _open(SeriesItem series, ChapterItem chapter, {String? resumeLanguage}) {
    final edition = resumeLanguage != null && chapter.optionFor(resumeLanguage) != null
        ? resumeLanguage
        : _editionOf(chapter);
    context.push(readerPath(series.id, chapter.id, language: edition));
  }

  Future<void> _download(SeriesItem series, ChapterItem chapter) => downloadChapterForOffline(
    context,
    ref,
    series: series,
    chapter: chapter,
    language: _editionOf(chapter),
    onUnlocked: () {
      if (mounted) setState(() {});
    },
  );

  // ── Giao diện ────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    ref.watch(librarySyncProvider.select((s) => s.version));
    final series = _series;
    if (series == null) {
      return Scaffold(
        backgroundColor: c.surface,
        appBar: const PfPushedTopBar(title: ''),
        body: Padding(
          padding: const EdgeInsets.all(PfSpace.screenMargin),
          child: _loading
              ? const Column(
                  children: [
                    PfSkeleton(height: 220, radius: PfRadius.card),
                    SizedBox(height: PfSpace.cardGap),
                    PfSkeleton(height: 160, radius: PfRadius.card),
                  ],
                )
              : _failed
              ? PfMessageCard.loadError(onAction: _load)
              : const PfMessageCard(
                  icon: Icons.menu_book_outlined,
                  title: 'Không tìm thấy truyện',
                  message: 'Bộ truyện này không còn trên hệ thống.',
                  tone: PfTone.info,
                ),
        ),
      );
    }

    final ascending = [...series.chapters]..sort((a, b) => a.chapterNumber.compareTo(b.chapterNumber));
    final history = PreferencesService.getReadingHistoryFor(series.id);
    final lastRead = history == null ? null : ascending.where((ch) => ch.id == history.chapterId).firstOrNull;
    final editions = seriesEditions(series.chapters, originalLanguage: _detail?.originalLanguage);

    return Scaffold(
      backgroundColor: c.surface,
      appBar: PfPushedTopBar(
        title: 'Chi tiết truyện',
        trailing: PfCircleIconButton(
          icon: Icons.share_outlined,
          tooltip: 'Chia sẻ truyện',
          onPressed: () => _share(series),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: () => Future.wait([_load(), ref.read(librarySyncProvider.notifier).refreshReadingHistory()]),
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            PfSpace.screenMargin,
            PfSpace.lg,
            PfSpace.screenMargin,
            PfSpace.xxl + MediaQuery.paddingOf(context).bottom,
          ),
          children: [
            _featurePanel(series, ascending, lastRead, history),
            const SizedBox(height: PfSpace.cardGap),
            _ratingPanel(series),
            const SizedBox(height: PfSpace.xxl),
            ..._episodes(series, ascending, lastRead, editions),
          ],
        ),
      ),
    );
  }

  Widget _featurePanel(
    SeriesItem series,
    List<ChapterItem> ascending,
    ChapterItem? lastRead,
    ReadingHistoryEntry? history,
  ) {
    final c = context.pf;
    final target = lastRead ?? ascending.firstOrNull;
    final cta = switch (target) {
      null => 'Chưa có tập nào',
      _ when lastRead != null => 'Đọc tiếp ${PfFormat.episode(target.chapterNumber).toLowerCase()}',
      _ => 'Đọc từ ${PfFormat.episode(target.chapterNumber).toLowerCase()}',
    };
    final latest = _latestPublishedAt;
    return PfFeaturePanel(
      cover: PfCover(title: series.title, imageUrl: series.coverUrl, tilted: true),
      title: series.title,
      tags: [
        PfTag(series.isCompleted ? 'Hoàn thành' : 'Đang ra'),
        PfTag.ink('${PfFormat.grouped(ascending.length)} tập'),
      ],
      subtitle: series.author.isEmpty ? null : series.author,
      details: [
        Row(
          children: [
            Icon(Icons.visibility_outlined, size: 16, color: c.onSurfaceMeta),
            const SizedBox(width: PfSpace.xs),
            Flexible(
              child: Text(
                '${PfFormat.compact(series.views)} lượt xem',
                style: PfText.labelMd.copyWith(color: c.onSurfaceMeta, fontFeatures: PfText.tabular),
              ),
            ),
          ],
        ),
        if (_ratingCount > 0)
          Row(
            children: [
              const Icon(Icons.star_rounded, size: 16, color: PfColors.star),
              const SizedBox(width: PfSpace.xs),
              Flexible(
                child: Text(
                  '${PfRatingText.format(_ratingAverage)} (${PfFormat.grouped(_ratingCount)})',
                  style: PfText.labelMd.copyWith(color: c.onSurfaceMeta, fontFeatures: PfText.tabular),
                ),
              ),
            ],
          ),
      ],
      footerPadding: EdgeInsets.zero,
      footer: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(PfSpace.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ..._synopsis(series),
                PfPrimaryButton(
                  key: const ValueKey('series-cta'),
                  label: cta,
                  icon: target == null ? null : Icons.play_arrow_outlined,
                  expand: true,
                  onPressed: target == null ? null : () => _open(series, target, resumeLanguage: history?.language),
                ),
                const SizedBox(height: PfSpace.lg),
                Row(
                  children: [
                    Expanded(
                      child: _LibraryTile(
                        icon: Icons.notifications_outlined,
                        activeIcon: Icons.notifications_active_rounded,
                        label: 'Theo dõi',
                        active: PreferencesService.isFollowing(series.id),
                        onTap: _toggleFollow,
                      ),
                    ),
                    const SizedBox(width: PfSpace.sm),
                    Expanded(
                      child: _LibraryTile(
                        icon: Icons.bookmark_border_rounded,
                        activeIcon: Icons.bookmark_rounded,
                        label: 'Đọc sau',
                        active: PreferencesService.isBookmarked(series.id),
                        onTap: _toggleReadLater,
                      ),
                    ),
                    const SizedBox(width: PfSpace.sm),
                    Expanded(
                      child: _LibraryTile(
                        icon: Icons.favorite_border_rounded,
                        activeIcon: Icons.favorite_rounded,
                        label: 'Yêu thích',
                        active: PreferencesService.isFavorite(series.id),
                        onTap: _toggleFavorite,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Container(height: PfStroke.panel, color: c.pen),
          PfCellGrid(
            children: [
              PfInfoCell(label: 'Thể loại', value: series.genres.firstOrNull ?? 'Đang cập nhật'),
              PfInfoCell(label: 'Định dạng', value: series.format.label),
              PfInfoCell(
                label: 'Chiều đọc',
                value: switch (_detail?.readingDirection) {
                  _ when series.format == ComicFormat.webtoon => 'Cuộn dọc',
                  ApiReadingDirection.rightToLeft => 'Phải sang trái',
                  ApiReadingDirection.leftToRight => 'Trái sang phải',
                  _ => 'Cuộn dọc',
                },
              ),
              PfInfoCell(label: 'Cập nhật', value: latest == null ? 'Chưa có' : PfFormat.date(latest.toLocal())),
            ],
          ),
        ],
      ),
    );
  }

  List<Widget> _synopsis(SeriesItem series) {
    final c = context.pf;
    final synopsis = series.fullSynopsis.trim().isNotEmpty ? series.fullSynopsis.trim() : series.synopsisQuote.trim();
    if (synopsis.isEmpty) return const [];
    return [
      LayoutBuilder(
        builder: (context, constraints) {
          final style = PfText.bodyMd.copyWith(color: c.onSurfaceSecondary);
          // "Xem thêm" chỉ khi tóm tắt dài hơn 3 dòng.
          final painter = TextPainter(
            text: TextSpan(text: synopsis, style: style),
            maxLines: 3,
            textDirection: Directionality.of(context),
            textScaler: MediaQuery.textScalerOf(context),
          )..layout(maxWidth: constraints.maxWidth);
          final long = painter.didExceedMaxLines;
          painter.dispose();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                synopsis,
                maxLines: _synopsisExpanded ? null : 3,
                overflow: _synopsisExpanded ? null : TextOverflow.ellipsis,
                style: style,
              ),
              if (long)
                PfLinkButton(
                  label: _synopsisExpanded ? 'Thu gọn' : 'Xem thêm',
                  onPressed: () => setState(() => _synopsisExpanded = !_synopsisExpanded),
                ),
            ],
          );
        },
      ),
      const SizedBox(height: PfSpace.lg),
    ];
  }

  Widget _ratingPanel(SeriesItem series) => PfCard(
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: PfSpace.md,
      runSpacing: PfSpace.xs,
      children: [
        Text('Chấm bộ truyện', style: PfText.titleMd.copyWith(color: context.pf.onSurface)),
        PfStarRatingInput(
          key: const ValueKey('series-rating'),
          value: _myRating,
          size: 28,
          onChanged: _ratingSaving ? null : (v) => _rate(series, v),
        ),
      ],
    ),
  );

  /// Mốc phát hành tập mới nhất theo API chi tiết.
  DateTime? get _latestPublishedAt => _detail?.chapters
      .map((ch) => ch.publishedAt)
      .nonNulls
      .fold<DateTime?>(null, (a, b) => a == null || b.isAfter(a) ? b : a);

  List<Widget> _episodes(
    SeriesItem series,
    List<ChapterItem> ascending,
    ChapterItem? lastRead,
    List<EditionSummary> editions,
  ) {
    final c = context.pf;
    final ordered = _newestFirst ? ascending.reversed.toList() : ascending;
    final now = widget.now ?? DateTime.now();
    // Tập mới nhất ra trong 7 ngày → nhãn UP.
    final latestAt = _latestPublishedAt;
    final latestIsFresh = latestAt != null && now.difference(latestAt) <= CatalogSections.updatedWindow;
    return [
      Semantics(
        header: true,
        child: Text(
          'Danh sách tập (${PfFormat.grouped(ascending.length)})',
          style: PfText.headlineLg.copyWith(color: c.onSurface),
        ),
      ),
      const SizedBox(height: PfSpace.md),
      Row(
        children: [
          Flexible(
            child: PfChip(
              key: const ValueKey('series-language'),
              label: 'Đọc bằng [${_language.toUpperCase()}] ${contentLanguageLabel(_language)}',
              trailingIcon: Icons.expand_more_rounded,
              dense: true,
              onTap: () => _pickLanguage(editions),
            ),
          ),
          const SizedBox(width: PfSpace.sm),
          PfChip(
            key: const ValueKey('series-sort'),
            label: _newestFirst ? 'Mới nhất' : 'Cũ nhất',
            trailingIcon: Icons.swap_vert_rounded,
            dense: true,
            onTap: () => setState(() => _newestFirst = !_newestFirst),
          ),
        ],
      ),
      const SizedBox(height: PfSpace.md),
      Container(height: PfStroke.control, color: c.pen),
      const SizedBox(height: PfSpace.lg),
      if (ordered.isEmpty)
        const PfMessageCard(
          icon: Icons.menu_book_outlined,
          title: 'Chưa có tập nào.',
          message: 'Theo dõi bộ truyện để nhận thông báo khi có tập mới.',
          tone: PfTone.info,
        )
      else
        for (final ch in ordered)
          Padding(
            padding: const EdgeInsets.only(bottom: PfSpace.md),
            child: _EpisodeRow(
              key: ValueKey('episode-${ch.id}'),
              series: series,
              chapter: ch,
              language: _editionOf(ch),
              isLastRead: ch.id == lastRead?.id,
              isFresh: latestIsFresh && ch.id == ascending.last.id,
              onOpen: () => _open(series, ch),
              onDownload: () => _download(series, ch),
            ),
          ),
    ];
  }
}

/// Ô Theo dõi / Đọc sau / Yêu thích: viền xám, đang bật thì viền mực và nền cam nhạt.
class _LibraryTile extends StatelessWidget {
  const _LibraryTile({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    final fg = active ? (c.isDark ? c.onPrimaryContainer : c.accentText) : c.onSurfaceSecondary;
    return Semantics(
      button: true,
      toggled: active,
      child: Material(
        color: active ? c.primaryContainer : c.surfaceContainer,
        shape: RoundedRectangleBorder(
          borderRadius: PfRadius.controlAll,
          side: BorderSide(color: active ? c.pen : c.outlineStrong, width: PfStroke.control),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey('library-$label'),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: PfSpace.sm, horizontal: PfSpace.xs),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(active ? activeIcon : icon, size: 22, color: fg),
                  const SizedBox(height: 4),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(label, maxLines: 1, style: PfText.labelSm.copyWith(color: fg)),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Một tập: khung viền mực 2, ô số tập 48×64, "Tập N - tên", ngày, trạng thái khóa giá / Đã mua / miễn phí, tải offline.
class _EpisodeRow extends ConsumerWidget {
  const _EpisodeRow({
    super.key,
    required this.series,
    required this.chapter,
    required this.language,
    required this.isLastRead,
    required this.isFresh,
    required this.onOpen,
    required this.onDownload,
  });

  final SeriesItem series;
  final ChapterItem chapter;
  final String language;
  final bool isLastRead;
  final bool isFresh;
  final VoidCallback onOpen;
  final VoidCallback onDownload;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.pf;
    final locked = chapter.isLockedFor(language);
    final unlocked = chapter.canReadEdition(language, ref.watch(unlockedChaptersProvider));
    final ent =
        ref.watch(chapterEntitlementsProvider)[ChapterEntitlement.editionKey(chapter.id, language)] ??
        ref.watch(chapterEntitlementsProvider)[chapter.id] ??
        PreferencesService.getChapterEntitlement(chapter.id, language: language);
    final permanent = ent != null ? ent.isPermanent : unlocked;
    final downloaded = ref.watch(downloadedChaptersProvider).contains(chapter.id);
    final status = ref.watch(chapterDownloadStatusProvider(chapter.id));
    final progress = ref.watch(chapterDownloadProgressProvider(chapter.id));
    final downloading = status == DownloadStatus.downloading || status == DownloadStatus.extracting;
    final subtitle = chapterSubtitle(chapter.title);
    final episode = PfFormat.episode(chapter.chapterNumber);

    Widget? trailing;
    if (locked && !unlocked) {
      trailing = _StatusText(
        icon: Icons.lock_rounded,
        text: PfFormat.vnd(chapter.priceVndFor(language)),
        color: c.onSurface,
        semantics: 'Khóa, giá ${PfFormat.vnd(chapter.priceVndFor(language))}',
      );
    } else if (locked && unlocked) {
      trailing = _StatusText(icon: Icons.check_rounded, text: 'Đã mua', color: c.successFg);
    } else if (!locked) {
      trailing = _StatusText(icon: Icons.lock_open_rounded, text: 'Miễn phí', color: c.successFg);
    }

    Widget? download;
    if (unlocked && permanent) {
      download = downloading
          ? SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(value: progress > 0 ? progress : null, strokeWidth: 2),
            )
          : downloaded
          ? Tooltip(
              message: 'Đã lưu offline',
              child: Icon(Icons.offline_pin_rounded, size: 20, color: context.pf.successFg),
            )
          : IconButton(
              tooltip: 'Tải để đọc offline',
              visualDensity: VisualDensity.compact,
              icon: Icon(Icons.download_for_offline_outlined, size: 20, color: c.onSurfaceMeta),
              onPressed: onDownload,
            );
    }

    final history = isLastRead ? PreferencesService.getReadingHistoryFor(series.id) : null;
    final meta = [
      if (chapter.releaseDate.isNotEmpty) chapter.releaseDate,
      if (isLastRead)
        history != null && history.lastPageNumber > 1 ? 'Đang đọc · trang ${history.lastPageNumber}' : 'Đang đọc',
    ].join(' · ');

    return Material(
      color: isLastRead ? c.surfaceContainerLow : c.surfaceContainer,
      shape: Border.all(color: c.pen, width: PfStroke.control),
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.all(PfSpace.md),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 64,
                alignment: Alignment.center,
                padding: const EdgeInsets.all(PfSpace.xs),
                decoration: BoxDecoration(
                  color: c.surfaceContainer,
                  border: Border.all(color: c.pen, width: PfStroke.control),
                ),
                child: ExcludeSemantics(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      episode.replaceFirst('Tập ', ''),
                      style: PfText.displayMd.copyWith(color: c.accentText, fontFeatures: PfText.tabular),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: PfSpace.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text.rich(
                      TextSpan(
                        text: episode,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                        children: [
                          if (subtitle.isNotEmpty)
                            TextSpan(
                              text: ' - $subtitle',
                              style: const TextStyle(fontWeight: FontWeight.w500),
                            ),
                        ],
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: PfText.titleMd.copyWith(fontSize: 15, color: c.onSurface),
                    ),
                    const SizedBox(height: PfSpace.xs),
                    Wrap(
                      spacing: PfSpace.sm,
                      runSpacing: 2,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (isFresh) const PfTag.up(),
                        ?trailing,
                        if (meta.isNotEmpty)
                          Text(
                            meta,
                            style: PfText.labelMd.copyWith(
                              color: isLastRead ? c.accentText : c.onSurfaceMeta,
                              fontFeatures: PfText.tabular,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              if (download != null) ...[
                const SizedBox(width: PfSpace.xs),
                SizedBox(width: 44, height: 44, child: Center(child: download)),
              ],
              Icon(Icons.chevron_right_rounded, color: c.penText),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusText extends StatelessWidget {
  const _StatusText({required this.icon, required this.text, required this.color, this.semantics});

  final IconData icon;
  final String text;
  final Color color;
  final String? semantics;

  @override
  Widget build(BuildContext context) => Semantics(
    label: semantics,
    excludeSemantics: semantics != null,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 3),
        Text(
          text,
          style: PfText.labelMd.copyWith(color: color, fontFeatures: PfText.tabular),
        ),
      ],
    ),
  );
}

/// Sheet Ngôn ngữ đọc: ấn bản đã phát hành, giá riêng từng ngôn ngữ.
class _LanguageSheet extends StatelessWidget {
  const _LanguageSheet({required this.editions, required this.selected});

  final List<EditionSummary> editions;
  final String selected;

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final e in editions)
          InkWell(
            key: ValueKey('edition-${e.language}'),
            borderRadius: PfRadius.tileAll,
            onTap: () => Navigator.of(context).pop(e.language),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: PfSpace.md, horizontal: PfSpace.xs),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: e.language == selected ? c.primaryContainer : c.surfaceContainerLow,
                      borderRadius: PfRadius.tileAll,
                    ),
                    child: Text(
                      e.language.toUpperCase(),
                      style: PfText.labelMd.copyWith(
                        color: e.language == selected ? c.accentText : c.onSurfaceSecondary,
                      ),
                    ),
                  ),
                  const SizedBox(width: PfSpace.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(contentLanguageLabel(e.language), style: PfText.titleMd.copyWith(color: c.onSurface)),
                        const SizedBox(height: 2),
                        Text(e.description, style: PfText.labelMd.copyWith(color: c.onSurfaceMeta)),
                      ],
                    ),
                  ),
                  if (e.language == selected) Icon(Icons.check_rounded, color: c.primary),
                ],
              ),
            ),
          ),
        const SizedBox(height: PfSpace.sm),
        Text(
          'Nhớ theo tài khoản của bạn. Mỗi ngôn ngữ mua riêng; chỉ hiện ấn bản đã phát hành.',
          style: PfText.labelSm.copyWith(color: c.onSurfaceMeta),
        ),
      ],
    );
  }
}
