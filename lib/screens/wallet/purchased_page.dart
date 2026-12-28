import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../design/pf_ui.dart';
import '../../models/wallet_models.dart';
import '../../navigation/read_guard.dart';
import '../../services/api_client.dart';
import '../../services/monetization_service.dart';
import '../explore/search_page.dart' show foldVietnamese;

/// Ngôn ngữ lọc M11.
const kPurchaseLanguages = ['vi', 'en', 'ja'];

/// Lọc tập đã mua theo ngôn ngữ (null = tất cả) và từ khóa (tên bộ / tên tập, bỏ dấu).
List<PurchasedEpisode> filterPurchases(List<PurchasedEpisode> all, {String? language, String query = ''}) {
  final q = foldVietnamese(query.trim());
  return [
    for (final p in all)
      if ((language == null || p.language == language) &&
          (q.isEmpty || foldVietnamese('${p.seriesTitle} ${p.chapterTitle ?? ''}').contains(q)))
        p,
  ];
}

/// Nhóm theo bộ, giữ thứ tự bộ có tập mua gần nhất trước; trong bộ, tập mới nhất trước.
List<(String seriesId, String title, List<PurchasedEpisode> episodes)> groupPurchasesBySeries(
  List<PurchasedEpisode> items,
) {
  final groups = <String, List<PurchasedEpisode>>{};
  for (final p in [...items]..sort((a, b) => b.unlockedAt.compareTo(a.unlockedAt))) {
    groups.putIfAbsent(p.seriesId, () => []).add(p);
  }
  return [
    for (final entry in groups.entries)
      (
        entry.key,
        entry.value.first.seriesTitle,
        entry.value..sort((a, b) => b.chapterNumber.compareTo(a.chapterNumber)),
      ),
  ];
}

/// M11 "Truyện đã mua": thống kê, tìm kiếm, lọc ngôn ngữ, nhóm theo bộ; "Đọc ›" mở đúng tập + ấn bản.
class PurchasedPage extends ConsumerStatefulWidget {
  const PurchasedPage({super.key});

  @override
  ConsumerState<PurchasedPage> createState() => _PurchasedPageState();
}

