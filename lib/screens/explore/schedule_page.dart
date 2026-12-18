import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../design/pf_ui.dart';
import '../../models/comic_model.dart';
import '../../providers/catalog_providers.dart';
import '../../providers/library_sync_provider.dart';
import '../../services/preferences_service.dart';

/// Ngày gần nhất (tính cả hôm nay) rơi vào thứ [weekday] — lịch hiển thị 7 ngày vừa qua.
DateTime lastDateOfWeekday(DateTime now, int weekday) {
  final today = DateTime(now.year, now.month, now.day);
  return today.subtract(Duration(days: (now.weekday - weekday) % 7));
}

/// Bộ truyện có tập mới nhất phát hành trong ngày [day] (giờ máy), sớm trước.
List<SeriesItem> releasedOn(List<SeriesItem> all, DateTime day) {
  final list = all.where((s) {
    final p = s.latestPublishedAt?.toLocal();
    return p != null && p.year == day.year && p.month == day.month && p.day == day.day;
  }).toList();
  list.sort((a, b) => a.latestPublishedAt!.compareTo(b.latestPublishedAt!));
  return list;
}

/// M17 — Lịch ra tập (`/schedule`).
///
/// Backend chưa công khai lịch hẹn giờ của nhà phát hành (TASK-41), nên timeline dựng từ giờ phát hành thật của tập
/// mới nhất trong 7 ngày qua. "Nhắc tôi" = theo dõi bộ truyện (nhận thông báo Tập mới).
class SchedulePage extends ConsumerStatefulWidget {
  const SchedulePage({super.key, this.now});

  final DateTime? now;

  @override
  ConsumerState<SchedulePage> createState() => _SchedulePageState();
}

class _SchedulePageState extends ConsumerState<SchedulePage> {
  late final DateTime _now = widget.now ?? DateTime.now();
  late int _weekday = _now.weekday;
  bool _followingOnly = false;

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    ref.watch(librarySyncProvider.select((s) => s.version));
    final async = ref.watch(catalogSeriesProvider);
    final all = async.asData?.value;
    return Scaffold(
      backgroundColor: c.surface,
      appBar: PfPushedTopBar(
        title: 'Lịch ra tập',
        bottom: _WeekdayTabs(
          selected: _weekday,
          hasReleases: {
            for (var d = 1; d <= 7; d++)
              if (all != null && releasedOn(all, lastDateOfWeekday(_now, d)).isNotEmpty) d,
          },
          onSelected: (d) => setState(() => _weekday = d),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(catalogSeriesProvider);
          await ref.read(catalogSeriesProvider.future).catchError((_) => const <SeriesItem>[]);
        },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(PfSpace.screenMargin, PfSpace.lg, PfSpace.screenMargin, PfSpace.xxl),
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: PfChip(
                label: 'Chỉ truyện đang theo dõi',
                icon: Icons.bookmarks_outlined,
                selected: _followingOnly,
                onTap: () => setState(() => _followingOnly = !_followingOnly),
              ),
            ),
            const SizedBox(height: PfSpace.lg),
            ..._timeline(context, async, all),
            const SizedBox(height: PfSpace.lg),
            Text(
              'Giờ phát hành thật của tập mới nhất trong 7 ngày qua.',
              textAlign: TextAlign.center,
              style: PfText.labelSm.copyWith(color: c.onSurfaceMeta),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _timeline(BuildContext context, AsyncValue<List<SeriesItem>> async, List<SeriesItem>? all) {
    if (all == null) {
      return [
        async.hasError
            ? PfMessageCard.loadError(onAction: () => ref.invalidate(catalogSeriesProvider))
            : const PfCard(child: PfSkeleton(height: 120)),
      ];
    }
    final day = lastDateOfWeekday(_now, _weekday);
    final follows = PreferencesService.getFollows();
    final items = releasedOn(all, day).where((s) => !_followingOnly || follows.contains(s.id)).toList();
    if (items.isEmpty) {
      return [
        PfMessageCard(
          icon: Icons.event_busy_outlined,
          title: _followingOnly ? 'Không có truyện đang theo dõi ra tập ngày này' : 'Không có tập nào ra ngày này',
          message: 'Ngày ${PfFormat.dayMonth(day)}',
          tone: PfTone.info,
        ),
      ];
    }
    final sections = CatalogSections(all, now: _now);
    final byHour = <int, List<SeriesItem>>{};
    for (final s in items) {
      byHour.putIfAbsent(s.latestPublishedAt!.toLocal().hour, () => []).add(s);
    }
    final c = context.pf;
    return [
      for (final e in byHour.entries) ...[
        Padding(
          padding: const EdgeInsets.only(left: PfSpace.xs, bottom: PfSpace.sm),
          child: Text(
            '${e.key.toString().padLeft(2, '0')}:00 · Đã phát hành',
            style: PfText.labelMd.copyWith(color: c.onSurfaceSecondary, fontFeatures: PfText.tabular),
          ),
        ),
        PfDividedCard(
          children: [
            for (final s in e.value)
              PfSeriesRow(
                key: ValueKey('schedule-${s.id}'),
                title: s.title,
                imageUrl: s.coverUrl,
                coverWidth: 56,
                coverHeight: 72,
                tag: sections.isNew(s) ? const PfTag.newTag() : const PfTag.up(),
                meta: [
                  PfFormat.episode(s.totalChapters),
                  PfFormat.time(s.latestPublishedAt!.toLocal()),
                  if (s.genres.isNotEmpty) s.genres.first,
                ].join(' · '),
                trailing: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    PfLinkButton(label: 'Đọc ngay ›', onPressed: () => context.push('/series/${s.id}')),
                    _ReminderButton(seriesId: s.id, following: follows.contains(s.id)),
                  ],
                ),
                onTap: () => context.push('/series/${s.id}'),
              ),
          ],
        ),
        const SizedBox(height: PfSpace.cardGap),
      ],
    ];
  }
}

