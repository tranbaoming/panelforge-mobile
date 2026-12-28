import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../providers/api_providers.dart';
import '../../services/api_client.dart' show ApiException;
import '../../design/pf_ui.dart';

enum _LoginViewMode {
  /// Bước 1 (mặc định): nhập Email, hệ thống kiểm tra đã có tài khoản chưa.
  emailInput,

  /// Bước 2B: email đã có tài khoản → nhập mật khẩu.
  loginPassword,

  /// Bước 2A: email chưa có tài khoản → tạo tài khoản mới.
  registerNew,
  twoFactor,
  verifyEmail,
  forgotPassword,
  resetPassword,
}

/// M14 Đăng nhập / Đăng ký: thanh logo, tranh minh hoạ, tab Đăng nhập / Tạo tài khoản, ô nhập viền mực,
/// theo luồng Email trước (Email → Mật khẩu / Đăng ký → 2FA / kích hoạt / quên mật khẩu).
class LoginPage extends ConsumerStatefulWidget {
  /// Đường dẫn nội bộ cần mở lại sau khi đăng nhập (vd. `/reader/<series>?chapterId=...`).
  /// Đã được lọc bằng `safeLoginRedirect` ở router.
  final String? redirect;

  const LoginPage({super.key, this.redirect});

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  _LoginViewMode _mode = _LoginViewMode.emailInput;

  // Login Controllers
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  // Focus Nodes
  final _emailFocusNode = FocusNode();
  final _passwordFocusNode = FocusNode();

  // Register Controllers
  final _registerFullNameController = TextEditingController();
  final _registerPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  // Multi-step Controllers
  final _totpController = TextEditingController();
  final _verifyPinController = TextEditingController();
  final _forgotEmailController = TextEditingController();
  final _resetTokenController = TextEditingController();
  final _newPasswordController = TextEditingController();

  // State flags
  bool _rememberDevice = true;
  bool _obscurePassword = true;
  bool _obscureRegisterPassword = true;
  bool _obscureConfirmPassword = true;
  bool _obscureNewPassword = true;
  bool _isLoading = false;
  bool _finished = false;
  String? _errorMessage;
  String? _successNotice;

  @override
  void initState() {
    super.initState();
    _emailFocusNode.addListener(_onFocusChange);
    _passwordFocusNode.addListener(_onFocusChange);
  }

