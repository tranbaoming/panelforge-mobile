import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../design/pf_ui.dart';
import '../../models/comic_model.dart';
import '../../models/ranking_models.dart';
import '../../providers/catalog_providers.dart';

/// Hai chế độ của M2.
enum GenresRankingMode { genre, ranking }

/// Cách sắp danh sách truyện trong một thể loại.
enum GenreSort {
  views('Theo lượt xem'),
  updated('Mới cập nhật'),
  newest('Mới ra mắt'),
  title('Tên A–Z');

  const GenreSort(this.label);
  final String label;
}

List<SeriesItem> sortSeries(List<SeriesItem> list, GenreSort sort) {
  int ms(DateTime? t) => t?.millisecondsSinceEpoch ?? 0;
  final out = [...list];
  switch (sort) {
    case GenreSort.views:
      out.sort((a, b) => b.views.compareTo(a.views));
    case GenreSort.updated:
      out.sort((a, b) => ms(b.latestPublishedAt).compareTo(ms(a.latestPublishedAt)));
    case GenreSort.newest:
      out.sort((a, b) => ms(b.createdAt).compareTo(ms(a.createdAt)));
    case GenreSort.title:
      out.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
  }
  return out;
}

/// M2 — Thể loại / Xếp hạng (`/genres?genre=…`, `/ranking?period=…`).
class GenresRankingPage extends ConsumerStatefulWidget {
  const GenresRankingPage({
    super.key,
    this.initialMode = GenresRankingMode.genre,
    this.initialGenre,
    this.initialPeriod = RankingPeriod.day,
    this.now,
  });

  final GenresRankingMode initialMode;
  final String? initialGenre;
  final RankingPeriod initialPeriod;

  /// Mốc giờ cho nhãn UP/MỚI (test).
  final DateTime? now;

  @override
  ConsumerState<GenresRankingPage> createState() => _GenresRankingPageState();
}

