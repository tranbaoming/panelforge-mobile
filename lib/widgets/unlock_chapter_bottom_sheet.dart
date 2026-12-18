import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../models/api_dtos.dart';
import '../models/comic_model.dart';
import '../navigation/read_guard.dart';
import '../providers/api_providers.dart';
import '../services/api_client.dart';
import '../services/preferences_service.dart';
import '../theme/app_theme.dart';
import 'forge_ui.dart';
import 'vietqr_payment_panel.dart';
import 'wallet_topup_dialog.dart';

enum _UnlockMethod { wallet, vietQr }

/// Mở khóa chương trả phí do Producer cấu hình (`isLocked` + `priceVnd`).
///
/// - **Trừ Ví**: `POST /api/wallet/unlock-chapter` (mở khóa vĩnh viễn theo ấn bản).
/// - **VietQR trực tiếp**: `POST /api/wallet/topup` với purpose `ChapterUnlock` → đơn Pending xuất hiện ngay
///   trên màn hình Thanh toán của Producer; khi Producer xác nhận, chương được mở khóa tự động.
class UnlockChapterBottomSheet extends ConsumerStatefulWidget {
  final ChapterItem chapter;
  final SeriesItem? series;
  final VoidCallback onUnlocked;

  /// Bản ngôn ngữ mua (vi/en/ja) — mua theo từng ngôn ngữ; giá của chương đã là giá bản này.
  final String language;

  /// Có tự đẩy route `/reader/...` sau khi mở khóa không.
  /// Tắt khi mở sheet từ ngay trong `ComicReaderPage` để tránh xếp chồng hai màn Reader.
  final bool navigateToReaderOnUnlock;

  const UnlockChapterBottomSheet({
    super.key,
    required this.chapter,
    this.series,
    required this.onUnlocked,
    this.language = 'vi',
    this.navigateToReaderOnUnlock = true,
  });

  /// Guest sẽ nhận SnackBar yêu cầu đăng nhập thay vì mở màn hình thanh toán.
  static Future<void> show(
    BuildContext context, {
    required ChapterItem chapter,
    SeriesItem? series,
    required VoidCallback onUnlocked,
    String language = 'vi',
    bool navigateToReaderOnUnlock = true,
  }) {
    final container = ProviderScope.containerOf(context, listen: false);
    if (!container.read(authStateProvider).isAuthenticated) {
      showLoginRequiredSnackBar(context, 'Vui lòng đăng nhập tài khoản Độc giả để mua chương này.');
      openLoginForCurrentRoute(
        context,
        fallbackRedirect: series != null ? '/series/${series.id}' : null,
      );
      return Future.value();
    }
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => UnlockChapterBottomSheet(
        chapter: chapter,
        series: series,
        onUnlocked: onUnlocked,
        language: language,
        navigateToReaderOnUnlock: navigateToReaderOnUnlock,
      ),
    );
  }

  @override
  ConsumerState<UnlockChapterBottomSheet> createState() => _UnlockChapterBottomSheetState();
}

class _UnlockChapterBottomSheetState extends ConsumerState<UnlockChapterBottomSheet> {
  _UnlockMethod _method = _UnlockMethod.wallet;
  bool _isProcessing = false;
  bool _priceChanged = false;
  String? _errorMessage;
  TopupResponse? _vietQrOrder;
  ChapterItem? _updatedOffer;

  int get _priceVnd => (_updatedOffer ?? widget.chapter).priceVndFor(widget.language);

  @override
  void initState() {
    super.initState();
    // Lấy số dư mới nhất (có thể vừa nạp ở thiết bị khác / vừa được Producer duyệt).
    Future.microtask(() {
      if (mounted) ref.read(walletNotifierProvider.notifier).refresh();
    });
  }

