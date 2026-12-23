import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Quyền thông báo của hệ điều hành (M18) qua kênh native `com.panelforge/notifications`
/// (MainActivity.kt / AppDelegate.swift).
class PushPermissionService {
  const PushPermissionService();

  static const MethodChannel _channel = MethodChannel('com.panelforge/notifications');

  /// `true`/`false` khi đọc được; `null` khi nền tảng không hỗ trợ (web, desktop, test).
  Future<bool?> areNotificationsEnabled() async {
    if (kIsWeb) return null;
    try {
      return await _channel.invokeMethod<bool>('areNotificationsEnabled');
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  Future<void> openNotificationSettings() async {
    if (kIsWeb) return;
    try {
      await _channel.invokeMethod<bool>('openNotificationSettings');
    } on MissingPluginException {
      // Nền tảng không có trang cài đặt thông báo.
    } on PlatformException {
      // Bỏ qua: không mở được trang cài đặt.
    }
  }
}

final pushPermissionServiceProvider = Provider<PushPermissionService>((ref) => const PushPermissionService());

/// Quyền thông báo hiện tại; làm mới khi quay lại app (sau khi mở cài đặt).
final pushPermissionProvider = FutureProvider.autoDispose<bool?>(
  (ref) => ref.watch(pushPermissionServiceProvider).areNotificationsEnabled(),
);