  void _onFocusChange() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _emailFocusNode.removeListener(_onFocusChange);
    _passwordFocusNode.removeListener(_onFocusChange);
    _emailFocusNode.dispose();
    _passwordFocusNode.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _registerFullNameController.dispose();
    _registerPasswordController.dispose();
    _confirmPasswordController.dispose();
    _totpController.dispose();
    _verifyPinController.dispose();
    _forgotEmailController.dispose();
    _resetTokenController.dispose();
    _newPasswordController.dispose();
    super.dispose();
  }

  void _clearFeedback() {
    setState(() {
      _errorMessage = null;
      _successNotice = null;
    });
  }

  // ─── 1. Đăng nhập Email & Mật khẩu ───────────────────────────────────────
  Future<void> _handleLogin() async {
    setState(() {
      _errorMessage = null;
      _successNotice = null;
    });

    final email = _emailController.text.trim().toLowerCase();
    final password = _passwordController.text;

    if (email.isEmpty) {
      setState(() => _errorMessage = 'Vui lòng nhập Email tài khoản.');
      return;
    }
    if (password.isEmpty) {
      setState(() => _errorMessage = 'Vui lòng nhập Mật khẩu.');
      return;
    }

    setState(() => _isLoading = true);

    try {
      final authService = ref.read(authServiceProvider);
      final resp = await authService.login(email: email, password: password);

      if (!mounted) return;
      setState(() => _isLoading = false);

      // Nếu yêu cầu xác thực 2FA TOTP (cookie pf_2fa đã được lưu tự động)
      if (resp.requiresTwoFactor) {
        setState(() {
          _mode = _LoginViewMode.twoFactor;
          _successNotice = resp.message ?? 'Vui lòng nhập mã 6 số từ Google/Microsoft Authenticator.';
        });
        return;
      }

      // Kiểm tra trạng thái kích hoạt tài khoản
      if (resp.user != null && !resp.user!.isEmailConfirmed) {
        setState(() {
          _mode = _LoginViewMode.verifyEmail;
          _errorMessage = 'Tài khoản chưa được kích hoạt email. Vui lòng nhập mã PIN xác thực.';
        });
        return;
      }

      // Gán vững chắc trạng thái Reader vào authStateProvider
      if (resp.user != null) {
        ref.read(authStateProvider.notifier).updateState(AuthState(role: MobileAuthRole.reader, user: resp.user));
      }

      // Đăng nhập thành công -> mở tiếp chương / trang người dùng vừa bấm
      _finishLogin();
    } catch (e) {
      if (!mounted) return;
      // Backend trả 401 "Tài khoản chưa được kích hoạt..." cho email chưa xác thực →
      // chuyển sang bước nhập PIN (có nút gửi lại mã) thay vì để người dùng kẹt ở form mật khẩu.
      if (_isEmailNotConfirmedError(e)) {
        setState(() {
          _isLoading = false;
          _mode = _LoginViewMode.verifyEmail;
          _verifyPinController.clear();
          _errorMessage = null;
          _successNotice = 'Tài khoản chưa được kích hoạt. Nhập mã PIN đã gửi về email, hoặc bấm "Gửi lại mã PIN".';
        });
        return;
      }
      setState(() {
        _isLoading = false;
        _errorMessage = e.toString().replaceAll('ApiException: ', '');
      });
    }
  }

  static bool _isEmailNotConfirmedError(Object e) {
    if (e is! ApiException || e.statusCode != 401) return false;
    final msg = e.message.toLowerCase();
    return msg.contains('chưa được kích hoạt') || msg.contains('mã pin');
  }

  // ─── 2. Đăng ký tài khoản Độc giả mới ────────────────────────────────────
  Future<void> _handleRegister() async {
    setState(() {
      _errorMessage = null;
      _successNotice = null;
    });

    final fullName = _registerFullNameController.text.trim();
    final email = _emailController.text.trim().toLowerCase();
    final password = _registerPasswordController.text;
    final confirm = _confirmPasswordController.text;

    if (fullName.isEmpty) {
      setState(() => _errorMessage = 'Vui lòng nhập Biệt danh.');
      return;
    }
    if (email.isEmpty || !email.contains('@')) {
      setState(() => _errorMessage = 'Vui lòng nhập địa chỉ Email hợp lệ.');
      return;
    }
    if (password.length < 6) {
      setState(() => _errorMessage = 'Mật khẩu phải có ít nhất 6 ký tự.');
      return;
    }
    if (confirm != password) {
      setState(() => _errorMessage = 'Mật khẩu nhập lại không khớp.');
      return;
    }

    setState(() => _isLoading = true);

    try {
      final authService = ref.read(authServiceProvider);
      final resp = await authService.register(email: email, password: password, fullName: fullName);

      if (!mounted) return;
      setState(() => _isLoading = false);

      if (resp.token != null && resp.user != null) {
        _finishLogin();
        return;
      }

      // Backend yêu cầu nhập mã OTP kích hoạt gửi về Email
      setState(() {
        _mode = _LoginViewMode.verifyEmail;
        _successNotice =
            resp.message ?? 'Đăng ký tài khoản thành công! Vui lòng kiểm tra email để lấy mã PIN kích hoạt.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = e.toString().replaceAll('ApiException: ', '');
      });
    }
  }

  // ─── 3. Đăng nhập với Google chính thức ──────────────────────────────────────
  Future<void> _handleGoogleSignIn() async {
    try {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
      });

      final authService = ref.read(authServiceProvider);
      final resp = await authService.signInWithGoogle();

      if (!mounted) return;
      setState(() => _isLoading = false);

      if (resp == null) {
        // Người dùng hủy chọn tài khoản Google (cancel)
        return;
      }

      if (resp.user != null || ref.read(authStateProvider).isAuthenticated) {
        if (resp.user != null) {
          ref.read(authStateProvider.notifier).updateState(AuthState(role: MobileAuthRole.reader, user: resp.user));
        }
        _finishLogin();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = e.toString().replaceAll('ApiException: ', '');
      });
    }
  }

  // ─── 4. Xác thực 2 bước (2FA TOTP) ───────────────────────────────────────
  Future<void> _handleVerify2FA() async {
    final code = _totpController.text.trim();
    if (code.length != 6) {
      setState(() => _errorMessage = 'Vui lòng nhập đúng 6 chữ số mã Authenticator.');
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _successNotice = null;
    });

    try {
      final authService = ref.read(authServiceProvider);
      final resp = await authService.verifyTwoFactor(
        code: code,
        email: _emailController.text.trim().toLowerCase(),
        rememberDevice: _rememberDevice,
      );

      if (!mounted) return;
      setState(() => _isLoading = false);

      if (resp.user != null) {
        ref.read(authStateProvider.notifier).updateState(AuthState(role: MobileAuthRole.reader, user: resp.user));
      }
      _finishLogin();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = e.toString().replaceAll('ApiException: ', '');
      });
    }
  }

  // ─── 5. Kích hoạt Email qua mã PIN ────────────────────────────────────────
  Future<void> _handleVerifyEmail() async {
    final email = _emailController.text.trim().toLowerCase();
    final pin = _verifyPinController.text.trim();

    if (pin.isEmpty) {
      setState(() => _errorMessage = 'Vui lòng nhập mã PIN kích hoạt.');
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _successNotice = null;
    });

    try {
      final authService = ref.read(authServiceProvider);
      await authService.verifyEmail(email: email, token: pin);

      if (!mounted) return;
      if (ref.read(authStateProvider).isAuthenticated) {
        setState(() => _isLoading = false);
        _finishLogin();
        return;
      }
      // Kích hoạt xong nhưng chưa có phiên đăng nhập → quay về form Đăng nhập (email đã điền sẵn).
      setState(() {
        _isLoading = false;
        _mode = _LoginViewMode.loginPassword;
        _successNotice = 'Kích hoạt tài khoản thành công! Vui lòng đăng nhập để tiếp tục.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = e.toString().replaceAll('ApiException: ', '');
      });
    }
  }

  Future<void> _handleResendVerification() async {
    final email = _emailController.text.trim().toLowerCase();
    if (email.isEmpty) {
      setState(() => _errorMessage = 'Vui lòng nhập email tài khoản của bạn.');
      return;
    }
    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _successNotice = null;
    });
    try {
      final msg = await ref.read(authServiceProvider).resendVerification(email: email);
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _successNotice = msg;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = e.toString();
      });
    }
  }

  // ─── 6. Quên mật khẩu & Đặt lại mật khẩu ──────────────────────────────────
  Future<void> _handleForgotPassword() async {
    final email = _forgotEmailController.text.trim().toLowerCase();
    if (email.isEmpty) {
      setState(() => _errorMessage = 'Vui lòng nhập email tài khoản của bạn.');
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final authService = ref.read(authServiceProvider);
      final msg = await authService.forgotPassword(email: email);

      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _mode = _LoginViewMode.resetPassword;
        _successNotice = msg;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = e.toString().replaceAll('ApiException: ', '');
      });
    }
  }

  Future<void> _handleResetPassword() async {
    final email = _forgotEmailController.text.trim().toLowerCase();
    final token = _resetTokenController.text.trim();
    final newPass = _newPasswordController.text;

    if (token.isEmpty || newPass.isEmpty) {
      setState(() => _errorMessage = 'Vui lòng nhập đầy đủ mã OTP và mật khẩu mới.');
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final authService = ref.read(authServiceProvider);
      final msg = await authService.resetPassword(email: email, token: token, newPassword: newPass);

      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _mode = _LoginViewMode.loginPassword;
        _successNotice = msg;
        _passwordController.clear();
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = e.toString().replaceAll('ApiException: ', '');
      });
    }
  }

  // ─── 7. Điều hướng sau khi đăng nhập / khi đóng màn hình ─────────────────
  /// Đăng nhập thành công:
  /// - Mở từ nút "Đọc" trong app (`ensureLoggedInForReading`) → đóng màn này và trả `true`; nút đó tự mở tiếp chương.
  /// - Có `redirect` (điều hướng thẳng tới /reader/...) → thay màn này bằng đúng trang đích.
  /// - Còn lại → về Trang chủ.
  static const Set<String> _shellTabRoutes = {'/', '/library', '/wallet', '/notifications', '/profile'};

  void _finishLogin() {
    if (_finished || !mounted) return;
    _finished = true;
    // Đổi trạng thái đăng nhập làm GoRouter làm mới (refreshListenable) và dựng lại cấu hình
    // điều hướng đang có — gồm cả /login. Điều hướng ngay lúc này thì bị lần làm mới đó ghi đè
    // (màn Đăng nhập hiện lại dù đã đăng nhập). Chờ sau frame kế tiếp rồi mới rời màn này.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _navigateAfterLogin();
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  void _navigateAfterLogin() {
    final target = widget.redirect;
    final canPop = context.canPop();
    if (target != null) {
      if (_shellTabRoutes.contains(target)) {
        context.go(target);
      } else if (canPop) {
        context.pushReplacement(target);
      } else {
        context.go('/');
        context.push(target);
      }
    } else if (canPop) {
      context.pop(true);
    } else {
      context.go('/');
    }
  }

  /// Đóng màn Đăng nhập để tiếp tục lướt kho truyện (không cần tài khoản).
  void _close() {
    if (context.canPop()) {
      context.pop(false);
    } else {
      context.go('/');
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AuthState>(authStateProvider, (previous, next) {
      if (next.isAuthenticated && mounted) {
        _finishLogin();
      }
    });
    ref.listen<int>(loginSuccessTickProvider, (previous, next) {
      if (mounted) _finishLogin();
    });

    final c = context.pf;
    final onFirstStep = _mode == _LoginViewMode.emailInput;
    final tab = switch (_mode) {
      _LoginViewMode.emailInput => _createTab ? 1 : 0,
      _LoginViewMode.loginPassword => 0,
      _LoginViewMode.registerNew => 1,
      _ => null,
    };
    return Scaffold(
      backgroundColor: c.surfaceContainer,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _AuthTopBar(closes: onFirstStep, onPressed: _isLoading ? null : _onBack),
          Expanded(
            child: SafeArea(
              top: false,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(PfSpace.screenMargin, PfSpace.lg, PfSpace.screenMargin, PfSpace.xl),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (onFirstStep) ...[const _AuthArt(), const SizedBox(height: PfSpace.md)],
                    if (tab != null) ...[
                      PfUnderlineTabs(
                        labels: const ['Đăng nhập', 'Tạo tài khoản'],
                        selectedIndex: tab,
                        onChanged: _onTab,
                      ),
                      const SizedBox(height: PfSpace.lg),
                    ],
                    if (_errorMessage != null) ...[
                      PfStatusStrip(message: _errorMessage!, tone: PfTone.error),
                      const SizedBox(height: PfSpace.md),
                    ],
                    if (_successNotice != null) ...[
                      PfStatusStrip(message: _successNotice!, tone: PfTone.success),
                      const SizedBox(height: PfSpace.md),
                    ],
                    AnimatedSwitcher(
                      duration: PfMotion.sheetEnter,
                      transitionBuilder: (child, anim) => FadeTransition(opacity: anim, child: child),
                      child: KeyedSubtree(key: ValueKey(_mode), child: _buildFormContent()),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Hai tab đều bắt đầu từ bước Email: máy chủ cho biết email đã có tài khoản hay chưa.
  void _onTab(int index) {
    if (_isLoading) return;
    _clearFeedback();
    setState(() {
      _createTab = index == 1;
      final onTabStep = _mode == (_createTab ? _LoginViewMode.registerNew : _LoginViewMode.loginPassword);
      if (!onTabStep) _mode = _LoginViewMode.emailInput;
    });
  }

  /// Nút ←: ở bước nhập Email thì đóng màn; ở các bước sau thì lùi về bước trước.
  void _onBack() {
    switch (_mode) {
      case _LoginViewMode.emailInput:
        _close();
      case _LoginViewMode.loginPassword:
      case _LoginViewMode.registerNew:
        _goToStep(_LoginViewMode.emailInput);
      case _LoginViewMode.twoFactor:
      case _LoginViewMode.verifyEmail:
      case _LoginViewMode.forgotPassword:
      case _LoginViewMode.resetPassword:
        _goToStep(_LoginViewMode.loginPassword);
    }
  }

  Widget _buildFormContent() {
    switch (_mode) {
      case _LoginViewMode.emailInput:
        return _buildEmailStep();
      case _LoginViewMode.loginPassword:
        return _buildLoginPasswordStep();
      case _LoginViewMode.registerNew:
        return _buildRegisterStep();
      case _LoginViewMode.twoFactor:
        return _buildTwoFactorForm();
      case _LoginViewMode.verifyEmail:
        return _buildVerifyEmailForm();
      case _LoginViewMode.forgotPassword:
        return _buildForgotPasswordForm();
      case _LoginViewMode.resetPassword:
        return _buildResetPasswordForm();
    }
  }

  // ─── Thành phần dùng chung ───────────────────────────────────────────────
  bool _isValidEmail(String email) => RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email);

  void _goToStep(_LoginViewMode mode) {
    _clearFeedback();
    setState(() => _mode = mode);
  }

  void _backToLogin() => _goToStep(_LoginViewMode.loginPassword);

  /// Tab đang chọn ở bước Email; chỉ đổi lời chào, không đổi luồng.
  bool _createTab = false;

  Widget _title(String text, {String? subtitle}) => Padding(
    padding: const EdgeInsets.only(bottom: PfSpace.lg),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(text, style: PfText.pageTitle.copyWith(fontSize: 34, color: context.pf.onSurface)),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: PfSpace.xs),
          Text(subtitle, style: PfText.bodyMd.copyWith(color: context.pf.onSurfaceMeta)),
        ],
      ],
    ),
  );

  Widget _field({
    required TextEditingController controller,
    required String label,
    String? hint,
    Key? key,
    FocusNode? focusNode,
    bool obscure = false,
    VoidCallback? onToggleObscure,
    TextInputType? keyboardType,
    bool autofocus = false,
    TextInputAction? action,
    ValueChanged<String>? onSubmitted,
    TextAlign textAlign = TextAlign.start,
    int? maxLength,
    TextStyle? style,
    IconData? icon,
    Widget? labelAction,
  }) {
    final c = context.pf;
    final input = TextField(
      key: key,
      controller: controller,
      focusNode: focusNode,
      autofocus: autofocus,
      obscureText: obscure,
      keyboardType: keyboardType,
      textInputAction: action,
      onSubmitted: onSubmitted,
      textAlign: textAlign,
      maxLength: maxLength,
      style: style,
      onChanged: (_) {
        if (_errorMessage != null) setState(() => _errorMessage = null);
      },
      decoration: InputDecoration(
        prefixIcon: icon == null ? null : Icon(icon, size: 20, color: c.onSurfaceMeta),
        hintText: hint,
        counterText: '',
        suffixIcon: onToggleObscure == null
            ? null
            : IconButton(
                tooltip: obscure ? 'Hiện mật khẩu' : 'Ẩn mật khẩu',
                icon: Icon(obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                onPressed: onToggleObscure,
              ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: PfSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ExcludeSemantics(
                child: Text(
                  label,
                  style: PfText.bodySm.copyWith(color: c.onSurface, fontWeight: FontWeight.w700),
                ),
              ),
              ?labelAction,
            ],
          ),
          if (labelAction == null) const SizedBox(height: PfSpace.xs),
          Semantics(label: label, child: input),
        ],
      ),
    );
  }

  Widget _primaryButton(String label, VoidCallback onPressed, {Key? key}) => PfPrimaryButton(
    key: key,
    label: label,
    expand: true,
    loading: _isLoading,
    onPressed: _isLoading ? null : onPressed,
  );

  Widget _link(String label, VoidCallback onPressed) => Center(
    child: PfLinkButton(label: label, onPressed: _isLoading ? null : onPressed),
  );

  /// Email đang dùng + nút đổi email (quay lại bước 1).
  Widget _emailChip() {
    final c = context.pf;
    return Container(
      margin: const EdgeInsets.only(bottom: PfSpace.lg),
      padding: const EdgeInsets.fromLTRB(PfSpace.md, PfSpace.xs, PfSpace.xs, PfSpace.xs),
      decoration: BoxDecoration(
        color: c.surfaceContainerLow,
        border: Border.all(color: c.pen, width: PfStroke.control),
      ),
      child: Row(
        children: [
          Icon(Icons.email_outlined, size: 18, color: c.onSurfaceMeta),
          const SizedBox(width: PfSpace.sm),
          Expanded(
            child: Text(
              _emailController.text.trim().toLowerCase(),
              overflow: TextOverflow.ellipsis,
              style: PfText.bodySm.copyWith(color: c.onSurface, fontWeight: FontWeight.w600),
            ),
          ),
          PfLinkButton(label: 'Đổi', onPressed: _isLoading ? null : () => _goToStep(_LoginViewMode.emailInput)),
        ],
      ),
    );
  }

  // ─── Bước 1: Nhập Email ──────────────────────────────────────────────────
  Future<void> _handleCheckEmail() async {
    _clearFeedback();
    final email = _emailController.text.trim().toLowerCase();
    if (!_isValidEmail(email)) {
      setState(() => _errorMessage = 'Vui lòng nhập địa chỉ Email hợp lệ.');
      return;
    }
    setState(() => _isLoading = true);
    try {
      final exists = await ref.read(authServiceProvider).checkEmail(email);
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _passwordController.clear();
        _registerPasswordController.clear();
        _confirmPasswordController.clear();
        _mode = exists ? _LoginViewMode.loginPassword : _LoginViewMode.registerNew;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = e.toString().replaceAll('ApiException: ', '');
      });
    }
  }

  Widget _buildEmailStep() {
    final c = context.pf;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_createTab)
          _title('Tạo tài khoản', subtitle: 'Nhập email để bắt đầu. Bước sau bạn đặt biệt danh và mật khẩu.')
        else
          _title('Chào mừng đến PanelForge', subtitle: 'Đọc truyện tranh gốc, mua tập nào đọc tập đó.'),
        _field(
          key: const ValueKey('auth-email'),
          controller: _emailController,
          focusNode: _emailFocusNode,
          label: 'Email',
          icon: Icons.mail_outline_rounded,
          keyboardType: TextInputType.emailAddress,
          action: TextInputAction.next,
          onSubmitted: (_) => _handleCheckEmail(),
        ),
        _primaryButton('Tiếp theo', _handleCheckEmail, key: const ValueKey('auth-email-next')),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: PfSpace.lg),
          child: Row(
            children: [
              Expanded(child: Divider(color: c.outline)),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: PfSpace.md),
                child: Text('hoặc', style: PfText.labelMd.copyWith(color: c.onSurfaceMeta)),
              ),
              Expanded(child: Divider(color: c.outline)),
            ],
          ),
        ),
        PfOutlineButton(
          key: const ValueKey('auth-google'),
          label: 'Tiếp tục với Google',
          expand: true,
          icon: Text(
            'G',
            style: PfText.titleMd.copyWith(color: c.onSurface, fontWeight: FontWeight.w800),
          ),
          onPressed: _isLoading ? null : _handleGoogleSignIn,
        ),
        const SizedBox(height: PfSpace.lg),
        _TermsLine(onOpen: (id) => context.push('/legal/$id')),
      ],
    );
  }

  // ─── Bước 2B: Nhập mật khẩu đăng nhập ────────────────────────────────────
  Widget _buildLoginPasswordStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _title('Chào mừng bạn quay lại', subtitle: 'Nhập mật khẩu cho tài khoản này.'),
        _emailChip(),
        _field(
          key: const ValueKey('auth-password'),
          controller: _passwordController,
          focusNode: _passwordFocusNode,
          label: 'Mật khẩu',
          icon: Icons.key_outlined,
          labelAction: PfLinkButton(
            label: 'Quên mật khẩu?',
            onPressed: _isLoading
                ? null
                : () {
                    _forgotEmailController.text = _emailController.text;
                    _goToStep(_LoginViewMode.forgotPassword);
                  },
          ),
          obscure: _obscurePassword,
          onToggleObscure: () => setState(() => _obscurePassword = !_obscurePassword),
          autofocus: true,
          action: TextInputAction.done,
          onSubmitted: (_) => _handleLogin(),
        ),
        _primaryButton('Đăng nhập', _handleLogin, key: const ValueKey('auth-login')),
      ],
    );
  }

  // ─── Bước 2A: Tạo tài khoản mới ──────────────────────────────────────────
  Widget _buildRegisterStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _title('Tạo tài khoản', subtitle: 'Email này chưa có tài khoản. Tạo tài khoản mới để bắt đầu đọc.'),
        _emailChip(),
        _field(
          key: const ValueKey('auth-nickname'),
          controller: _registerFullNameController,
          label: 'Biệt danh',
          hint: 'Tên hiển thị của bạn',
          autofocus: true,
          action: TextInputAction.next,
        ),
        _field(
          key: const ValueKey('auth-register-password'),
          controller: _registerPasswordController,
          label: 'Mật khẩu',
          hint: 'Ít nhất 6 ký tự',
          obscure: _obscureRegisterPassword,
          onToggleObscure: () => setState(() => _obscureRegisterPassword = !_obscureRegisterPassword),
          action: TextInputAction.next,
        ),
        _field(
          key: const ValueKey('auth-confirm-password'),
          controller: _confirmPasswordController,
          label: 'Nhập lại mật khẩu',
          obscure: _obscureConfirmPassword,
          onToggleObscure: () => setState(() => _obscureConfirmPassword = !_obscureConfirmPassword),
          action: TextInputAction.done,
          onSubmitted: (_) => _handleRegister(),
        ),
        _primaryButton('Đăng ký', _handleRegister, key: const ValueKey('auth-register')),
        const SizedBox(height: PfSpace.md),
        _link('Đã có tài khoản? Đăng nhập', () => _goToStep(_LoginViewMode.emailInput)),
        const SizedBox(height: PfSpace.sm),
        _TermsLine(onOpen: (id) => context.push('/legal/$id')),
      ],
    );
  }

  static final _codeStyle = PfText.headlineLg.copyWith(letterSpacing: 8, fontFeatures: PfText.tabular);

  // ─── 2FA TOTP ────────────────────────────────────────────────────────────
  Widget _buildTwoFactorForm() {
    final c = context.pf;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _title('Xác thực hai lớp', subtitle: 'Nhập mã 6 chữ số từ ứng dụng Authenticator của bạn.'),
        _field(
          key: const ValueKey('auth-totp'),
          controller: _totpController,
          label: 'Mã xác thực',
          hint: '000000',
          keyboardType: TextInputType.number,
          maxLength: 6,
          textAlign: TextAlign.center,
          autofocus: true,
          style: _codeStyle.copyWith(color: c.onSurface),
          onSubmitted: (_) => _handleVerify2FA(),
        ),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: _rememberDevice,
          onChanged: (val) => setState(() => _rememberDevice = val ?? true),
          title: Text('Ghi nhớ thiết bị này trong 30 ngày', style: PfText.bodySm.copyWith(color: c.onSurface)),
        ),
        const SizedBox(height: PfSpace.sm),
        _primaryButton('Xác nhận', _handleVerify2FA, key: const ValueKey('auth-2fa-confirm')),
        const SizedBox(height: PfSpace.md),
        _link('Quay lại đăng nhập', _backToLogin),
      ],
    );
  }

  // ─── Kích hoạt Email ─────────────────────────────────────────────────────
  Widget _buildVerifyEmailForm() {
    final c = context.pf;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _title('Kích hoạt tài khoản', subtitle: 'Nhập mã PIN xác thực đã gửi về email của bạn.'),
        _field(
          key: const ValueKey('auth-verify-pin'),
          controller: _verifyPinController,
          label: 'Mã PIN',
          textAlign: TextAlign.center,
          autofocus: true,
          style: _codeStyle.copyWith(color: c.onSurface, letterSpacing: 6),
          onSubmitted: (_) => _handleVerifyEmail(),
        ),
        _primaryButton('Kích hoạt tài khoản', _handleVerifyEmail, key: const ValueKey('auth-verify-confirm')),
        const SizedBox(height: PfSpace.md),
        _link('Gửi lại mã PIN', _handleResendVerification),
        _link('Quay lại đăng nhập', _backToLogin),
      ],
    );
  }

  // ─── Quên mật khẩu ───────────────────────────────────────────────────────
  Widget _buildForgotPasswordForm() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _title('Quên mật khẩu', subtitle: 'Nhập email để nhận mã OTP đặt lại mật khẩu.'),
        _field(
          key: const ValueKey('auth-forgot-email'),
          controller: _forgotEmailController,
          label: 'Email',
          icon: Icons.mail_outline_rounded,
          keyboardType: TextInputType.emailAddress,
          onSubmitted: (_) => _handleForgotPassword(),
        ),
        _primaryButton('Gửi mã xác thực', _handleForgotPassword, key: const ValueKey('auth-forgot-send')),
        const SizedBox(height: PfSpace.md),
        _link('Quay lại đăng nhập', _backToLogin),
      ],
    );
  }

  // ─── Đặt lại mật khẩu ────────────────────────────────────────────────────
  Widget _buildResetPasswordForm() {
    final c = context.pf;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _title('Đặt mật khẩu mới', subtitle: 'Nhập mã OTP trong email và mật khẩu mới.'),
        _field(
          key: const ValueKey('auth-reset-otp'),
          controller: _resetTokenController,
          label: 'Mã OTP',
          textAlign: TextAlign.center,
          style: _codeStyle.copyWith(color: c.onSurface, letterSpacing: 4),
        ),
        _field(
          key: const ValueKey('auth-reset-password'),
          controller: _newPasswordController,
          label: 'Mật khẩu mới',
          obscure: _obscureNewPassword,
          onToggleObscure: () => setState(() => _obscureNewPassword = !_obscureNewPassword),
          onSubmitted: (_) => _handleResetPassword(),
        ),
        _primaryButton('Đổi mật khẩu', _handleResetPassword, key: const ValueKey('auth-reset-confirm')),
        const SizedBox(height: PfSpace.md),
        _link('Quay lại đăng nhập', _backToLogin),
      ],
    );
  }
}