  bool _handleAuthError(Object e) {
    if (e is ApiException && e.statusCode == 401) {
      final fallback = widget.series != null ? '/series/${widget.series!.id}' : null;
      Navigator.of(context).pop();
      showLoginRequiredSnackBar(context, 'Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại để thanh toán.');
      openLoginForCurrentRoute(context, fallbackRedirect: fallback);
      return true;
    }
    return false;
  }

  String _errorText(Object e) =>
      e is ApiException ? e.message : 'Không thể kết nối máy chủ thanh toán. Vui lòng thử lại.';

  Future<void> _unlockWithWallet() async {
    if (_isProcessing || _priceChanged) return;
    setState(() {
      _isProcessing = true;
      _errorMessage = null;
    });
    try {
      final response = await ref
          .read(walletNotifierProvider.notifier)
          .unlockChapter(
            widget.chapter.id,
            seriesId: widget.series?.id,
            language: widget.language,
            expectedPriceVnd: _priceVnd,
          );
      if (!mounted) return;
      _finishUnlocked(response.message ?? 'Mở khóa chương thành công!');
    } catch (e) {
      if (!mounted || _handleAuthError(e)) return;
      setState(() {
        _isProcessing = false;
        _priceChanged = e is ApiException && e.statusCode == 409 && e.data is Map && e.data['code'] == 'PRICE_CHANGED';
        _errorMessage = _errorText(e);
      });
      if (e is ApiException && e.statusCode == 400) {
        await ref.read(walletNotifierProvider.notifier).refresh(silent: true);
      }
    }
  }

