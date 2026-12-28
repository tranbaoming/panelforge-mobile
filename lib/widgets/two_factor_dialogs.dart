import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../design/pf_ui.dart';
import '../providers/api_providers.dart';
import '../services/api_client.dart';

/// Mở bottom sheet thiết lập 2FA (TOTP RFC 6238):
/// Bước 1: gọi POST /api/auth/enable-2fa, hiển thị QR, khóa thủ công + sao chép, nút mở ứng dụng Authenticator.
/// Bước 2: nhập mã 6 chữ số → POST /api/auth/verify-2fa → làm mới phiên & đóng sheet.
Future<void> showTwoFactorSetupSheet(BuildContext context, WidgetRef ref) {
  return showPfSheet<void>(
    context,
    title: 'Cài đặt 2FA Authenticator',
    useRootNavigator: false,
    builder: (_) => const _TwoFactorSetupSheet(),
  );
}

class _TwoFactorSetupSheet extends ConsumerStatefulWidget {
  const _TwoFactorSetupSheet();

  @override
  ConsumerState<_TwoFactorSetupSheet> createState() => _TwoFactorSetupSheetState();
}

class _TwoFactorSetupSheetState extends ConsumerState<_TwoFactorSetupSheet> {
  final _codeController = TextEditingController();
  TwoFactorSetupModel? _setup;
  bool _loadingSetup = true;
  bool _submitting = false;
  bool _copied = false;
  String? _loadError;
  String? _submitError;

  @override
  void initState() {
    super.initState();
    _loadSetup();
  }

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _loadSetup() async {
    setState(() {
      _loadingSetup = true;
      _loadError = null;
    });
    try {
      final setup = await ref.read(authStateProvider.notifier).enableTwoFactor();
      if (!mounted) return;
      setState(() {
        _setup = setup;
        _loadingSetup = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingSetup = false;
        _loadError = e is ApiException ? e.message : 'Không thể khởi tạo thiết lập 2FA. Vui lòng thử lại.';
      });
    }
  }

  Future<void> _copyKey() async {
    final setup = _setup;
    if (setup == null) return;
    final keyText = setup.formattedKey.isNotEmpty ? setup.formattedKey : setup.sharedKey;
    if (keyText.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: keyText));
    if (!mounted) return;
    setState(() => _copied = true);
    Future<void>.delayed(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  Future<void> _openAuthenticatorApp() async {
    final uriStr = _setup?.authenticatorUri ?? '';
    if (uriStr.isEmpty) return;
    try {
      final uri = Uri.parse(uriStr);
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      // Bỏ qua nhẹ nhàng nếu thiết bị không có ứng dụng hỗ trợ otpauth://
    }
  }

  Future<void> _confirmSetup() async {
    if (_submitting) return;
    final code = _codeController.text.trim();
    if (code.length != 6) {
      setState(() => _submitError = 'Vui lòng nhập đủ 6 chữ số từ ứng dụng Authenticator.');
      return;
    }

    setState(() {
      _submitting = true;
      _submitError = null;
    });

    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      final message = await ref.read(authStateProvider.notifier).confirmTwoFactorSetup(code);
      if (!mounted) return;
      navigator.pop();
      messenger.showSnackBar(pfToastSnackBar(message));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _submitError = e is ApiException ? e.message : 'Mã xác thực không hợp lệ. Vui lòng thử lại.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_loadingSetup) ...[
            const SizedBox(height: 28),
            const Center(child: CircularProgressIndicator()),
            const SizedBox(height: 14),
            Text(
              'Đang khởi tạo mã bảo mật 2FA...',
              textAlign: TextAlign.center,
              style: PfText.bodyMd.copyWith(color: c.onSurfaceMeta),
            ),
            const SizedBox(height: 28),
          ] else if (_loadError != null) ...[
            const SizedBox(height: 12),
            PfStatusStrip(message: _loadError!, tone: PfTone.error),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: PfOutlineButton(label: 'Đóng', onPressed: () => Navigator.of(context).pop()),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: PfPrimaryButton(label: 'Thử lại', onPressed: _loadSetup),
                ),
              ],
            ),
          ] else if (_setup != null) ...[
            Text(
              'Bước 1: Quét mã QR bằng Google Authenticator, Authy hoặc ứng dụng TOTP tương thích.',
              style: PfText.bodyMd.copyWith(color: c.onSurface),
            ),
            const SizedBox(height: 14),
            if (_setup!.authenticatorUri.isNotEmpty)
              Center(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: PfColors.paper,
                    border: Border.all(color: c.pen, width: PfStroke.control),
                  ),
                  child: QrImageView(
                    data: _setup!.authenticatorUri,
                    version: QrVersions.auto,
                    size: 176,
                    backgroundColor: PfColors.paper,
                  ),
                ),
              ),
            const SizedBox(height: 14),
            Text('Hoặc nhập khóa thủ công:', style: PfText.labelMd.copyWith(color: c.onSurfaceMeta)),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
              decoration: BoxDecoration(
                color: c.surfaceContainerLow,
                border: Border.all(color: c.pen, width: PfStroke.control),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: SelectableText(
                      _setup!.formattedKey.isNotEmpty ? _setup!.formattedKey : _setup!.sharedKey,
                      style: PfText.bodySm.copyWith(color: c.onSurface, fontFeatures: PfText.tabular),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: _copyKey,
                    icon: Icon(
                      _copied ? Icons.check_rounded : Icons.copy_rounded,
                      size: 16,
                      color: _copied ? c.successFg : c.accentText,
                    ),
                    label: Text(
                      _copied ? 'Đã chép' : 'Sao chép',
                      style: PfText.labelMd.copyWith(color: _copied ? c.successFg : c.accentText),
                    ),
                  ),
                ],
              ),
            ),
            if (_setup!.authenticatorUri.isNotEmpty) ...[
              const SizedBox(height: 10),
              PfOutlineButton(
                label: 'Mở ứng dụng Authenticator',
                icon: const Icon(Icons.open_in_new_rounded, size: 18),
                expand: true,
                onPressed: _submitting ? null : _openAuthenticatorApp,
              ),
            ],
            const SizedBox(height: 18),
            Text(
              'Bước 2: Nhập mã 6 chữ số từ ứng dụng Authenticator để kích hoạt.',
              style: PfText.bodyMd.copyWith(color: c.onSurface),
            ),
            const SizedBox(height: 10),
            if (_submitError != null) ...[
              PfStatusStrip(message: _submitError!, tone: PfTone.error),
              const SizedBox(height: 10),
            ],
            TextField(
              key: const ValueKey('2fa-setup-code'),
              controller: _codeController,
              enabled: !_submitting,
              keyboardType: TextInputType.number,
              maxLength: 6,
              textAlign: TextAlign.center,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _confirmSetup(),
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              style: PfText.displayMd.copyWith(color: c.onSurface, letterSpacing: 6, fontFeatures: PfText.tabular),
              decoration: const InputDecoration(hintText: '000000', counterText: ''),
            ),
            const SizedBox(height: 14),
            PfPrimaryButton(
              key: const ValueKey('2fa-setup-confirm'),
              label: 'Xác nhận & Bật 2FA',
              expand: true,
              loading: _submitting,
              onPressed: _confirmSetup,
            ),
          ],
        ],
      ),
    );
  }
}