/// Thanh trên: logo; bước Email có nút đóng bên phải, các bước sau có nút quay lại bên trái.
class _AuthTopBar extends StatelessWidget {
  const _AuthTopBar({required this.closes, this.onPressed});

  final bool closes;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    return Container(
      decoration: BoxDecoration(
        color: c.surfaceContainer,
        border: Border(
          bottom: BorderSide(color: c.pen, width: PfStroke.control),
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: PfSpace.topBar,
          child: Padding(
            padding: EdgeInsets.only(left: closes ? PfSpace.screenMargin : PfSpace.xs, right: PfSpace.xs),
            child: Row(
              children: [
                if (!closes)
                  IconButton(
                    tooltip: 'Quay lại',
                    icon: Icon(Icons.arrow_back_rounded, color: c.penText),
                    onPressed: onPressed,
                  ),
                const Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: FittedBox(fit: BoxFit.scaleDown, child: PfBrandLogo()),
                  ),
                ),
                if (closes)
                  IconButton(
                    tooltip: 'Đóng',
                    icon: Icon(Icons.close_rounded, color: c.penText),
                    onPressed: onPressed,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Khẩu hiệu bên trái, tranh cô thợ rèn bên phải.
class _AuthArt extends StatelessWidget {
  const _AuthArt();

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    return Row(
      children: [
        Expanded(
          child: Text('Nền tảng đọc truyện tranh gốc', style: PfText.titleMd.copyWith(color: c.onSurface)),
        ),
        const SizedBox(width: PfSpace.md),
        Image.asset('assets/images/dang-nhap.webp', height: 96, cacheHeight: 384, excludeFromSemantics: true),
      ],
    );
  }
}

/// "Khi tiếp tục, bạn đồng ý với Điều khoản sử dụng và Chính sách bảo mật."
class _TermsLine extends StatelessWidget {
  const _TermsLine({required this.onOpen});

  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    final meta = PfText.labelMd.copyWith(color: c.onSurfaceMeta);
    Widget link(String id, String label) => GestureDetector(
      key: ValueKey('auth-legal-$id'),
      onTap: () => onOpen(id),
      child: Text(
        label,
        style: meta.copyWith(color: c.accentText, fontWeight: FontWeight.w600),
      ),
    );
    return Wrap(
      alignment: WrapAlignment.center,
      children: [
        Text('Khi tiếp tục, bạn đồng ý với ', style: meta),
        link('terms', 'Điều khoản sử dụng'),
        Text(' và ', style: meta),
        link('privacy', 'Chính sách bảo mật'),
        Text('.', style: meta),
      ],
    );
  }
}
