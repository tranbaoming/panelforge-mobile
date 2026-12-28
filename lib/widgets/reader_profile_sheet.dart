import 'package:flutter/material.dart';
import '../design/pf_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../models/api_dtos.dart';
import '../providers/api_providers.dart';
import '../services/api_client.dart';
import 'wallet_topup_dialog.dart';

/// Bảng BottomSheet Hồ sơ Độc giả (Reader Profile) theo chuẩn Dark Obsidian
class ReaderProfileSheet extends ConsumerStatefulWidget {
  const ReaderProfileSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => const ReaderProfileSheet(),
    );
  }

  @override
  ConsumerState<ReaderProfileSheet> createState() => _ReaderProfileSheetState();
}

class _ReaderProfileSheetState extends ConsumerState<ReaderProfileSheet> {
  bool _isLoading = false;

  // ─── 1. Xử lý Đăng xuất 3 bước chuẩn Backend ─────────────────────────────
  Future<void> _handleLogout() async {
    final shouldLogout = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Xác nhận đăng xuất'),
        content: Text('Bạn có chắc chắn muốn đăng xuất khỏi tài khoản trên thiết bị này không?'),
        actions: [
          PfLinkButton(label: 'Hủy', foreground: ctx.pf.onSurfaceMeta, onPressed: () => Navigator.of(ctx).pop(false)),
          PfPrimaryButton(label: 'Đăng xuất', compact: true, onPressed: () => Navigator.of(ctx).pop(true)),
        ],
      ),
    );

    if (shouldLogout != true) return;

    setState(() => _isLoading = true);

    try {
      final authService = ref.read(authServiceProvider);
      // (1) Gọi API /api/auth/logout revoke token trên DB
      // (2) Xóa sạch CookieJar, SharedPreferences
      // (3) Đặt lại trạng thái về unauthenticated
      final msg = await authService.logout();

      if (!mounted) return;
      setState(() => _isLoading = false);
      Navigator.of(context).pop(); // đóng profile sheet

      // Refesh lại ví và trạng thái
      ref.invalidate(walletNotifierProvider);

      if (context.mounted) {
        context.go('/login');
      }

      showPfToast(context, msg, icon: Icons.info_outline_rounded);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      showPfToast(context, 'Lỗi khi đăng xuất: $e', icon: Icons.error_outline_rounded);
    }
  }

  // ─── 2. Quên thiết bị tin cậy 2FA ────────────────────────────────────────
  Future<void> _handleForgetDevice() async {
    setState(() => _isLoading = true);
    try {
      final authService = ref.read(authServiceProvider);
      final msg = await authService.forgetDevice();

      if (!mounted) return;
      setState(() => _isLoading = false);

      showPfToast(context, msg);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      showPfToast(context, 'Không thể xóa thiết bị: $e', icon: Icons.error_outline_rounded);
    }
  }

  // ─── 3. Đổi mật khẩu an toàn ─────────────────────────────────────────────
  void _showChangePasswordDialog() => showChangePasswordDialog(context, ref);

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authStateProvider);
    final user = authState.user;
    final walletAsync = ref.watch(walletNotifierProvider);

    final balanceVnd = walletAsync.asData?.value.balanceVnd ?? 0;

    return Container(
      decoration: BoxDecoration(
        color: context.pf.surfaceContainer,
        borderRadius: PfRadius.sheetTop,
        border: Border(
          top: BorderSide(color: context.pf.pen, width: PfStroke.panel),
        ),
      ),
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Drag handle
          Center(
            child: Container(width: 40, height: 4, decoration: BoxDecoration(color: context.pf.outlineStrong)),
          ),
          const SizedBox(height: 20),

          // Header Profile
          Row(
            children: [
              // Avatar
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: context.pf.surfaceContainerLow,
                  shape: BoxShape.circle,
                  border: Border.all(color: context.pf.pen, width: PfStroke.control),
                ),
                child: Center(
                  child: Text(
                    user != null && user.fullName.isNotEmpty ? user.fullName.substring(0, 1).toUpperCase() : 'R',
                    style: PfText.displayMd.copyWith(color: context.pf.accentText),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            user?.fullName ?? 'Độc Giả',
                            style: PfText.titleMd.copyWith(color: context.pf.onSurface),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        // Role badge
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: authState.isRestricted ? context.pf.warningBg : context.pf.surfaceContainerLow,
                            border: Border.all(
                              color: authState.isRestricted ? context.pf.warningFg : context.pf.accentText,
                            ),
                          ),
                          child: Text(
                            authState.isRestricted ? 'READER (WEB PRO)' : 'READER',
                            style: PfText.labelSm.copyWith(
                              color: authState.isRestricted ? context.pf.warningFg : context.pf.accentText,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      user?.email ?? 'Chưa xác định email',
                      style: PfText.labelMd.copyWith(color: context.pf.onSurfaceMeta),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),

          // Thẻ cảnh báo quyền Web nếu là restrictedReader
          if (authState.isRestricted && authState.restrictionNotice != null) ...[
            PfStatusStrip(message: authState.restrictionNotice!, icon: Icons.info_outline_rounded),
            const SizedBox(height: 14),
          ],

          // Thẻ Thông tin Ví & Thiết bị
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: context.pf.surfaceContainerLow,
              border: Border.all(color: context.pf.pen, width: PfStroke.control),
            ),
            child: Column(
              children: [
                // Số dư ví
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.account_balance_wallet_rounded, color: context.pf.accentText, size: 20),
                        const SizedBox(width: 8),
                        Text('Số dư Ví:', style: PfText.labelMd.copyWith(color: context.pf.onSurfaceMeta)),
                      ],
                    ),
                    Row(
                      children: [
                        Text(
                          formatVnd(balanceVnd),
                          style: PfText.titleMd.copyWith(color: context.pf.onSurface, fontFeatures: PfText.tabular),
                        ),
                        const SizedBox(width: 8),
                        InkWell(
                          onTap: () {
                            Navigator.of(context).pop();
                            WalletTopupDialog.show(context);
                          },
                          child: Icon(Icons.add_circle_outline_rounded, color: context.pf.accentText, size: 18),
                        ),
                      ],
                    ),
                  ],
                ),
                Divider(color: context.pf.outline, height: 20),
                // Thiết bị hiện tại
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.devices_rounded, color: context.pf.onSurfaceMeta, size: 18),
                        const SizedBox(width: 8),
                        Text('Thiết bị:', style: PfText.labelMd.copyWith(color: context.pf.onSurfaceMeta)),
                      ],
                    ),
                    Flexible(
                      child: Text(
                        ApiClient.deviceDisplayName,
                        textAlign: TextAlign.end,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: PfText.labelMd.copyWith(color: context.pf.onSurface),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          // Menu Actions
          _buildActionButton(
            icon: Icons.password_rounded,
            label: 'Đổi mật khẩu an toàn',
            onTap: _showChangePasswordDialog,
          ),
          const SizedBox(height: 8),

          _buildActionButton(
            icon: Icons.phonelink_erase_rounded,
            label: 'Quên thiết bị tin cậy 2FA',
            onTap: _isLoading ? null : _handleForgetDevice,
          ),
          const SizedBox(height: 16),

          // Nút Đăng xuất
          PfOutlineButton(
            label: 'Đăng Xuất Khỏi Thiết Bị',
            icon: _isLoading
                ? SizedBox.square(
                    dimension: 16,
                    child: CircularProgressIndicator(strokeWidth: 2, color: context.pf.errorFg),
                  )
                : const Icon(Icons.logout_rounded, size: 18),
            expand: true,
            foreground: context.pf.errorFg,
            onPressed: _isLoading ? null : _handleLogout,
          ),
        ],
      ),
    );
  }

  Widget _buildActionButton({required IconData icon, required String label, required VoidCallback? onTap}) {
    return InkWell(
      onTap: onTap,
      borderRadius: PfRadius.controlAll,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: context.pf.surfaceContainer,
          borderRadius: PfRadius.controlAll,
          border: Border.all(color: context.pf.pen, width: PfStroke.control),
        ),
        child: Row(
          children: [
            Icon(icon, color: context.pf.accentText, size: 18),
            const SizedBox(width: 12),
            Expanded(
              child: Text(label, style: PfText.bodySm.copyWith(color: context.pf.onSurface)),
            ),
            Icon(Icons.chevron_right_rounded, color: context.pf.onSurfaceMeta, size: 18),
          ],
        ),
      ),
    );
  }
}