/// Bật/tắt nhắc tập mới = theo dõi bộ truyện.
class _ReminderButton extends StatelessWidget {
  const _ReminderButton({required this.seriesId, required this.following});

  final String seriesId;
  final bool following;

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    return TextButton.icon(
      key: ValueKey('remind-$seriesId'),
      style: TextButton.styleFrom(
        foregroundColor: following ? c.onSurfaceMeta : c.primary,
        minimumSize: const Size(0, 36),
        padding: const EdgeInsets.symmetric(horizontal: PfSpace.sm),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        textStyle: PfText.labelSm,
      ),
      icon: Icon(following ? Icons.notifications_active_rounded : Icons.notifications_none_rounded, size: 16),
      label: Text(following ? 'Đang theo dõi' : 'Nhắc tôi'),
      onPressed: () async {
        final added = await PreferencesService.toggleFollow(seriesId);
        if (context.mounted) {
          showPfToast(context, added ? 'Sẽ báo khi bộ này có tập mới' : 'Đã tắt nhắc tập mới');
        }
      },
    );
  }
}

/// Tab T2–CN dính dưới thanh đầu; chấm nhỏ dưới ngày có tập ra.
class _WeekdayTabs extends StatelessWidget implements PreferredSizeWidget {
  const _WeekdayTabs({required this.selected, required this.hasReleases, required this.onSelected});

  final int selected;
  final Set<int> hasReleases;
  final ValueChanged<int> onSelected;

  @override
  Size get preferredSize => const Size.fromHeight(56);

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    return SizedBox(
      height: 56,
      child: Row(
        children: [
          for (var d = 1; d <= 7; d++)
            Expanded(
              child: Semantics(
                selected: d == selected,
                button: true,
                child: InkWell(
                  key: ValueKey('weekday-$d'),
                  onTap: () => onSelected(d),
                  child: Container(
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(color: d == selected ? PfColors.accent : Colors.transparent, width: 2),
                      ),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          PfFormat.weekdayShort(d),
                          style: PfText.bodySm.copyWith(
                            color: d == selected ? c.onSurface : c.onSurfaceMeta,
                            fontWeight: d == selected ? FontWeight.w700 : FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Container(
                          width: 4,
                          height: 4,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: hasReleases.contains(d) ? PfColors.accent : Colors.transparent,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
