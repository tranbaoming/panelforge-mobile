import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../design/pf_ui.dart';
import '../../providers/api_providers.dart';

/// Màn hình quản lý các thiết bị đang đăng nhập (`/settings/devices`).
/// Hiển thị giới hạn thiết bị đồng thời (mặc định 3 máy) và cho phép đăng xuất từ xa.
class ActiveDevicesPage extends ConsumerStatefulWidget {
  const ActiveDevicesPage({super.key});

  @override
  ConsumerState<ActiveDevicesPage> createState() => _ActiveDevicesPageState();
}

class _ActiveDevicesPageState extends ConsumerState<ActiveDevicesPage> {
  ActiveSessionsResponse? _data;
  bool _loading = true;
  String? _error;
  String? _revokingId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await ref.read(authServiceProvider).getActiveSessions();
      if (mounted) {
        setState(() {
          _data = res;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _loading = false;
        });
      }
    }
  }

  Future<void> _revoke(ActiveSessionModel session) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Đăng xuất thiết bị này?'),
        content: Text('Thiết bị "${session.deviceName}" sẽ bị đăng xuất khỏi tài khoản PanelForge của bạn.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Huỷ')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              'Đăng xuất',
              style: TextStyle(color: ctx.pf.errorFg, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    setState(() => _revokingId = session.sessionId);
    try {
      final msg = await ref.read(authServiceProvider).revokeSession(session.sessionId);
      if (!mounted) return;
      showPfToast(context, msg);
      await _load();
    } catch (e) {
      if (!mounted) return;
      showPfToast(context, 'Không thể đăng xuất thiết bị: $e', icon: Icons.error_outline_rounded);
    } finally {
      if (mounted) setState(() => _revokingId = null);
    }
  }

  static String _formatTime(DateTime? dt) {
    if (dt == null) return 'Không rõ';
    final local = dt.toLocal();
    String p(int n) => n.toString().padLeft(2, '0');
    return '${p(local.day)}/${p(local.month)}/${local.year} ${p(local.hour)}:${p(local.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    final Widget body;
    if (_loading) {
      body = const PfListSkeleton(count: 3, leadingSize: 40);
    } else if (_error != null) {
      body = ListView(
        padding: const EdgeInsets.all(PfSpace.screenMargin),
        children: [PfMessageCard.loadError(onAction: _load)],
      );
    } else {
      final sessions = _data?.sessions ?? const <ActiveSessionModel>[];
      body = RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.all(PfSpace.screenMargin),
          children: [
            PfStatusStrip(
              icon: Icons.devices_rounded,
              tone: PfTone.info,
              message:
                  'Tối đa ${_data?.maxConcurrentSessions ?? 3} thiết bị đăng nhập cùng lúc. '
                  'Đăng nhập thêm sẽ tự đăng xuất thiết bị cũ nhất.',
            ),
            const SizedBox(height: PfSpace.lg),
            if (sessions.isEmpty)
              const PfMessageCard(
                icon: Icons.devices_other_rounded,
                title: 'Chưa có thiết bị nào',
                message: 'Chưa ghi nhận thiết bị nào đang hoạt động.',
              )
            else
              PfDividedCard(
                title: 'Đang đăng nhập',
                children: [
                  for (final session in sessions)
                    PfSettingsRow(
                      key: ValueKey('device-${session.sessionId}'),
                      leading: Icon(
                        session.isCurrent ? Icons.smartphone_rounded : Icons.devices_other_rounded,
                        color: session.isCurrent ? c.accentText : c.onSurfaceMeta,
                      ),
                      title: session.isCurrent ? '${session.deviceName} · Thiết bị này' : session.deviceName,
                      subtitle: [
                        'Hoạt động ${_formatTime(session.lastActiveAt)}',
                        if (session.ipAddress != null && session.ipAddress!.isNotEmpty) 'IP ${session.ipAddress}',
                      ].join('\n'),
                      showChevron: false,
                      trailing: session.isCurrent
                          ? null
                          : _revokingId == session.sessionId
                          ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                          : PfLinkButton(label: 'Đăng xuất', foreground: c.errorFg, onPressed: () => _revoke(session)),
                    ),
                ],
              ),
          ],
        ),
      );
    }
    return Scaffold(
      backgroundColor: c.surfaceContainer,
      appBar: const PfPushedTopBar(title: 'Thiết bị đăng nhập'),
      body: body,
    );
  }
}
