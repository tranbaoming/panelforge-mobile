import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../models/comic_model.dart';
import '../../providers/catalog_providers.dart';
import '../../theme/app_theme.dart';
import '../../widgets/forge_ui.dart';
import '../../widgets/motion.dart';

/// Kỳ xếp hạng theo lượt đọc thật — giống tab "Xếp hạng" của bản web (catalogSections.ts).
enum RankingPeriod {
  day('Ngày'),
  week('Tuần'),
  month('Tháng');

  final String label;
  const RankingPeriod(this.label);
}

int viewsInPeriod(SeriesItem s, RankingPeriod period) => switch (period) {
  RankingPeriod.day => s.viewsLast1Day,
  RankingPeriod.week => s.viewsLast7Days,
  RankingPeriod.month => s.viewsLast30Days,
};

/// Xếp theo lượt đọc trong kỳ; hòa thì truyện cập nhật gần hơn đứng trước.
List<SeriesItem> rankByViews(List<SeriesItem> list, RankingPeriod period) {
  int latest(SeriesItem s) => s.latestPublishedAt?.millisecondsSinceEpoch ?? 0;
  return [...list]..sort((a, b) {
    final byViews = viewsInPeriod(b, period).compareTo(viewsInPeriod(a, period));
    return byViews != 0 ? byViews : latest(b).compareTo(latest(a));
  });
}

/// Bảng xếp hạng truyện theo lượt đọc Ngày / Tuần / Tháng.
class RankingPage extends ConsumerStatefulWidget {
  final RankingPeriod initialPeriod;
  const RankingPage({super.key, this.initialPeriod = RankingPeriod.week});

  static Future<void> open(BuildContext context) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => const RankingPage()));

  @override
  ConsumerState<RankingPage> createState() => _RankingPageState();
}

class _RankingPageState extends ConsumerState<RankingPage> {
  late RankingPeriod _period = widget.initialPeriod;

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(catalogSeriesProvider).asData?.value ?? const <SeriesItem>[];
    final ranked = rankByViews(all, _period);
    return Scaffold(
      backgroundColor: ForgeColors.bg,
      appBar: AppBar(
        backgroundColor: ForgeColors.bg,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_rounded, color: ForgeColors.text),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(
          'Bảng xếp hạng',
          style: GoogleFonts.plusJakartaSans(fontSize: 16, fontWeight: FontWeight.w800, color: ForgeColors.text),
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: SegmentedButton<RankingPeriod>(
              key: const ValueKey('ranking-period'),
              segments: [
                for (final p in RankingPeriod.values) ButtonSegment(value: p, label: Text(p.label)),
              ],
              selected: {_period},
              showSelectedIcon: false,
              onSelectionChanged: (v) => setState(() => _period = v.first),
              style: SegmentedButton.styleFrom(
                selectedBackgroundColor: AppColors.primary,
                selectedForegroundColor: Colors.white,
                foregroundColor: ForgeColors.text,
              ),
            ),
          ),
          Expanded(
            child: ranked.isEmpty
                ? const Center(
                    child: ForgeEmptyState(icon: Icons.leaderboard_outlined, message: 'Chưa có bộ truyện nào được phát hành.'),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                    itemCount: ranked.length,
                    separatorBuilder: (_, _) => Divider(height: 1, color: ForgeColors.border),
                    itemBuilder: (context, i) => FadeSlideIn(
                      index: i,
                      child: _RankRow(
                        rank: i + 1,
                        series: ranked[i],
                        views: viewsInPeriod(ranked[i], _period),
                        onTap: () => context.push('/series/${ranked[i].id}'),
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _RankRow extends StatelessWidget {
  final int rank;
  final SeriesItem series;
  final int views;
  final VoidCallback onTap;

  const _RankRow({required this.rank, required this.series, required this.views, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final medal = rank <= 3 ? AppColors.primary : ForgeColors.muted;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            SizedBox(
              width: 34,
              child: Text(
                '$rank',
                textAlign: TextAlign.center,
                style: GoogleFonts.plusJakartaSans(fontSize: rank <= 3 ? 22 : 17, fontWeight: FontWeight.w900, color: medal),
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(width: 54, height: 74, child: SeriesCover(series: series, radius: 8)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    series.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.plusJakartaSans(fontSize: 14, fontWeight: FontWeight.w800, color: ForgeColors.text),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    series.author,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.plusJakartaSans(fontSize: 12, color: ForgeColors.muted),
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      Icon(Icons.visibility_outlined, size: 14, color: ForgeColors.muted),
                      const SizedBox(width: 4),
                      Text(
                        '${formatViews(views)} lượt đọc',
                        style: GoogleFonts.plusJakartaSans(fontSize: 12, color: ForgeColors.muted),
                      ),
                    ],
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
