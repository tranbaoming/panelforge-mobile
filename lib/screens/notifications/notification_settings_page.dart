import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../design/pf_ui.dart';
import '../../models/comic_model.dart';
import '../../models/notification_model.dart';
import '../../providers/catalog_providers.dart';
import '../../providers/notification_providers.dart';
import '../../services/preferences_service.dart';
import '../../services/push_permission_service.dart';

/// M18 "Cài đặt thông báo": cảnh báo khi quyền thông báo của máy tắt, công tắc theo loại,
/// giờ yên lặng, bật/tắt từng truyện đang theo dõi.
class NotificationSettingsPage extends ConsumerStatefulWidget {
  const NotificationSettingsPage({super.key});

  @override
  ConsumerState<NotificationSettingsPage> createState() => _NotificationSettingsPageState();
}

class _NotificationSettingsPageState extends ConsumerState<NotificationSettingsPage> {
  // Quay lại từ Cài đặt của máy → đọc lại quyền.
  late final AppLifecycleListener _lifecycle = AppLifecycleListener(
    onResume: () => ref.invalidate(pushPermissionProvider),
  );

  @override
  void initState() {
    super.initState();
    _lifecycle;
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _pickQuietTime({required bool start}) async {
    final prefs = ref.read(notificationPrefsProvider);
    final minute = start ? prefs.quietStartMinute : prefs.quietEndMinute;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: minute ~/ 60, minute: minute % 60),
      helpText: start ? 'Bắt đầu giờ yên lặng' : 'Kết thúc giờ yên lặng',
    );
    if (picked == null) return;
    final value = picked.hour * 60 + picked.minute;
    await ref
        .read(notificationPrefsProvider.notifier)
        .update((p) => start ? p.copyWith(quietStartMinute: value) : p.copyWith(quietEndMinute: value));
  }

  static String _clock(int minute) => PfFormat.time(DateTime(2000, 1, 1, minute ~/ 60, minute % 60));

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    final prefs = ref.watch(notificationPrefsProvider);
    final notifier = ref.read(notificationPrefsProvider.notifier);
    final permission = ref.watch(pushPermissionProvider).asData?.value;
    final catalog = {for (final s in ref.watch(catalogSeriesProvider).asData?.value ?? const <SeriesItem>[]) s.id: s};
    final followed = PreferencesService.getFollows().toList()
      ..sort((a, b) => (catalog[a]?.title ?? a).compareTo(catalog[b]?.title ?? b));

    Widget heading(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(PfSpace.xs, PfSpace.lg, PfSpace.xs, PfSpace.sm),
      child: Text(
        text,
        style: PfText.labelMd.copyWith(color: c.onSurfaceMeta, fontWeight: FontWeight.w600),
      ),
    );

    return Scaffold(
      backgroundColor: c.surface,
      appBar: const PfPushedTopBar(title: 'Thông báo'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(PfSpace.screenMargin, PfSpace.md, PfSpace.screenMargin, PfSpace.xl),
        children: [
          if (permission == false)
            PfStatusStrip(
              key: const ValueKey('push-permission-off'),
              icon: Icons.notifications_off_outlined,
              message: 'Thông báo đẩy đang tắt trong cài đặt máy',
              tone: PfTone.warning,
              action: PfLinkButton(
                label: 'Mở cài đặt',
                onPressed: () => ref.read(pushPermissionServiceProvider).openNotificationSettings(),
              ),
            ),
          heading('Nhận thông báo đẩy'),
          PfDividedCard(
            children: [
              PfSettingsRow.toggle(
                key: const ValueKey('pref-new-episodes'),
                title: 'Tập mới của truyện đang theo dõi',
                subtitle: 'Báo khi tập mới phát hành',
                value: prefs.newEpisodes,
                onChanged: (v) => notifier.update((p) => p.copyWith(newEpisodes: v)),
              ),
              PfSettingsRow.toggle(
                key: const ValueKey('pref-schedule'),
                title: 'Nhắc lịch ra tập',
                subtitle: 'Chỉ cho truyện bạn bấm Nhắc tôi',
                value: prefs.scheduleReminders,
                onChanged: (v) => notifier.update((p) => p.copyWith(scheduleReminders: v)),
              ),
              PfSettingsRow.toggle(
                key: const ValueKey('pref-wallet'),
                title: 'Giao dịch Ví',
                subtitle: 'Nạp thành công, bị từ chối, hết hạn hoặc được hoàn tiền',
                value: prefs.walletTransactions,
                onChanged: (v) => notifier.update((p) => p.copyWith(walletTransactions: v)),
              ),
              PfSettingsRow.toggle(
                key: const ValueKey('pref-system'),
                title: 'Hệ thống',
                subtitle: 'Bảo trì, thay đổi điều khoản',
                value: prefs.system,
                onChanged: (v) => notifier.update((p) => p.copyWith(system: v)),
              ),
            ],
          ),
          heading('Giờ yên lặng'),
          PfDividedCard(
            children: [
              PfSettingsRow.toggle(
                key: const ValueKey('pref-quiet'),
                title: 'Giờ yên lặng',
                subtitle: '${_clock(prefs.quietStartMinute)} – ${_clock(prefs.quietEndMinute)}',
                value: prefs.quietHours,
                onChanged: (v) => notifier.update((p) => p.copyWith(quietHours: v)),
              ),
              if (prefs.quietHours) ...[
                PfSettingsRow(
                  key: const ValueKey('pref-quiet-start'),
                  title: 'Bắt đầu',
                  value: _clock(prefs.quietStartMinute),
                  onTap: () => _pickQuietTime(start: true),
                ),
                PfSettingsRow(
                  key: const ValueKey('pref-quiet-end'),
                  title: 'Kết thúc',
                  value: _clock(prefs.quietEndMinute),
                  onTap: () => _pickQuietTime(start: false),
                ),
              ],
            ],
          ),
          heading('Từng truyện'),
          if (followed.isEmpty)
            Text(
              'Theo dõi hoặc bấm Nhắc tôi ở một bộ truyện để chỉnh thông báo riêng.',
              style: PfText.bodySm.copyWith(color: c.onSurfaceMeta),
            )
          else
            PfDividedCard(
              children: [
                for (final id in followed) _SeriesMuteRow(seriesId: id, title: catalog[id]?.title, prefs: prefs),
              ],
            ),
          const SizedBox(height: PfSpace.lg),
          Text(
            'Tùy chọn được lưu theo tài khoản và áp dụng cho tab Thông báo, số trên biểu tượng chuông. Thông báo đẩy sẽ gửi tới máy khi ứng dụng hỗ trợ.',
            style: PfText.labelMd.copyWith(color: c.onSurfaceMeta),
          ),
        ],
      ),
    );
  }
}

class _SeriesMuteRow extends ConsumerWidget {
  const _SeriesMuteRow({required this.seriesId, required this.title, required this.prefs});

  final String seriesId;
  final String? title;
  final NotificationPrefs prefs;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final muted = prefs.mutedSeriesIds.contains(seriesId);
    final name = title ?? 'Truyện đang theo dõi';
    return PfSettingsRow(
      key: ValueKey('pref-series-$seriesId'),
      title: name,
      showChevron: false,
      trailing: IconButton(
        tooltip: muted ? 'Bật thông báo $name' : 'Tắt thông báo $name',
        icon: Icon(
          muted ? Icons.notifications_off_outlined : Icons.notifications_active_rounded,
          color: muted || !prefs.newEpisodes ? context.pf.onSurfaceMeta : PfColors.accent,
        ),
        onPressed: prefs.newEpisodes
            ? () => ref.read(notificationPrefsProvider.notifier).setSeriesMuted(seriesId, !muted)
            : null,
      ),
    );
  }
}
