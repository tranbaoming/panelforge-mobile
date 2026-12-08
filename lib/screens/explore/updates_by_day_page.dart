import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../models/comic_model.dart';
import '../../providers/catalog_providers.dart';
import '../../theme/app_theme.dart';
import '../../widgets/forge_ui.dart';

/// Nhóm truyện theo ngày ra chương mới nhất (giờ máy).
class UpdateDayGroup {
  /// Số ngày trước hôm nay (0 = hôm nay, 1 = hôm qua).
  final int daysAgo;
  final DateTime date;
  final List<SeriesItem> items;
  const UpdateDayGroup(this.daysAgo, this.date, this.items);
}

/// Giống `groupByUpdateDay` của bản web: ngày gần nhất trước, trong ngày truyện mới hơn trước.
List<UpdateDayGroup> groupByUpdateDay(List<SeriesItem> list, {DateTime? now}) {
  final today = now ?? DateTime.now();
  final startOfToday = DateTime(today.year, today.month, today.day);
  final sorted = [...list.where((s) => s.latestPublishedAt != null)]
    ..sort((a, b) => b.latestPublishedAt!.compareTo(a.latestPublishedAt!));
  final groups = <int, UpdateDayGroup>{};
  for (final s in sorted) {
    final p = s.latestPublishedAt!.toLocal();
    final day = DateTime(p.year, p.month, p.day);
    final daysAgo = startOfToday.difference(day).inHours ~/ 24;
    final key = daysAgo < 0 ? 0 : daysAgo;
    groups.putIfAbsent(key, () => UpdateDayGroup(key, day, [])).items.add(s);
  }
  return groups.values.toList()..sort((a, b) => a.daysAgo.compareTo(b.daysAgo));
}

String updateDayLabel(UpdateDayGroup g) {
  if (g.daysAgo == 0) return 'Hôm nay';
  if (g.daysAgo == 1) return 'Hôm qua';
  final d = g.date;
  final dd = d.day.toString().padLeft(2, '0');
  final mm = d.month.toString().padLeft(2, '0');
  return g.daysAgo < 7 ? '${g.daysAgo} ngày trước · $dd/$mm' : '$dd/$mm/${d.year}';
}

/// "Mới cập nhật" nhóm theo ngày ra chương — giống tab Mới cập nhật của bản web.
class UpdatesByDayPage extends ConsumerWidget {
  const UpdatesByDayPage({super.key});

  static Future<void> open(BuildContext context) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => const UpdatesByDayPage()));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all = ref.watch(catalogSeriesProvider).asData?.value ?? const <SeriesItem>[];
    final groups = groupByUpdateDay(all);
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
          'Mới cập nhật',
          style: GoogleFonts.plusJakartaSans(fontSize: 16, fontWeight: FontWeight.w800, color: ForgeColors.text),
        ),
      ),
      body: groups.isEmpty
          ? const Center(
              child: ForgeEmptyState(icon: Icons.update_rounded, message: 'Chưa có chương mới nào được phát hành.'),
            )
          : CustomScrollView(
              slivers: [
                for (final g in groups) ...[
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 18, 16, 10),
                      child: Row(
                        children: [
                          Container(
                            width: 4,
                            height: 16,
                            decoration: BoxDecoration(
                              color: g.daysAgo == 0 ? AppColors.primary : ForgeColors.muted,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            updateDayLabel(g),
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: ForgeColors.text,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '${g.items.length} truyện',
                            style: GoogleFonts.plusJakartaSans(fontSize: 12, color: ForgeColors.muted),
                          ),
                        ],
                      ),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: ComicGrid(
                      series: g.items,
                      shrinkWrap: true,
                      showTimeBadge: true,
                      updatedAt: (s) => s.latestPublishedAt,
                      onOpen: (s) => context.push('/series/${s.id}'),
                    ),
                  ),
                ],
                const SliverToBoxAdapter(child: SizedBox(height: 24)),
              ],
            ),
    );
  }
}
