import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/theme/web_reader_colors.dart';
import '../../models/api_dtos.dart';
import '../../providers/api_providers.dart';
import '../../services/api_client.dart';
import '../../theme/app_theme.dart';
import '../../widgets/wallet_topup_dialog.dart';

/// Ví độc giả theo bố cục mockup. Form nạp dùng cùng luồng với hộp thoại mở khóa.
class ShopPage extends ConsumerWidget {
  const ShopPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Theme(
      data: AppTheme.lightTheme,
      child: Builder(
        builder: (context) => Scaffold(
          backgroundColor: WebStudioColors.paper.background,
          body: Column(
            children: [
              ColoredBox(
                color: WebCatalogColors.header,
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(18, 12, 18, 15),
                    child: SizedBox(
                      width: double.infinity,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'Ví PanelForge',
                          style: GoogleFonts.newsreader(
                            color: WebCatalogColors.onNight,
                            fontSize: 32,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 640),
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                      children: [
                        const _BalanceCard(),
                        const SizedBox(height: 20),
                        Text(
                          'Nạp tiền vào Ví',
                          style: GoogleFonts.newsreader(
                            color: WebStudioColors.paper.ink,
                            fontSize: 26,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 12),
                        const WalletTopupDialog(embedded: true),
                        const SizedBox(height: 20),
                        _ShopLinks(
                          onHistory: () =>
                              WalletTopupDialog.show(context, initialTab: 1),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BalanceCard extends ConsumerWidget {
  const _BalanceCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const palette = WebStudioColors.paper;
    final authed = ref.watch(authStateProvider).isAuthenticated;
    final walletState = authed ? ref.watch(walletNotifierProvider) : null;
    final wallet = walletState?.asData?.value;
    final error = walletState?.error;
    final sessionExpired = error is ApiException && error.statusCode == 401;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xFFF7E6D2),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Số dư hiện tại',
                    style: TextStyle(
                      color: palette.ink,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  if (!authed || sessionExpired) ...[
                    Text(
                      authed
                          ? 'Phiên đăng nhập đã hết hạn.'
                          : 'Đăng nhập để xem số dư Ví và nạp tiền.',
                      style: TextStyle(color: palette.muted),
                    ),
                    TextButton(
                      onPressed: () => context.push<bool>('/login'),
                      child: const Text('Đăng nhập'),
                    ),
                  ] else if (error != null) ...[
                    Text(
                      'Không tải được số dư Ví.',
                      style: TextStyle(color: palette.muted),
                    ),
                    TextButton(
                      onPressed: () =>
                          ref.read(walletNotifierProvider.notifier).refresh(),
                      child: const Text('Thử lại'),
                    ),
                  ] else if (wallet == null)
                    SizedBox.square(
                      dimension: 24,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: palette.action,
                      ),
                    )
                  else
                    Text(
                      formatVnd(
                        wallet.balanceVnd,
                      ).replaceFirst(RegExp(r'đ$'), ' ₫'),
                      style: GoogleFonts.newsreader(
                        color: palette.ink,
                        fontSize: 38,
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                ],
              ),
            ),
            Icon(
              Icons.account_balance_wallet_outlined,
              color: palette.action.withValues(alpha: 0.45),
              size: 44,
            ),
          ],
        ),
      ),
    );
  }
}

/// Liên kết cuối trang: Lịch sử giao dịch / Điều khoản thanh toán.
class _ShopLinks extends StatelessWidget {
  final VoidCallback onHistory;
  const _ShopLinks({required this.onHistory});

  @override
  Widget build(BuildContext context) {
    final palette = WebStudioColors.of(context);
    Widget link(String text, VoidCallback onTap) => InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        child: Row(
          children: [
            Expanded(
              child: Text(
                text,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: palette.ink,
                ),
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: palette.muted),
          ],
        ),
      ),
    );
    return Material(
      color: palette.panel,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: palette.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          link('Lịch sử giao dịch', onHistory),
          Divider(height: 1, color: palette.border),
          link('Điều khoản thanh toán', () => _showTerms(context)),
        ],
      ),
    );
  }

  static void _showTerms(BuildContext context) {
    final palette = WebStudioColors.of(context);
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: palette.panel,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Điều khoản thanh toán',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: palette.ink,
              ),
            ),
            const SizedBox(height: 12),
            for (final line in const [
              'Giao dịch nạp Ví trên Android được xử lý an toàn qua Google Play Billing và cộng số dư tự động sau khi máy chủ xác thực.',
              'Số dư Ví dùng để mở khóa vĩnh viễn từng ấn bản ngôn ngữ trả phí (mua ngôn ngữ nào đọc ngôn ngữ đó).',
              'Giá ấn bản do Publisher quy định trên web; máy chủ luôn tính lại giá khi thanh toán.',
            ])
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  '• $line',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 14,
                    color: palette.muted,
                    height: 1.45,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
