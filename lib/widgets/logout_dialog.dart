import 'package:flutter/material.dart';
import '../design/pf_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../providers/api_providers.dart';

/// Hộp thoại xác nhận đăng xuất và thực hiện thoát ra màn hình LoginPage
Future<void> showLogoutConfirmDialog(BuildContext context, WidgetRef ref) async {
  final shouldLogout = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Xác nhận đăng xuất'),
      content: const Text('Bạn có chắc chắn muốn đăng xuất khỏi PanelForge và quay lại màn hình Đăng nhập?'),
      actions: [
        PfLinkButton(label: 'Hủy', foreground: ctx.pf.onSurfaceMeta, onPressed: () => Navigator.of(ctx).pop(false)),
        PfPrimaryButton(label: 'Đăng xuất', compact: true, onPressed: () => Navigator.of(ctx).pop(true)),
      ],
    ),
  );

  if (shouldLogout == true) {
    final auth = ref.read(authServiceProvider);
    await auth.logout();
    ref.invalidate(downloadedChaptersProvider);
    ref.read(authStateProvider.notifier).setUnauthenticated();
    if (context.mounted) {
      context.go('/login');
      showPfToast(context, 'Bạn đã đăng xuất khỏi PanelForge');
    }
  }
}