class _GenresRankingPageState extends ConsumerState<GenresRankingPage> {
  late GenresRankingMode _mode = widget.initialMode;
  late String? _genre = widget.initialGenre;
  late RankingPeriod _period = widget.initialPeriod;
  GenreSort _sort = GenreSort.views;

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    return Scaffold(
      backgroundColor: c.surface,
      appBar: PfPushedTopBar(title: _mode == GenresRankingMode.genre ? 'Thể loại' : 'Xếp hạng'),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(catalogSeriesProvider);
          ref.invalidate(seriesRankingProvider(_period));
          await ref.read(catalogSeriesProvider.future).catchError((_) => const <SeriesItem>[]);
        },
        child: ListView(
          padding: const EdgeInsets.only(top: PfSpace.lg, bottom: PfSpace.xxl),
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: PfSpace.screenMargin),
              child: PfSegmented(
                labels: const ['Thể loại', 'Xếp hạng'],
                selectedIndex: _mode.index,
                onChanged: (i) => setState(() => _mode = GenresRankingMode.values[i]),
              ),
            ),
            const SizedBox(height: PfSpace.lg),
            if (_mode == GenresRankingMode.genre) ..._genreTab(context) else ..._rankingTab(context),
          ],
        ),
      ),
    );
  }

  List<Widget> _genreTab(BuildContext context) {
    final async = ref.watch(catalogSeriesProvider);
    final all = async.asData?.value;
    if (all == null) {
      return [
        _padded(
          async.hasError
              ? PfMessageCard.loadError(onAction: () => ref.invalidate(catalogSeriesProvider))
              : const PfCard(child: _ListSkeleton()),
        ),
      ];
    }
    final sections = CatalogSections(all, now: widget.now);
    final groups = sections.genres;
    if (groups.isEmpty) {
      return [
        _padded(
          const PfMessageCard(
            icon: Icons.category_outlined,
            title: 'Chưa có thể loại nào',
            message: 'Truyện phát hành sẽ hiện ở đây.',
            tone: PfTone.info,
          ),
        ),
      ];
    }
    final names = [for (final g in groups) g.genre];
    final selected = names.contains(_genre) ? _genre! : names.first;
    final series = sortSeries(groups.firstWhere((g) => g.genre == selected).series, _sort);
    final c = context.pf;
    return [
      PfChipBar(
        labels: names,
        selectedIndex: names.indexOf(selected),
        onChanged: (i) => setState(() => _genre = names[i]),
      ),
      const SizedBox(height: PfSpace.lg),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: PfSpace.screenMargin),
        child: Row(
          children: [
            Expanded(
              child: Text(
                '${PfFormat.grouped(series.length)} truyện',
                style: PfText.labelMd.copyWith(color: c.onSurfaceMeta).copyWith(fontFeatures: PfText.tabular),
              ),
            ),
            PfChip(label: _sort.label, trailingIcon: Icons.expand_more_rounded, onTap: () => _pickSort(context)),
          ],
        ),
      ),
      const SizedBox(height: PfSpace.md),
      _padded(
        PfDividedCard(
          children: [
            for (final s in series)
              PfSeriesRow(
                key: ValueKey('genre-row-${s.id}'),
                title: s.title,
                imageUrl: s.coverUrl,
                tag: sections.isNew(s)
                    ? const PfTag.newTag()
                    : sections.isUpdated(s)
                    ? const PfTag.up()
                    : null,
                meta: [if (s.author.isNotEmpty) s.author, if (s.genres.isNotEmpty) s.genres.first].join(' · '),
                detail: s.ratingCount > 0
                    ? PfRatingText(
                        rating: s.ratingAverage,
                        suffix: '${PfFormat.compact(s.views)} lượt xem · ${s.totalChapters} tập',
                        color: context.pf.onSurfaceSecondary,
                      )
                    : _ViewsLine('${PfFormat.compact(s.views)} lượt xem · ${s.totalChapters} tập'),
                onTap: () => context.push('/series/${s.id}'),
              ),
          ],
        ),
      ),
    ];
  }

  Future<void> _pickSort(BuildContext context) async {
    final picked = await showPfSheet<GenreSort>(
      context,
      title: 'Sắp xếp',
      builder: (sheetContext) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final s in GenreSort.values)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: PfSpace.sm),
              title: Text(s.label, style: PfText.bodyMd),
              trailing: s == _sort ? Icon(Icons.check_rounded, color: sheetContext.pf.accentText) : null,
              onTap: () => Navigator.of(sheetContext).pop(s),
            ),
        ],
      ),
    );
    if (picked != null && mounted) setState(() => _sort = picked);
  }

  List<Widget> _rankingTab(BuildContext context) {
    final async = ref.watch(seriesRankingProvider(_period));
    final result = async.asData?.value;
    return [
      _padded(
        PfUnderlineTabs(
          labels: [for (final p in RankingPeriod.values) p.label],
          selectedIndex: _period.index,
          onChanged: (i) => setState(() => _period = RankingPeriod.values[i]),
        ),
      ),
      const SizedBox(height: PfSpace.lg),
      _padded(switch (result) {
        null when async.hasError => PfMessageCard.loadError(
          onAction: () => ref.invalidate(seriesRankingProvider(_period)),
        ),
        null => const PfCard(child: _ListSkeleton()),
        RankingResult(items: []) => PfMessageCard(
          icon: Icons.leaderboard_outlined,
          title: 'Chưa có lượt đọc trong ${_period.label.toLowerCase()} này',
          message: 'Bảng xếp hạng cập nhật theo lượt đọc thật.',
          tone: PfTone.info,
        ),
        // Hạng 1–3 là khung nổi bật, từ hạng 4 gom vào một khung danh sách.
        final r => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final e in r.items.where((e) => e.rank <= 3))
              Padding(
                padding: const EdgeInsets.only(bottom: PfSpace.cardGap),
                child: PfFeaturePanel(
                  key: ValueKey('rank-row-${e.seriesId}'),
                  cover: PfCover(title: e.seriesTitle, imageUrl: e.coverUrl, tilted: true),
                  title: e.seriesTitle,
                  titleMaxLines: 2,
                  titleSize: e.rank == 1 ? null : 26,
                  tags: [PfTag('Hạng ${e.rank}'), if (e.genres.isNotEmpty) PfTag.ink(e.genres.first)],
                  subtitle: e.studioName.isEmpty ? null : e.studioName,
                  details: [
                    _ViewsLine('${PfFormat.compact(e.readCount)} lượt đọc'),
                    if (r.movementAvailable && e.movement.state != MovementState.unavailable)
                      _MovementLabel(e.movement),
                  ],
                  onTap: () => context.push('/series/${e.seriesId}'),
                ),
              ),
            if (r.items.any((e) => e.rank > 3))
              PfDividedCard(
                children: [
                  for (final e in r.items.where((e) => e.rank > 3))
                    PfSeriesRow(
                      key: ValueKey('rank-row-${e.seriesId}'),
                      title: e.seriesTitle,
                      imageUrl: e.coverUrl,
                      leading: _RankNumber(e.rank),
                      meta: [
                        if (e.genres.isNotEmpty) e.genres.first,
                        if (e.studioName.isNotEmpty) e.studioName,
                      ].join(' · '),
                      detail: _ViewsLine('${PfFormat.compact(e.readCount)} lượt đọc'),
                      trailing: r.movementAvailable ? _MovementLabel(e.movement) : null,
                      onTap: () => context.push('/series/${e.seriesId}'),
                    ),
                ],
              ),
          ],
        ),
      }),
    ];
  }

  Widget _padded(Widget child) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: PfSpace.screenMargin),
    child: child,
  );
}