  Future<void> _reloadOffer() async {
    if (_isProcessing) return;
    setState(() => _isProcessing = true);
    try {
      final offer = await ref.read(catalogServiceProvider).readChapter(widget.chapter.id, lang: widget.language);
      if (!mounted) return;
      if (offer.isFree || offer.isUnlocked) {
        _finishUnlocked('Ấn bản đã sẵn sàng để đọc.');
        return;
      }
      setState(() {
        _updatedOffer = ChapterItem.fromPublicReadDto(offer);
        _priceChanged = false;
        _errorMessage = null;
      });
    } catch (e) {
      if (mounted && !_handleAuthError(e)) setState(() => _errorMessage = _errorText(e));
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  Future<void> _createVietQrOrder() async {
    setState(() {
      _isProcessing = true;
      _errorMessage = null;
    });
    try {
      final order = await ref
          .read(monetizationServiceProvider)
          .createVietQrOrder(
            purpose: PaymentPurpose.chapterUnlock,
            chapterId: widget.chapter.id,
            seriesId: widget.series?.id,
            language: widget.language,
          );
      if (!mounted) return;
      setState(() {
        _isProcessing = false;
        _vietQrOrder = order;
      });
    } catch (e) {
      if (!mounted || _handleAuthError(e)) return;
      setState(() {
        _isProcessing = false;
        _errorMessage = _errorText(e);
      });
    }
  }

  /// Producer/Publisher đã xác nhận đơn VietQR → Backend đã tạo quyền đọc; đồng bộ lại Ví & danh sách chương.
  Future<void> _onVietQrApproved(TransactionStatusDto status) async {
    ref.read(unlockedChaptersProvider.notifier).add(widget.chapter.id, language: widget.language);
    await ref.read(walletNotifierProvider.notifier).refresh(silent: true);
    if (!mounted) return;
    _finishUnlocked('Hệ thống đã xác nhận thanh toán ${formatVnd(status.amountVnd)}. Ấn bản đã được mở khóa!');
  }

  void _finishUnlocked(String message) {
    final router = GoRouter.maybeOf(context);
    final messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).pop();
    widget.onUnlocked();
    messenger.showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.darkSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: AppColors.mint),
        ),
        content: Row(
          children: [
            const Icon(Icons.check_circle_rounded, color: AppColors.mint, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: GoogleFonts.plusJakartaSans(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.white),
              ),
            ),
          ],
        ),
      ),
    );
    final alreadyOnReader = router != null &&
        widget.series != null &&
        _isAlreadyOnReaderRoute(router, widget.series!.id, widget.chapter.id);
    if (widget.navigateToReaderOnUnlock && widget.series != null && router != null && !alreadyOnReader) {
      router.push(readerPath(widget.series!.id, widget.chapter.id, language: widget.language));
    }
  }

  static bool _isAlreadyOnReaderRoute(GoRouter router, String seriesId, String chapterId) {
    final config = router.routerDelegate.currentConfiguration;
    final lastPath = config.isNotEmpty ? config.last.matchedLocation : config.uri.path;
    if (lastPath != '/reader/$seriesId') return false;
    final currentChapterId = config.uri.queryParameters['chapterId'];
    return currentChapterId == null || currentChapterId == chapterId;
  }

  /// Giữ bước xác nhận mở khóa để độc giả quay lại sau khi nạp Ví.
  void _openTopupDialog(int missingVnd) {
    WalletTopupDialog.show(
      context,
      seriesId: widget.series?.id,
      suggestedAmountVnd: missingVnd,
      closeOnApproved: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final walletAsync = ref.watch(walletNotifierProvider);
    final wallet = walletAsync.asData?.value;
    final currentBalanceVnd = wallet?.balanceVnd;
    final hasEdition = wallet?.unlockedChapterIds.contains(
      ChapterEntitlement.editionKey(widget.chapter.id, widget.language),
    ) ?? false;
    final isBalanceLoading = currentBalanceVnd == null && walletAsync.isLoading;
    final isBalanceUnavailable = currentBalanceVnd == null && !walletAsync.isLoading;
    final hasEnoughMoney = currentBalanceVnd != null && currentBalanceVnd >= _priceVnd;
    final missingVnd = currentBalanceVnd == null ? 0 : (_priceVnd - currentBalanceVnd).clamp(0, 1 << 31);

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.darkSurface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        border: Border(top: BorderSide(color: AppColors.darkBorder, width: 1.5)),
      ),
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.92),
      padding: EdgeInsets.fromLTRB(24, 16, 24, MediaQuery.of(context).viewInsets.bottom + 28),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(color: AppColors.darkBorder, borderRadius: BorderRadius.circular(2)),
              ),
            ),
            const SizedBox(height: 20),
            _buildHeader(),
            const SizedBox(height: 16),
            if (_vietQrOrder != null)
              VietQrPaymentPanel(
                key: ValueKey(_vietQrOrder!.orderId),
                order: _vietQrOrder!,
                title: 'Quét VietQR để mở khóa chương • ${formatVnd(_vietQrOrder!.amountVnd)}',
                onApproved: _onVietQrApproved,
                onCancel: () => setState(() => _vietQrOrder = null),
              )
            else ...[
              _buildMethodSelector(),
              const SizedBox(height: 14),
              if (_method == _UnlockMethod.wallet)
                _buildWalletSummary(currentBalanceVnd, hasEnoughMoney, isLoading: isBalanceLoading)
              else
                _buildVietQrHint(),
              const SizedBox(height: 16),
              if (_errorMessage != null) _buildError(_errorMessage!),
              if (_method == _UnlockMethod.wallet && !isBalanceLoading && !isBalanceUnavailable && !hasEnoughMoney)
                _buildInsufficientBanner(missingVnd),
              _buildPrimaryAction(
                hasEnoughMoney,
                missingVnd: missingVnd,
                isBalanceLoading: isBalanceLoading,
                isBalanceUnavailable: isBalanceUnavailable,
                hasEdition: hasEdition,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.primary.withValues(alpha: 0.15),
            shape: BoxShape.circle,
            border: Border.all(color: AppColors.primary.withValues(alpha: 0.3)),
          ),
          child: const Icon(Icons.lock_rounded, color: AppColors.primary, size: 26),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (widget.series != null)
                Text(
                  widget.series!.title,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              Text(
                widget.chapter.title,
                style: GoogleFonts.newsreader(fontSize: 19, fontWeight: FontWeight.w700, color: Colors.white),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 2),
              Text(
                'Ấn bản ${contentLanguageLabel(widget.language)} • Mở khóa vĩnh viễn ${formatVnd(_priceVnd)}',
                style: GoogleFonts.plusJakartaSans(fontSize: 12, color: AppColors.darkTextSecondary),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMethodSelector() {
    Widget option(_UnlockMethod method, IconData icon, String title, String subtitle) {
      final selected = _method == method;
      return Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: _isProcessing ? null : () => setState(() => _method = method),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: selected ? AppColors.primary.withValues(alpha: 0.15) : AppColors.darkCard,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: selected ? AppColors.primary : AppColors.darkBorder, width: selected ? 1.5 : 1),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(icon, size: 16, color: selected ? AppColors.primary : Colors.white70),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        title,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: selected ? AppColors.primary : Colors.white,
                        ),
                      ),
                    ),
                    Icon(
                      selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                      size: 16,
                      color: selected ? AppColors.primary : AppColors.darkTextSecondary,
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(subtitle, style: GoogleFonts.plusJakartaSans(fontSize: 10.5, color: AppColors.darkTextSecondary)),
              ],
            ),
          ),
        ),
      );
    }

    // Trên Android (CH Play) chỉ mở khóa bằng số dư Ví (nạp Ví qua Google Play Billing), không hiện VietQR.
    final hideVietQrOnAndroid = !kIsWeb && Platform.isAndroid;
    if (hideVietQrOnAndroid) {
      return Row(
        children: [
          option(_UnlockMethod.wallet, Icons.account_balance_wallet_rounded, 'Trừ số dư Ví', 'Mở khóa tức thì'),
        ],
      );
    }

    return Row(
      children: [
        option(_UnlockMethod.wallet, Icons.account_balance_wallet_rounded, 'Trừ số dư Ví', 'Mở khóa tức thì'),
        const SizedBox(width: 10),
        option(_UnlockMethod.vietQr, Icons.qr_code_2_rounded, 'Chuyển khoản VietQR', 'Studio xác nhận'),
      ],
    );
  }

  Widget _buildWalletSummary(int? balance, bool hasEnoughMoney, {bool isLoading = false}) {
    final unavailableLabel = isLoading ? 'Đang tải...' : '—';
    Widget row(String label, String value, {Color color = Colors.white, bool bold = false}) => Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: GoogleFonts.plusJakartaSans(fontSize: 13, color: bold ? Colors.white70 : AppColors.darkTextSecondary),
        ),
        Text(
          value,
          style: GoogleFonts.plusJakartaSans(fontSize: 14, fontWeight: FontWeight.w800, color: color),
        ),
      ],
    );

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.darkCard,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.darkBorder),
      ),
      child: Column(
        children: [
          row(
            'Số dư Ví hiện tại:',
            balance == null ? unavailableLabel : formatVnd(balance),
            color: balance == null ? AppColors.darkTextSecondary : Colors.white,
          ),
          const SizedBox(height: 10),
          row(
            'Giá mở khóa:',
            '-${formatVnd(_priceVnd)}',
            color: AppColors.primary,
          ),
          const Divider(color: AppColors.darkBorder, height: 22),
          row(
            balance == null
                ? 'Số dư sau thanh toán:'
                : (hasEnoughMoney ? 'Số dư sau thanh toán:' : 'Cần nạp thêm:'),
            // Ví không thể âm: khi thiếu tiền hiện số tiền còn thiếu thay vì "-10.000đ".
            balance == null ? unavailableLabel : formatVnd((balance - _priceVnd).abs()),
            color: balance == null
                ? AppColors.darkTextSecondary
                : (hasEnoughMoney ? AppColors.mint : AppColors.rose),
            bold: true,
          ),
        ],
      ),
    );
  }

  Widget _buildVietQrHint() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.darkCard,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.darkBorder),
      ),
      child: Text(
        'Hệ thống tạo mã VietQR ${formatVnd(_priceVnd)} chuyển thẳng vào tài khoản của Studio. '
        'Chương được mở khóa ngay khi Studio xác nhận đã nhận tiền.',
        style: GoogleFonts.plusJakartaSans(fontSize: 12.5, color: Colors.white70, height: 1.4),
      ),
    );
  }

  Widget _buildError(String message) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: AppColors.rose.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.rose.withValues(alpha: 0.4)),
        ),
        child: Row(
          children: [
            const Icon(Icons.error_outline_rounded, color: AppColors.rose, size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(message, style: GoogleFonts.plusJakartaSans(fontSize: 12, color: Colors.white)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInsufficientBanner(int missingVnd) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: AppColors.rose.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.rose.withValues(alpha: 0.3)),
        ),
        child: Row(
          children: [
            const Icon(Icons.warning_amber_rounded, color: AppColors.rose, size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Số dư Ví không đủ (thiếu ${formatVnd(missingVnd)}). Nạp thêm hoặc chọn chuyển khoản VietQR.',
                style: GoogleFonts.plusJakartaSans(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColors.rose),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPrimaryAction(
    bool hasEnoughMoney, {
    int missingVnd = 0,
    bool isBalanceLoading = false,
    bool isBalanceUnavailable = false,
    bool hasEdition = false,
  }) {
    final style = ElevatedButton.styleFrom(
      backgroundColor: AppColors.primary,
      foregroundColor: Colors.white,
      padding: const EdgeInsets.symmetric(vertical: 14),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    );
    final labelStyle = GoogleFonts.plusJakartaSans(fontSize: 15, fontWeight: FontWeight.w700);
    const spinner = SizedBox(
      width: 20,
      height: 20,
      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
    );

    if (hasEdition) {
      return ElevatedButton(
        onPressed: _isProcessing ? null : () => _finishUnlocked('Ấn bản đã sẵn sàng để đọc.'),
        style: style,
        child: const Text('Đọc ngay'),
      );
    }
    if (_priceChanged) {
      return ElevatedButton(
        onPressed: _isProcessing ? null : _reloadOffer,
        style: style,
        child: _isProcessing ? spinner : const Text('Tải lại giá ấn bản'),
      );
    }
    if (_method == _UnlockMethod.vietQr) {
      return ElevatedButton.icon(
        onPressed: _isProcessing ? null : _createVietQrOrder,
        icon: _isProcessing ? spinner : const Icon(Icons.qr_code_rounded, size: 18),
        label: Text('Tạo mã VietQR ${formatVnd(_priceVnd)}', style: labelStyle),
        style: style,
      );
    }
    if (isBalanceLoading) {
      return ElevatedButton.icon(
        onPressed: null,
        icon: spinner,
        label: Text('Đang tải số dư...', style: labelStyle),
        style: style,
      );
    }
    if (isBalanceUnavailable) {
      return ElevatedButton.icon(
        onPressed: () => ref.read(walletNotifierProvider.notifier).refresh(),
        icon: const Icon(Icons.refresh_rounded, size: 18),
        label: Text('Thử tải lại số dư', style: labelStyle),
        style: style,
      );
    }
    if (!hasEnoughMoney) {
      return ElevatedButton.icon(
        key: const ValueKey('unlock-topup-button'),
        onPressed: () => _openTopupDialog(missingVnd),
        icon: const Icon(Icons.add_circle_outline_rounded, size: 18),
        label: Text('Nạp thêm ${formatVnd(missingVnd)} vào Ví', style: labelStyle),
        style: style,
      );
    }
    return ElevatedButton(
      onPressed: _isProcessing ? null : _unlockWithWallet,
      style: style,
      child: _isProcessing
          ? spinner
          : Text('Thanh toán ${formatVnd(_priceVnd)} & Đọc ngay', style: labelStyle),
    );
  }
}

/// Lựa chọn khi chạm một chương trả phí chưa mua trong danh sách chương.
enum ChapterPurchaseChoice { useWallet, preview }

/// Sheet chọn cách đọc chương trả phí chưa mua: thẻ "Số dư hiện tại" ở trên cùng,
/// sheet dưới có ảnh chương, tên, giá và các lựa chọn "Dùng Ví để đọc" / "Đọc thử trang xem trước" / "Hủy".
///
/// "Dùng Ví để đọc" mở [UnlockChapterBottomSheet] (Ví / VietQR); "Đọc thử" mở Reader với trang xem trước
/// (các trang còn lại làm mờ, có nút mở khóa cả chương).
class ChapterPurchaseOptionsSheet extends ConsumerWidget {
  final ChapterItem chapter;
  final SeriesItem series;
  final String language;

  const ChapterPurchaseOptionsSheet({
    super.key,
    required this.chapter,
    required this.series,
    this.language = 'vi',
  });

  static Future<ChapterPurchaseChoice?> show(
    BuildContext context, {
    required ChapterItem chapter,
    required SeriesItem series,
    String language = 'vi',
  }) {
    return showModalBottomSheet<ChapterPurchaseChoice>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.6),
      builder: (_) => ChapterPurchaseOptionsSheet(chapter: chapter, series: series, language: language),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final wallet = ref.watch(walletNotifierProvider).asData?.value;
    final balance = wallet?.balanceVnd ?? PreferencesService.getLocalBalanceVnd();
    final subtitle = chapterSubtitle(chapter.title);
    final hasTitle = subtitle.isNotEmpty;
    final price = chapter.priceVndFor(language);

    Widget action(String label, VoidCallback onTap, {Color? color}) => InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
        child: Align(
          alignment: Alignment.centerRight,
          child: Text(
            label,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: color ?? ForgeColors.text,
            ),
          ),
        ),
      ),
    );

    return Column(
      children: [
        // Thẻ số dư nổi phía trên.
        Container(
          margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
          decoration: BoxDecoration(color: ForgeColors.surface, borderRadius: BorderRadius.circular(14)),
          child: Column(
            children: [
              Text(
                'Số dư hiện tại',
                style: GoogleFonts.plusJakartaSans(fontSize: 16, fontWeight: FontWeight.w600, color: ForgeColors.text),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const CircleAvatar(
                    radius: 14,
                    backgroundColor: ForgeColors.accent,
                    child: Icon(Icons.account_balance_wallet_rounded, size: 15, color: Colors.white),
                  ),
                  const SizedBox(width: 8),
                  if (balance == null)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2, color: ForgeColors.accent),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Đang tải...',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: ForgeColors.textSoft,
                          ),
                        ),
                      ],
                    )
                  else
                    Text(
                      formatVnd(balance),
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: ForgeColors.text,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => Navigator.of(context).pop()),
        ),
        Container(
          margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          decoration: BoxDecoration(color: ForgeColors.surface, borderRadius: BorderRadius.circular(18)),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ChapterThumbnail(series: series, number: chapter.numberLabel, width: 136, height: 96),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Chương ${chapter.numberLabel} (${language.toUpperCase()})',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                              color: ForgeColors.text,
                            ),
                          ),
                          if (hasTitle)
                            Text(
                              subtitle,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.plusJakartaSans(fontSize: 14.5, color: ForgeColors.textSoft),
                            ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              const Icon(Icons.lock_rounded, size: 18, color: ForgeColors.accent),
                              const SizedBox(width: 6),
                              Text(
                                formatVnd(price),
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                  color: ForgeColors.text,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              action(
                'Dùng Ví để đọc',
                () => Navigator.of(context).pop(ChapterPurchaseChoice.useWallet),
                color: ForgeColors.accent,
              ),
              action('Đọc thử trang xem trước', () => Navigator.of(context).pop(ChapterPurchaseChoice.preview)),
              action('Hủy', () => Navigator.of(context).pop()),
              const SizedBox(height: 6),
            ],
          ),
        ),
      ],
    );
  }
}