class _PurchasedPageState extends ConsumerState<PurchasedPage> {
  String? _language;
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    final purchases = ref.watch(purchasedEpisodesProvider);
    return Scaffold(
      backgroundColor: c.surfaceContainer,
      appBar: const PfPushedTopBar(title: 'Truyện đã mua'),
      body: purchases.when(
        loading: () => const Padding(
          padding: EdgeInsets.all(PfSpace.screenMargin),
          child: Column(
            children: [
              PfSkeleton(height: 80),
              SizedBox(height: PfSpace.md),
              PfSkeleton(height: 240),
            ],
          ),
        ),
        error: (e, _) => Padding(
          padding: const EdgeInsets.all(PfSpace.screenMargin),
          child: e is ApiException && e.statusCode == 404
              ? const PfMessageCard(
                  icon: Icons.update_rounded,
                  title: 'Máy chủ chưa hỗ trợ danh sách truyện đã mua',
                  message: 'Tính năng sẽ có khi máy chủ được cập nhật.',
                  tone: PfTone.info,
                )
              : PfMessageCard.loadError(onAction: () => ref.invalidate(purchasedEpisodesProvider)),
        ),
        data: (all) => _buildBody(context, all),
      ),
    );
  }

  Widget _buildBody(BuildContext context, List<PurchasedEpisode> all) {
    final c = context.pf;
    final seriesCount = all.map((p) => p.seriesId).toSet().length;
    final spent = all.fold<int>(0, (sum, p) => sum + p.pricePaidVnd);
    final visible = filterPurchases(all, language: _language, query: _query);
    final groups = groupPurchasesBySeries(visible);
    return RefreshIndicator(
      onRefresh: () => ref.refresh(purchasedEpisodesProvider.future),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(PfSpace.screenMargin, PfSpace.md, PfSpace.screenMargin, PfSpace.xl),
        children: [
          PfCard(
            padding: EdgeInsets.zero,
            child: PfCellGrid(
              columns: 3,
              ruleColor: c.pen,
              ruleWidth: PfStroke.panel,
              children: [
                _Stat(key: const ValueKey('stat-episodes'), value: '${all.length}', label: 'tập'),
                _Stat(key: const ValueKey('stat-series'), value: '$seriesCount', label: 'bộ'),
                _Stat(key: const ValueKey('stat-spent'), value: PfFormat.vnd(spent), label: 'Đã chi'),
              ],
            ),
          ),
          const SizedBox(height: PfSpace.md),
          TextField(
            key: const ValueKey('purchased-search'),
            decoration: const InputDecoration(
              hintText: 'Tìm trong truyện đã mua',
              prefixIcon: Icon(Icons.search_rounded),
            ),
            onChanged: (v) => setState(() => _query = v),
          ),
          const SizedBox(height: PfSpace.md),
          PfChipBar(
            padding: EdgeInsets.zero,
            labels: ['Tất cả', for (final l in kPurchaseLanguages) l.toUpperCase()],
            selectedIndex: _language == null ? 0 : kPurchaseLanguages.indexOf(_language!) + 1,
            onChanged: (i) => setState(() => _language = i == 0 ? null : kPurchaseLanguages[i - 1]),
          ),
          const SizedBox(height: PfSpace.md),
          if (groups.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: PfSpace.xl),
              child: Text(
                all.isEmpty ? 'Bạn chưa mua tập nào.' : 'Không có tập phù hợp.',
                textAlign: TextAlign.center,
                style: PfText.bodySm.copyWith(color: c.onSurfaceMeta),
              ),
            )
          else
            for (final (seriesId, title, episodes) in groups) ...[
              PfCard(
                key: ValueKey('purchased-series-$seriesId'),
                padding: EdgeInsets.zero,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    InkWell(
                      onTap: () => context.push('/series/$seriesId'),
                      child: Ink(
                        padding: const EdgeInsets.symmetric(horizontal: PfSpace.lg, vertical: PfSpace.md),
                        decoration: BoxDecoration(
                          color: c.surfaceContainerLow,
                          border: Border(
                            bottom: BorderSide(color: c.pen, width: PfStroke.panel),
                          ),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: PfText.panelTitle.copyWith(color: c.onSurface),
                              ),
                            ),
                            Text('${episodes.length} tập', style: PfText.labelMd.copyWith(color: c.onSurfaceMeta)),
                          ],
                        ),
                      ),
                    ),
                    for (final (i, p) in episodes.indexed) ...[
                      if (i > 0) Divider(height: 1, thickness: 1, color: c.outline),
                      _EpisodeRow(item: p),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: PfSpace.md),
            ],
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({super.key, required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: PfSpace.sm, vertical: PfSpace.md),
      child: Column(
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              maxLines: 1,
              style: PfText.headlineLg.copyWith(color: c.onSurface, fontFeatures: PfText.tabular),
            ),
          ),
          Text(label, style: PfText.labelMd.copyWith(color: c.onSurfaceMeta)),
        ],
      ),
    );
  }
}

class _EpisodeRow extends ConsumerWidget {
  const _EpisodeRow({required this.item});

  final PurchasedEpisode item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.pf;
    return Padding(
      padding: const EdgeInsets.fromLTRB(PfSpace.lg, PfSpace.xs, PfSpace.sm, PfSpace.xs),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${PfFormat.episode(item.chapterNumber)} · ${item.language.toUpperCase()}',
                  style: PfText.bodySm.copyWith(color: c.onSurface),
                ),
                Text(
                  '${PfFormat.vnd(item.pricePaidVnd)} · ${PfFormat.date(item.unlockedAt.toLocal())}',
                  style: PfText.labelMd.copyWith(color: c.onSurfaceMeta, fontFeatures: PfText.tabular),
                ),
              ],
            ),
          ),
          PfLinkButton(
            key: ValueKey('purchased-read-${item.chapterId}-${item.language}'),
            label: 'Đọc ›',
            onPressed: () async {
              if (!await ensureLoggedInForReading(context, ref) || !context.mounted) return;
              context.push(readerPath(item.seriesId, item.chapterId, language: item.language));
            },
          ),
        ],
      ),
    );
  }
}