class _ViewsLine extends StatelessWidget {
  const _ViewsLine(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    return Row(
      children: [
        Icon(Icons.visibility_outlined, size: 15, color: c.onSurfaceMeta),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: PfText.labelMd.copyWith(color: c.onSurfaceSecondary).copyWith(fontFeatures: PfText.tabular),
          ),
        ),
      ],
    );
  }
}

/// Số hạng trong danh sách từ hạng 4.
class _RankNumber extends StatelessWidget {
  const _RankNumber(this.rank);
  final int rank;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 32,
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        '$rank',
        style: PfText.headlineLg.copyWith(color: context.pf.accentText, fontFeatures: PfText.tabular),
      ),
    ),
  );
}

/// ▲ n / ▼ n / MỚI / – so với kỳ trước.
class _MovementLabel extends StatelessWidget {
  const _MovementLabel(this.movement);
  final RankingMovement movement;

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    final style = PfText.labelMd.copyWith(fontFeatures: PfText.tabular);
    return switch (movement.state) {
      MovementState.up => Text(
        '▲ ${movement.delta ?? ''}',
        semanticsLabel: 'Lên ${movement.delta ?? ''} hạng',
        style: style.copyWith(color: context.pf.successFg),
      ),
      MovementState.down => Text(
        '▼ ${(movement.delta ?? 0).abs()}',
        semanticsLabel: 'Xuống ${(movement.delta ?? 0).abs()} hạng',
        style: style.copyWith(color: c.onSurfaceMeta),
      ),
      MovementState.isNew => const PfTag.newTag(),
      MovementState.unchanged => Text(
        '–',
        semanticsLabel: 'Giữ hạng',
        style: style.copyWith(color: c.onSurfaceMeta),
      ),
      MovementState.unavailable => const SizedBox.shrink(),
    };
  }
}

class _ListSkeleton extends StatelessWidget {
  const _ListSkeleton();

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (var i = 0; i < 4; i++)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: PfSpace.md),
          child: Row(
            children: [
              PfSkeleton(width: 60, height: 90),
              SizedBox(width: PfSpace.md),
              Expanded(child: PfSkeleton(height: 40)),
            ],
          ),
        ),
    ],
  );
}
