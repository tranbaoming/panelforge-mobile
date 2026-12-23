import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../design/pf_ui.dart';
import '../../models/api_dtos.dart';
import '../../providers/api_providers.dart';
import '../../providers/library_sync_provider.dart';
import '../../services/app_info.dart';
import '../../services/monetization_service.dart' show purchasedEpisodesProvider;
import '../../services/preferences_service.dart';
import '../../widgets/logout_dialog.dart';
import '../../widgets/reader_profile_sheet.dart';
import '../../widgets/two_factor_dialogs.dart';

/// Ngôn ngữ giao diện duy nhất ứng dụng đang có.
const appLanguageLabel = 'Tiếng Việt';

/// Che phần giữa email: `docgia@gmail.com` → `doc***@gmail.com`.
String maskEmail(String email) {
  final at = email.indexOf('@');
  if (at <= 0) return email;
  final name = email.substring(0, at);
  final keep = name.length <= 3 ? 1 : 3;
  return '${name.substring(0, keep)}***${email.substring(at)}';
}

/// Chữ cái đầu cho avatar: "Độc giả" → "ĐG".
String initialsOf(String name) {
  final words = name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  if (words.isEmpty) return '?';
  final first = words.first.characters.first;
  final last = words.length > 1 ? words.last.characters.first : '';
  return (first + last).toUpperCase();
}

String themeModeLabel(ThemeMode mode) => switch (mode) {
  ThemeMode.light => 'Sáng',
  ThemeMode.dark => 'Tối',
  ThemeMode.system => 'Theo hệ thống',
};

/// M13 "Hồ sơ" (tab): thẻ hồ sơ / lời mời đăng nhập, Tài khoản, Đọc truyện, Ứng dụng & Khác.
class ProfilePage extends ConsumerStatefulWidget {
  const ProfilePage({super.key});