/// Dialog Đổi mật khẩu an toàn (mật khẩu hiện tại + OTP email). Dùng từ sheet Hồ sơ và màn Cá nhân.
void showChangePasswordDialog(BuildContext context, WidgetRef ref) {
  final currentPasswordController = TextEditingController();
  final newPasswordController = TextEditingController();
  final otpController = TextEditingController();

  bool isSendingOtp = false;
  bool isChanging = false;
  String? dialogError;
  String? dialogNotice;

  showDialog(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (context, setDialogState) {
        return AlertDialog(
          title: const Text('Đổi mật khẩu an toàn'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Vì lý do bảo mật, bạn cần nhập mật khẩu hiện tại và mã OTP xác nhận gửi về email:',
                  style: PfText.bodyMd.copyWith(color: context.pf.onSurfaceMeta),
                ),
                const SizedBox(height: 14),

                if (dialogError != null) ...[
                  PfStatusStrip(message: dialogError!, tone: PfTone.error),
                  const SizedBox(height: 10),
                ],

                if (dialogNotice != null) ...[
                  PfStatusStrip(message: dialogNotice!, tone: PfTone.success),
                  const SizedBox(height: 10),
                ],

                TextField(
                  controller: currentPasswordController,
                  obscureText: true,
                  style: PfText.bodyMd.copyWith(color: context.pf.onSurface),
                  decoration: const InputDecoration(hintText: 'Mật khẩu hiện tại'),
                ),
                const SizedBox(height: 10),

                TextField(
                  controller: newPasswordController,
                  obscureText: true,
                  style: PfText.bodyMd.copyWith(color: context.pf.onSurface),
                  decoration: const InputDecoration(hintText: 'Mật khẩu mới (tối thiểu 6 ký tự)'),
                ),
                const SizedBox(height: 10),

                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: otpController,
                        keyboardType: TextInputType.number,
                        style: PfText.bodyMd.copyWith(color: context.pf.onSurface),
                        decoration: const InputDecoration(hintText: 'Mã OTP Email'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    PfOutlineButton(
                      label: isSendingOtp ? 'Đang gửi' : 'Nhận OTP',
                      compact: true,
                      foreground: context.pf.accentText,
                      onPressed: isSendingOtp
                          ? null
                          : () async {
                              setDialogState(() {
                                isSendingOtp = true;
                                dialogError = null;
                                dialogNotice = null;
                              });
                              try {
                                final auth = ref.read(authServiceProvider);
                                final msg = await auth.sendChangePasswordOtp();
                                setDialogState(() {
                                  isSendingOtp = false;
                                  dialogNotice = msg;
                                });
                              } catch (e) {
                                setDialogState(() {
                                  isSendingOtp = false;
                                  dialogError = e.toString().replaceAll('ApiException: ', '');
                                });
                              }
                            },
                    ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            PfLinkButton(label: 'Hủy', foreground: context.pf.onSurfaceMeta, onPressed: () => Navigator.of(ctx).pop()),
            PfPrimaryButton(
              label: 'Xác nhận đổi',
              compact: true,
              loading: isChanging,
              onPressed: isChanging
                  ? null
                  : () async {
                      final curPass = currentPasswordController.text;
                      final newPass = newPasswordController.text;
                      final otp = otpController.text.trim();

                      if (curPass.isEmpty || newPass.isEmpty || otp.isEmpty) {
                        setDialogState(() => dialogError = 'Vui lòng điền đầy đủ các thông tin.');
                        return;
                      }

                      setDialogState(() {
                        isChanging = true;
                        dialogError = null;
                      });

                      try {
                        final auth = ref.read(authServiceProvider);
                        final msg = await auth.changePassword(
                          currentPassword: curPass,
                          newPassword: newPass,
                          emailOtp: otp,
                        );

                        if (context.mounted) {
                          Navigator.of(ctx).pop();
                          showPfToast(context, msg);
                        }
                      } catch (e) {
                        setDialogState(() {
                          isChanging = false;
                          dialogError = e.toString().replaceAll('ApiException: ', '');
                        });
                      }
                    },
            ),
          ],
        );
      },
    ),
  );
}