/// Hộp thoại tắt 2FA (yêu cầu mã 6 chữ số TOTP + mật khẩu hiện tại; tài khoản Google có thể để trống mật khẩu).
Future<void> showDisableTwoFactorDialog(BuildContext context, WidgetRef ref) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => const _DisableTwoFactorDialog(),
  );
}

class _DisableTwoFactorDialog extends ConsumerStatefulWidget {
  const _DisableTwoFactorDialog();

  @override
  ConsumerState<_DisableTwoFactorDialog> createState() => _DisableTwoFactorDialogState();
}

class _DisableTwoFactorDialogState extends ConsumerState<_DisableTwoFactorDialog> {
  final _codeController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _codeController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final code = _codeController.text.trim();
    if (code.length != 6) {
      setState(() => _error = 'Vui lòng nhập đủ 6 chữ số từ ứng dụng Authenticator.');
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });

    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      final message = await ref.read(authStateProvider.notifier).disableTwoFactor(code, _passwordController.text);
      if (!mounted) return;
      navigator.pop();
      messenger.showSnackBar(pfToastSnackBar(message));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = e is ApiException ? e.message : 'Không thể tắt 2FA. Vui lòng thử lại.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    return AlertDialog(
      title: const Text('Tắt xác thực 2 bước (2FA)'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Nhập mã 6 chữ số từ ứng dụng Authenticator và mật khẩu hiện tại để tắt 2FA. Tài khoản đăng nhập Google không có mật khẩu có thể để trống ô mật khẩu.',
              style: PfText.bodyMd.copyWith(color: c.onSurfaceMeta),
            ),
            const SizedBox(height: 14),
            if (_error != null) ...[PfStatusStrip(message: _error!, tone: PfTone.error), const SizedBox(height: 10)],
            TextField(
              key: const ValueKey('2fa-disable-code'),
              controller: _codeController,
              enabled: !_submitting,
              keyboardType: TextInputType.number,
              maxLength: 6,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              style: PfText.bodyMd.copyWith(color: c.onSurface, fontFeatures: PfText.tabular),
              decoration: const InputDecoration(hintText: 'Mã 6 chữ số', counterText: ''),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const ValueKey('2fa-disable-password'),
              controller: _passwordController,
              enabled: !_submitting,
              obscureText: _obscurePassword,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submit(),
              style: PfText.bodyMd.copyWith(color: c.onSurface),
              decoration: InputDecoration(
                hintText: 'Mật khẩu hiện tại',
                suffixIcon: IconButton(
                  tooltip: _obscurePassword ? 'Hiện mật khẩu' : 'Ẩn mật khẩu',
                  onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                  icon: Icon(
                    _obscurePassword ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                    size: 18,
                    color: c.onSurfaceMeta,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        PfLinkButton(
          label: 'Huỷ',
          foreground: c.onSurfaceMeta,
          onPressed: _submitting ? null : () => Navigator.of(context).pop(),
        ),
        PfOutlineButton(
          key: const ValueKey('2fa-disable-confirm'),
          label: _submitting ? 'Đang tắt...' : 'Tắt 2FA',
          compact: true,
          foreground: c.errorFg,
          onPressed: _submitting ? null : _submit,
        ),
      ],
    );
  }
}
