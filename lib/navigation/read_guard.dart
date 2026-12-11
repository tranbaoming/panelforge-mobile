import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../models/comic_model.dart';
import '../providers/api_providers.dart';
import '../widgets/read_login_prompt_sheet.dart';

/// Tài khoản thật dùng cho chương trả phí và các tính năng cần đăng nhập.
bool canReadChapters(AuthState auth) => auth.isAuthenticated;

String readerPath(String seriesId, String chapterId, {String? language}) => Uri(
  pathSegments: ['', 'reader', seriesId],
  queryParameters: {'chapterId': chapterId, 'lang': ?language},
).toString();

/// `/login?redirect=<đích>` dùng cho các tính năng yêu cầu tài khoản.
String loginPathFor(String target) => '/login?redirect=${Uri.encodeComponent(target)}';

/// Chỉ chấp nhận đường dẫn nội bộ của app (chặn open redirect và vòng lặp về /login).
String? safeLoginRedirect(String? raw) {
  if (raw == null || raw.isEmpty) return null;
  if (!raw.startsWith('/') || raw.startsWith('//') || raw.contains('://')) return null;
  if (raw == '/login' || raw.startsWith('/login?') || raw.startsWith('/login/')) return null;
  return raw;
}

/// Điều hướng tới `/login?redirect=<route hiện tại>` khi tính năng (Ví, mở khóa chương...) cần đăng nhập.
void openLoginForCurrentRoute(BuildContext context, {String? fallbackRedirect}) {
  final router = GoRouter.maybeOf(context);
  if (router == null) return;
  final config = router.routerDelegate.currentConfiguration;
  String? currentRaw;
  if (config.isNotEmpty) {
    final last = config.last;
    if (last is ImperativeRouteMatch) {
      currentRaw = last.matches.uri.toString();
    } else {
      currentRaw = config.uri.toString();
    }
  }
  final target = safeLoginRedirect(currentRaw) ?? safeLoginRedirect(fallbackRedirect);
  router.push(target != null ? loginPathFor(target) : '/login');
}

/// Bảo đảm người dùng đã đăng nhập trước khi đọc.
///
/// Chưa đăng nhập → sheet mời đăng nhập (ảnh bìa [series], "Tiếp Theo" / "Để sau").
/// Tiếp Theo → màn Đăng nhập Email-first (nhập Email → Mật khẩu nếu đã có tài khoản / Đăng ký nếu chưa).
///
/// Trả `true` khi đã (hoặc vừa) đăng nhập thành công — caller tiếp tục mở đúng chương vừa bấm.
/// Trả `false` khi người dùng chọn Để sau hoặc đóng màn Đăng nhập.
Future<bool> ensureLoggedInForReading(BuildContext context, WidgetRef ref, {SeriesItem? series}) async {
  if (canReadChapters(ref.read(authStateProvider))) return true;
  final goLogin = await ReadLoginPromptSheet.show(context, series: series);
  if (!goLogin || !context.mounted) return false;
  await context.push<bool>('/login');
  return canReadChapters(ref.read(authStateProvider));
}

/// Mở chương [chapterId] của bộ [seriesId]; yêu cầu đăng nhập trước nếu cần.
Future<void> openReaderGuarded(
  BuildContext context,
  WidgetRef ref,
  String seriesId,
  String chapterId, {
  SeriesItem? series,
}) async {
  if (!await ensureLoggedInForReading(context, ref, series: series)) return;
  if (!context.mounted) return;
  context.push(readerPath(seriesId, chapterId));
}
