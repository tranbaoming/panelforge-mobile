import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../design/pf_ui.dart';
import '../services/app_config_service.dart';
import '../services/app_info.dart';

/// Lớp chắn toàn ứng dụng: hiển thị màn hình Bảo trì (Maintenance Mode) hoặc Bắt buộc cập nhật (Force Update)
/// dựa trên `GET /api/app/mobile-config`. Khi mất mạng (config == null), không chặn người dùng để vẫn đọc Offline.
class AppGateOverlay extends ConsumerWidget {
  final Widget child;
  final String currentVersion;

  const AppGateOverlay({super.key, required this.child, this.currentVersion = AppInfo.version});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final config = ref.watch(mobileAppConfigProvider).asData?.value;
    if (config == null) return child;

    if (config.maintenanceMode) {
      return _GateScreen(
        icon: Icons.construction_rounded,
        title: 'Hệ thống đang bảo trì',
        message: config.maintenanceMessage,
        primaryLabel: 'Thử lại',
        onPrimary: () => ref.invalidate(mobileAppConfigProvider),
      );
    }

    if (config.requiresForceUpdate(currentVersion)) {
      final storeUrl = (!kIsWeb && Platform.isIOS)
          ? (config.storeUrlIos.isNotEmpty ? config.storeUrlIos : config.storeUrlAndroid)
          : config.storeUrlAndroid;
      return _GateScreen(
        icon: Icons.system_update_rounded,
        title: 'Cần cập nhật ứng dụng',
        message:
            'Phiên bản hiện tại ($currentVersion) đã cũ. Vui lòng cập nhật lên phiên bản mới nhất '
            '(${config.latestVersion}) trên cửa hàng ứng dụng để tiếp tục sử dụng PanelForge.',
        primaryLabel: 'Cập nhật ngay',
        onPrimary: () async {
          if (storeUrl.isNotEmpty) {
            await launchUrl(Uri.parse(storeUrl), mode: LaunchMode.externalApplication);
          }
        },
      );
    }

    return child;
  }
}

class _GateScreen extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final String primaryLabel;
  final VoidCallback onPrimary;

  const _GateScreen({
    required this.icon,
    required this.title,
    required this.message,
    required this.primaryLabel,
    required this.onPrimary,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.pf.surfaceContainer,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    color: context.pf.accentText.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, size: 36, color: context.pf.accentText),
                ),
                const SizedBox(height: 20),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: context.pf.onSurface),
                ),
                const SizedBox(height: 12),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 14, height: 1.5, color: context.pf.onSurfaceMeta),
                ),
                const SizedBox(height: 28),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: context.pf.primary,
                      foregroundColor: context.pf.onPrimary,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: const RoundedRectangleBorder(borderRadius: PfRadius.controlAll),
                    ),
                    onPressed: onPrimary,
                    child: Text(primaryLabel, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