  @override
  ConsumerState<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends ConsumerState<ProfilePage> {
  bool _keepScreenOn = PreferencesService.getKeepScreenOn();
  bool _nightMode = PreferencesService.getDefaultNightMode();
  bool _wifiOnly = PreferencesService.getDownloadWifiOnly();
  bool _autoDownload = PreferencesService.getAutoDownloadFollowed();
  String _language = PreferencesService.getContentLanguage();

  Future<T?> _choose<T>(String title, List<(T, String)> options, T current) => showPfSheet<T>(
    context,
    title: title,
    builder: (sheetContext) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (value, label) in options)
          PfSettingsRow(
            key: ValueKey('choice-$label'),
            title: label,
            showChevron: false,
            trailing: value == current ? const Icon(Icons.check_rounded, color: PfColors.accent) : null,
            onTap: () => Navigator.of(sheetContext).pop(value),
          ),
      ],
    ),
  );

  Future<void> _pickLanguage() async {
    final picked = await _choose('Ngôn ngữ đọc mặc định', [
      for (final code in kContentLanguages) (code, '${code.toUpperCase()} · ${contentLanguageLabel(code)}'),
    ], _language);
    if (picked == null) return;
    await PreferencesService.setContentLanguage(picked);
    setState(() => _language = picked);
  }

  Future<void> _pickTheme() async {
    final picked = await _choose('Giao diện', [
      for (final m in [ThemeMode.light, ThemeMode.dark, ThemeMode.system]) (m, themeModeLabel(m)),
    ], ref.read(appThemeModeProvider));
    if (picked != null) await ref.read(appThemeModeProvider.notifier).setMode(picked);
  }

  Future<void> _showAppLanguage() => showPfSheet<void>(
    context,
    title: 'Ngôn ngữ giao diện',
    builder: (sheetContext) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PfSettingsRow(
          title: appLanguageLabel,
          showChevron: false,
          trailing: const Icon(Icons.check_rounded, color: PfColors.accent),
          onTap: () => Navigator.of(sheetContext).pop(),
        ),
        Text(
          'Ứng dụng hiện chỉ có giao diện Tiếng Việt. Ngôn ngữ của truyện chọn ở "Ngôn ngữ đọc mặc định".',
          style: PfText.labelMd.copyWith(color: sheetContext.pf.onSurfaceMeta),
        ),
      ],
    ),
  );

  Future<void> _showLegal() => showPfSheet<void>(
    context,
    title: 'Điều khoản & Bảo mật',
    builder: (sheetContext) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (id, label) in const [
          ('terms', 'Điều khoản sử dụng'),
          ('privacy', 'Chính sách bảo mật'),
          ('copyright', 'Bản quyền'),
          ('faq', 'Câu hỏi thường gặp'),
        ])
          PfSettingsRow(
            key: ValueKey('legal-$id'),
            title: label,
            onTap: () {
              Navigator.of(sheetContext).pop();
              context.push('/legal/$id');
            },
          ),
      ],
    ),
  );

  void _twoFactor(bool enabled) =>
      enabled ? showDisableTwoFactorDialog(context, ref) : showTwoFactorSetupSheet(context, ref);

  Widget _heading(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(PfSpace.xs, PfSpace.lg, PfSpace.xs, PfSpace.sm),
    child: Text(
      text,
      style: PfText.labelMd.copyWith(color: context.pf.onSurfaceMeta, fontWeight: FontWeight.w600),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    final auth = ref.watch(authStateProvider);
    final user = auth.isAuthenticated ? auth.user : null;
    final themeMode = ref.watch(appThemeModeProvider);
    ref.watch(librarySyncProvider.select((s) => s.version));

    return Scaffold(
      backgroundColor: c.surface,
      appBar: const PfRootTopBar(title: 'Hồ sơ'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(PfSpace.screenMargin, PfSpace.md, PfSpace.screenMargin, PfSpace.xl),
        children: [
          if (user != null) _ProfileCard(name: user.fullName, email: user.email) else const _SignInCard(),
          if (user != null) ...[
            _heading('Tài khoản'),
            PfDividedCard(
              children: [
                PfSettingsRow(
                  key: const ValueKey('profile-info'),
                  title: 'Thông tin cá nhân',
                  onTap: () => ReaderProfileSheet.show(context),
                ),
                PfSettingsRow(
                  key: const ValueKey('profile-password'),
                  title: 'Mật khẩu',
                  onTap: () => showChangePasswordDialog(context, ref),
                ),
                PfSettingsRow(
                  key: const ValueKey('2fa-action-button'),
                  title: 'Bảo mật hai lớp (2FA)',
                  value: user.twoFactorEnabled ? 'Đang bật' : 'Chưa bật',
                  showChevron: true,
                  onTap: () => _twoFactor(user.twoFactorEnabled),
                ),
                PfSettingsRow(
                  key: const ValueKey('profile-devices'),
                  title: 'Thiết bị đăng nhập',
                  onTap: () => context.push('/settings/devices'),
                ),
              ],
            ),
          ],
          _heading('Đọc truyện'),
          PfDividedCard(
            children: [
              PfSettingsRow(
                key: const ValueKey('pref-language'),
                title: 'Ngôn ngữ đọc mặc định',
                value: '${_language.toUpperCase()} ›',
                showChevron: false,
                onTap: _pickLanguage,
              ),
              const PfSettingsRow(
                key: ValueKey('pref-reading-mode'),
                title: 'Chế độ đọc mặc định',
                subtitle: 'Trình đọc hiện chỉ có chế độ cuộn dọc',
                value: 'Cuộn dọc',
                showChevron: false,
              ),
              PfSettingsRow.toggle(
                key: const ValueKey('pref-keep-awake'),
                title: 'Giữ màn hình sáng',
                value: _keepScreenOn,
                onChanged: (v) async {
                  await PreferencesService.setKeepScreenOn(v);
                  setState(() => _keepScreenOn = v);
                },
              ),
              PfSettingsRow.toggle(
                key: const ValueKey('pref-night'),
                title: 'Chế độ đọc ban đêm',
                subtitle: 'Mặc định cho truyện chưa chỉnh riêng',
                value: _nightMode,
                onChanged: (v) async {
                  await PreferencesService.setDefaultNightMode(v);
                  setState(() => _nightMode = v);
                },
              ),
              PfSettingsRow.toggle(
                key: const ValueKey('pref-wifi-only'),
                title: 'Tải về chỉ khi có Wi-Fi',
                value: _wifiOnly,
                onChanged: (v) async {
                  await PreferencesService.setDownloadWifiOnly(v);
                  setState(() => _wifiOnly = v);
                },
              ),
              PfSettingsRow.toggle(
                key: const ValueKey('pref-auto-download'),
                title: 'Tự tải tập mới của truyện theo dõi',
                subtitle: 'Qua Wi-Fi, với tập bạn đã được đọc',
                value: _autoDownload,
                onChanged: (v) async {
                  await PreferencesService.setAutoDownloadFollowed(v);
                  setState(() => _autoDownload = v);
                },
              ),
            ],
          ),
          _heading('Ứng dụng & Khác'),
          PfDividedCard(
            children: [
              PfSettingsRow(
                key: const ValueKey('app-language'),
                title: 'Ngôn ngữ giao diện',
                value: '$appLanguageLabel ›',
                showChevron: false,
                onTap: _showAppLanguage,
              ),
              PfSettingsRow(
                key: const ValueKey('app-theme'),
                title: 'Giao diện',
                value: '${themeModeLabel(themeMode)} ›',
                showChevron: false,
                onTap: _pickTheme,
              ),
              PfSettingsRow(
                key: const ValueKey('app-notifications'),
                title: 'Thông báo',
                onTap: () => context.push('/notifications/settings'),
              ),
              PfSettingsRow(key: const ValueKey('app-legal'), title: 'Điều khoản & Bảo mật', onTap: _showLegal),
              PfSettingsRow(
                key: const ValueKey('app-more'),
                title: 'Cài đặt khác',
                subtitle: 'Truyện đã tải, bộ nhớ đệm, đồng bộ, trợ giúp',
                onTap: () => context.push('/settings'),
              ),
              const PfSettingsRow(title: 'Phiên bản', value: AppInfo.version, showChevron: false),
            ],
          ),
          if (user != null) ...[
            const SizedBox(height: PfSpace.lg),
            PfDividedCard(
              children: [
                PfSettingsRow(
                  key: const ValueKey('profile-logout'),
                  title: 'Đăng xuất',
                  destructive: true,
                  showChevron: false,
                  onTap: () => showLogoutConfirmDialog(context, ref),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Thẻ charcoal: avatar chữ cái, tên, email che, Sửa hồ sơ, số dư · tập đã mua · đang theo dõi.
class _ProfileCard extends ConsumerWidget {
  const _ProfileCard({required this.name, required this.email});

  final String name;
  final String email;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.pf;
    final balance = ref.watch(walletNotifierProvider).asData?.value.balanceVnd;
    final purchases = ref.watch(purchasedEpisodesProvider).asData?.value.length;
    final follows = PreferencesService.getFollows().length;
    final stats = [
      if (balance != null) 'Số dư ${PfFormat.vnd(balance)}',
      if (purchases != null) '$purchases tập đã mua',
      '$follows đang theo dõi',
    ].join(' · ');
    return Container(
      key: const ValueKey('profile-card'),
      padding: const EdgeInsets.all(PfSpace.lg),
      decoration: BoxDecoration(color: c.stageStart, borderRadius: BorderRadius.circular(PfRadius.card)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 28,
                backgroundColor: PfColors.accent,
                child: Text(
                  initialsOf(name),
                  style: PfText.titleMd.copyWith(color: Colors.white, fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(width: PfSpace.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: PfText.titleMd.copyWith(color: PfColors.onStage),
                    ),
                    Text(maskEmail(email), style: PfText.labelMd.copyWith(color: PfColors.onStageMeta)),
                  ],
                ),
              ),
              PfLinkButton(
                key: const ValueKey('profile-edit'),
                label: 'Sửa hồ sơ',
                foreground: PfColors.onStage,
                onPressed: () => ReaderProfileSheet.show(context),
              ),
            ],
          ),
          const SizedBox(height: PfSpace.md),
          Text(
            stats,
            key: const ValueKey('profile-stats'),
            style: PfText.labelMd.copyWith(color: PfColors.onStageMeta, fontFeatures: PfText.tabular),
          ),
        ],
      ),
    );
  }
}

class _SignInCard extends StatelessWidget {
  const _SignInCard();

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    return Container(
      key: const ValueKey('profile-sign-in'),
      padding: const EdgeInsets.all(PfSpace.lg),
      decoration: BoxDecoration(color: c.stageStart, borderRadius: BorderRadius.circular(PfRadius.card)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Đăng nhập PanelForge', style: PfText.titleMd.copyWith(color: PfColors.onStage)),
          const SizedBox(height: PfSpace.xs),
          Text(
            'Đồng bộ thư viện giữa các máy, nạp Ví và đọc các tập đã mua.',
            style: PfText.bodySm.copyWith(color: PfColors.onStageMeta),
          ),
          const SizedBox(height: PfSpace.md),
          PfPrimaryButton(label: 'Đăng nhập / Đăng ký', expand: true, onPressed: () => context.push('/login')),
        ],
      ),
    );
  }
}
