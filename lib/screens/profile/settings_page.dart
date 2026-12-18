import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../providers/api_providers.dart';
import '../../providers/catalog_providers.dart';
import '../../providers/library_sync_provider.dart';
import '../../services/api_client.dart';
import '../../services/app_info.dart';
import '../../services/preferences_service.dart';
import '../../design/pf_ui.dart';

/// "Cài đặt khác" (`/settings`, mở từ Hồ sơ M13): những chức năng thật không có chỗ trong mockup M13 —
/// truyện đã tải, cỡ chữ, dữ liệu trên máy, đồng bộ, trợ giúp, giấy phép, thiết bị tin cậy, xoá tài khoản.
class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  DateTime? _lastSync = PreferencesService.getLastSyncAt();
  int _cacheBytes = 0;
  bool _syncing = false;

  @override
  void initState() {
    super.initState();
    _measureCache();
  }

  // ─── Bộ nhớ đệm ảnh (CachedNetworkImage lưu ở thư mục tạm "libCachedImageData") ─────────
  Future<Directory?> _imageCacheDir() async {
    try {
      final dir = Directory('${(await getTemporaryDirectory()).path}/libCachedImageData');
      return await dir.exists() ? dir : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> _measureCache() async {
    var bytes = PaintingBinding.instance.imageCache.currentSizeBytes;
    final dir = await _imageCacheDir();
    if (dir != null) {
      await for (final e in dir.list(recursive: true, followLinks: false)) {
        if (e is File) bytes += await e.length();
      }
    }
    if (mounted) setState(() => _cacheBytes = bytes);
  }

  Future<void> _clearCache() async {
    final ok = await _confirm(
      'Xoá bộ nhớ đệm?',
      'Xoá ảnh đã lưu tạm để giải phóng dung lượng. Chương đã tải ngoại tuyến không bị xoá.',
    );
    if (ok != true) return;
    PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages();
    final dir = await _imageCacheDir();
    if (dir != null) await dir.delete(recursive: true);
    await _measureCache();
    _snack('Đã dọn sạch bộ nhớ đệm ảnh.');
  }

  Future<void> _syncNow() async {
    setState(() => _syncing = true);
    try {
      if (ref.read(authStateProvider).isAuthenticated) {
        await ref.read(walletNotifierProvider.notifier).refresh();
        await ref.read(librarySyncProvider.notifier).syncNow();
        final error = ref.read(librarySyncProvider).error;
        if (error != null) throw Exception(error);
      }
      ref.invalidate(catalogSeriesProvider);
      await ref.read(catalogSeriesProvider.future);
      final now = DateTime.now();
      await PreferencesService.setLastSyncAt(now);
      if (mounted) setState(() => _lastSync = now);
      _snack(
        ref.read(authStateProvider).isAuthenticated
            ? 'Đã đồng bộ Ví, thư viện cá nhân và danh sách truyện.'
            : 'Đã cập nhật danh sách truyện. Đăng nhập để đồng bộ thư viện giữa các thiết bị.',
      );
    } catch (_) {
      _snack('Không đồng bộ được. Vui lòng kiểm tra kết nối.');
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }

  void _snack(String message) {
    if (!mounted) return;
    showPfToast(context, message);
  }

  Future<void> _openUrl(String url, String missingLabel) async {
    if (url.isEmpty) {
      _snack('$missingLabel chưa được cấu hình (lib/services/app_info.dart).');
      return;
    }
    final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    if (!ok) _snack('Không mở được liên kết.');
  }

  Future<void> _contactSupport({String subject = 'Hỗ trợ PanelForge'}) async {
    if (AppInfo.supportEmail.isEmpty) {
      _snack('Email hỗ trợ chưa được cấu hình (lib/services/app_info.dart).');
      return;
    }
    await _openUrl('mailto:${AppInfo.supportEmail}?subject=${Uri.encodeComponent(subject)}', 'Email hỗ trợ');
  }

  Future<T?> _pick<T>(String title, List<(T, String)> options, T current) => showPfSheet<T>(
    context,
    title: title,
    builder: (sheetContext) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (value, label) in options)
          PfSettingsRow(
            title: label,
            showChevron: false,
            trailing: value == current ? const Icon(Icons.check_rounded, color: PfColors.accent) : null,
            onTap: () => Navigator.of(sheetContext).pop(value),
          ),
      ],
    ),
  );

  static const _textScales = [(1.0, 'Mặc định'), (1.15, 'Lớn'), (1.3, 'Rất lớn')];

  static String _textScaleLabel(double scale) =>
      _textScales.where((o) => o.$1 == scale).map((o) => o.$2).firstOrNull ?? 'Mặc định';

  Future<void> _pickTextScale() async {
    final picked = await _pick('Cỡ chữ', _textScales, ref.read(textScaleProvider));
    if (picked != null) await ref.read(textScaleProvider.notifier).set(picked);
  }

  Future<void> _showCrashLog() async {
    final log = PreferencesService.getCrashLog();
    await showPfSheet<void>(
      context,
      title: 'Nhật ký lỗi',
      builder: (sheetContext) {
        final c = sheetContext.pf;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Chỉ lưu trên máy này. Sao chép rồi gửi cho bộ phận hỗ trợ khi cần.',
              style: PfText.labelMd.copyWith(color: c.onSurfaceMeta),
            ),
            const SizedBox(height: PfSpace.md),
            if (log.isEmpty)
              Text(
                'Chưa ghi nhận lỗi nào.',
                textAlign: TextAlign.center,
                style: PfText.bodySm.copyWith(color: c.onSurfaceMeta),
              )
            else ...[
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.45),
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final e in log)
                      Padding(
                        padding: const EdgeInsets.only(bottom: PfSpace.sm),
                        child: Text(
                          '${_formatTime(e.time)}\n${e.error}',
                          maxLines: 4,
                          overflow: TextOverflow.ellipsis,
                          style: PfText.labelMd.copyWith(color: c.onSurface),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: PfSpace.md),
              Row(
                children: [
                  Expanded(
                    child: PfOutlineButton(
                      label: 'Xoá nhật ký',
                      expand: true,
                      onPressed: () async {
                        await PreferencesService.clearCrashLog();
                        if (sheetContext.mounted) Navigator.pop(sheetContext);
                        if (mounted) setState(() {});
                      },
                    ),
                  ),
                  const SizedBox(width: PfSpace.sm),
                  Expanded(
                    child: PfPrimaryButton(
                      label: 'Sao chép',
                      expand: true,
                      onPressed: () async {
                        final text = 'PanelForge ${AppInfo.version}\n\n${log.join('\n\n')}';
                        await Clipboard.setData(ClipboardData(text: text));
                        if (sheetContext.mounted) Navigator.pop(sheetContext);
                        _snack('Đã sao chép nhật ký lỗi.');
                      },
                    ),
                  ),
                ],
              ),
            ],
          ],
        );
      },
    );
  }

  Future<void> _confirmClearHistory(int count) async {
    final ok = await _confirm(
      'Xoá lịch sử đọc?',
      'Xoá $count tựa sách khỏi Lịch sử và Tiếp tục đọc. Không thể hoàn tác.',
    );
    if (ok != true) return;
    await PreferencesService.clearReadingHistory();
    if (mounted) setState(() {});
    _snack('Đã xoá lịch sử đọc.');
  }

  Future<void> _forgetDevice() async {
    final ok = await _confirm(
      'Xoá thiết bị tin cậy?',
      'Lần đăng nhập sau trên thiết bị này sẽ cần mã xác thực 2 lớp (nếu tài khoản bật 2FA).',
      confirmLabel: 'Xoá',
    );
    if (ok != true) return;
    try {
      final msg = await ref.read(authServiceProvider).forgetDevice();
      _snack(msg);
    } catch (e) {
      _snack(e is ApiException ? e.message : 'Không thực hiện được. Vui lòng thử lại.');
    }
  }

  Future<void> _deleteAccount() async {
    final user = ref.read(authStateProvider).user;
    if (user == null) return;
    final ok = await _confirm(
      'Xoá tài khoản?',
      'Tài khoản ${user.email} sẽ bị vô hiệu hóa và không đăng nhập được nữa.\n\n'
          '• Số dư Ví còn lại và các chương đã mua không được hoàn lại.\n'
          '• Lịch sử giao dịch vẫn được lưu để đối soát.\n\nThao tác này không thể tự hoàn tác.',
      confirmLabel: 'Xoá tài khoản',
    );
    if (ok != true || !mounted) return;
    try {
      await ref.read(authServiceProvider).deleteMyAccount(user.id);
      await ref.read(monetizationServiceProvider).clearLocalCache();
      ref.read(authStateProvider.notifier).setUnauthenticated();
      if (!mounted) return;
      context.go('/');
      _snack('Tài khoản đã được xoá.');
    } catch (e) {
      _snack(e is ApiException ? e.message : 'Không xoá được tài khoản. Vui lòng thử lại.');
    }
  }

  Future<bool?> _confirm(String title, String message, {String confirmLabel = 'Xoá'}) => showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Huỷ')),
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text(confirmLabel, style: const TextStyle(color: PfColors.error)),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    final authed = ref.watch(authStateProvider).isAuthenticated;
    final historyCount = PreferencesService.getReadingHistory().length;

    Widget heading(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(PfSpace.xs, PfSpace.lg, PfSpace.xs, PfSpace.sm),
      child: Text(
        text,
        style: PfText.labelMd.copyWith(color: c.onSurfaceMeta, fontWeight: FontWeight.w600),
      ),
    );

    return Scaffold(
      backgroundColor: c.surface,
      appBar: const PfPushedTopBar(title: 'Cài đặt khác'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(PfSpace.screenMargin, PfSpace.sm, PfSpace.screenMargin, PfSpace.xl),
        children: [
          heading('Dữ liệu trên máy'),
          PfDividedCard(
            children: [
              PfSettingsRow(
                title: 'Truyện đã tải',
                subtitle: '${ref.watch(downloadedChaptersProvider).length} tập đọc offline',
                onTap: () => context.push('/downloads'),
              ),
              PfSettingsRow(
                title: 'Cỡ chữ',
                value: _textScaleLabel(ref.watch(textScaleProvider)),
                onTap: _pickTextScale,
              ),
              PfSettingsRow(
                title: 'Xoá lịch sử đọc',
                subtitle: '$historyCount tựa sách',
                onTap: historyCount == 0 ? null : () => _confirmClearHistory(historyCount),
              ),
              PfSettingsRow(
                title: 'Xoá bộ nhớ đệm',
                subtitle: 'Đang dùng ${(_cacheBytes / (1024 * 1024)).toStringAsFixed(1)} MB',
                onTap: _clearCache,
              ),
              PfSettingsRow(
                title: 'Đồng bộ ngay',
                subtitle: _syncing
                    ? 'Đang đồng bộ...'
                    : (_lastSync == null ? 'Chưa đồng bộ' : 'Lần cuối: ${_formatTime(_lastSync!)}'),
                onTap: _syncing ? null : _syncNow,
              ),
            ],
          ),
          heading('Trợ giúp'),
          PfDividedCard(
            children: [
              PfSettingsRow(title: 'Câu hỏi thường gặp', onTap: () => context.push('/legal/faq')),
              PfSettingsRow(title: 'Liên hệ hỗ trợ', onTap: _contactSupport),
              PfSettingsRow(
                title: 'Nhật ký lỗi',
                subtitle: '${PreferencesService.getCrashLog().length} lỗi được ghi trên máy',
                onTap: _showCrashLog,
              ),
              PfSettingsRow(
                title: 'Giấy phép mã nguồn mở',
                onTap: () => showLicensePage(
                  context: context,
                  applicationName: 'PanelForge',
                  applicationVersion: AppInfo.version,
                  applicationLegalese: 'Bản quyền thuộc về PanelForge Studio',
                ),
              ),
            ],
          ),
          if (authed) ...[
            heading('Tài khoản'),
            PfDividedCard(
              children: [
                PfSettingsRow(
                  title: 'Thiết bị tin cậy',
                  subtitle: 'Xoá thiết bị này khỏi danh sách bỏ qua xác thực 2 lớp',
                  onTap: _forgetDevice,
                ),
                PfSettingsRow(title: 'Xoá tài khoản', destructive: true, onTap: _deleteAccount),
              ],
            ),
          ],
        ],
      ),
    );
  }

  static String _formatTime(DateTime t) => '${PfFormat.time(t)} ${PfFormat.date(t)}';
}
