import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../design/pf_ui.dart';
import '../../models/comic_model.dart';

/// Màn hình "Xem tất cả" dạng lưới 2 cột (nhãn HOT, thời gian cập nhật, lượt xem).
class SeriesGridPage extends StatelessWidget {
  final String title;
  final List<SeriesItem> series;
  final Set<String> hotIds;
  final String emptyMessage;

  const SeriesGridPage({
    super.key,
    required this.title,
    required this.series,
    this.hotIds = const {},
    this.emptyMessage = 'Chưa có bộ truyện nào trong mục này.',
  });

  static Future<void> open(
    BuildContext context, {
    required String title,
    required List<SeriesItem> series,
    Set<String> hotIds = const {},
    String? emptyMessage,
  }) {
    return Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SeriesGridPage(
          title: title,
          series: series,
          hotIds: hotIds,
          emptyMessage: emptyMessage ?? 'Chưa có bộ truyện nào trong mục này.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const columns = 2;
    return Scaffold(
      backgroundColor: context.pf.surfaceContainer,
      appBar: PfPushedTopBar(title: title),
      body: series.isEmpty
          ? ListView(
              padding: const EdgeInsets.all(PfSpace.screenMargin),
              children: [
                PfMessageCard(
                  icon: Icons.menu_book_outlined,
                  title: 'Chưa có truyện',
                  message: emptyMessage,
                  tone: PfTone.info,
                ),
              ],
            )
          : ListView.separated(
              padding: const EdgeInsets.all(PfSpace.screenMargin),
              itemCount: (series.length / columns).ceil(),
              separatorBuilder: (_, _) => const SizedBox(height: PfSpace.lg),
              itemBuilder: (context, row) => PfCoverGrid(
                columns: columns,
                children: [for (final s in series.skip(row * columns).take(columns)) _tile(context, s)],
              ),
            ),
    );
  }

  Widget _tile(BuildContext context, SeriesItem s) {
    final updated = s.latestPublishedAt;
    return PfCoverTile(
      title: s.title,
      imageUrl: s.coverUrl,
      tag: hotIds.contains(s.id) ? const PfTag('HOT') : null,
      subtitle: [if (updated != null) PfFormat.ago(updated), '${PfFormat.compact(s.views)} lượt xem'].join(' · '),
      onTap: () => context.push('/series/${s.id}'),
    );
  }
}
