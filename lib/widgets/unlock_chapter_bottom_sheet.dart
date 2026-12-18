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
import '../design/pf_ui.dart';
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
      openLoginForCurrentRoute(context, fallbackRedirect: series != null ? '/series/${series.id}' : null);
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
        _vietQrOrder = order.stampedAt(DateTime.now());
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
    final alreadyOnReader =
        router != null &&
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
    WalletTopupDialog.show(context, seriesId: widget.series?.id, suggestedAmountVnd: missingVnd, closeOnApproved: true);
  }

  @override
  Widget build(BuildContext context) {
    final walletAsync = ref.watch(walletNotifierProvider);
    final wallet = walletAsync.asData?.value;
    final currentBalanceVnd = wallet?.balanceVnd;
    final hasEdition =
        wallet?.unlockedChapterIds.contains(ChapterEntitlement.editionKey(widget.chapter.id, widget.language)) ?? false;
    final isBalanceLoading = currentBalanceVnd == null && walletAsync.isLoading;
    final isBalanceUnavailable = currentBalanceVnd == null && !walletAsync.isLoading;
    final hasEnoughMoney = currentBalanceVnd != null && currentBalanceVnd >= _priceVnd;
    final missingVnd = currentBalanceVnd == null ? 0 : (_priceVnd - currentBalanceVnd).clamp(0, 1 << 31);

    // M6: sheet luôn nền sáng (kể cả khi mở trên trình đọc tối).
    return Theme(
      data: Theme.of(context).brightness == Brightness.dark ? PfTheme.dark : PfTheme.light,
      child: Builder(
        builder: (context) {
          final c = context.pf;
          return Container(
            key: const ValueKey('unlock-sheet'),
            decoration: BoxDecoration(
              color: c.surfaceContainer,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(PfRadius.sheet)),
            ),
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.92),
            padding: EdgeInsets.fromLTRB(
              PfSpace.lg,
              PfSpace.sm,
              PfSpace.lg,
              MediaQuery.viewInsetsOf(context).bottom + MediaQuery.paddingOf(context).bottom + PfSpace.xl,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(color: c.outlineStrong, borderRadius: PfRadius.pill),
                    ),
                  ),
                  const SizedBox(height: PfSpace.lg),
                  _buildHeader(c),
                  const SizedBox(height: PfSpace.lg),
                  if (_vietQrOrder != null)
                    VietQrPaymentPanel(
                      key: ValueKey(_vietQrOrder!.orderId),
                      order: _vietQrOrder!,
                      title: 'Quét VietQR để mở khóa tập • ${formatVnd(_vietQrOrder!.amountVnd)}',
                      onApproved: _onVietQrApproved,
                      onCancel: () => setState(() => _vietQrOrder = null),
                    )
                  else ...[
                    _buildEditionBox(c),
                    const SizedBox(height: PfSpace.md),
                    if (_method == _UnlockMethod.wallet)
                      _buildWalletStrip(c, currentBalanceVnd, isLoading: isBalanceLoading)
                    else
                      _buildVietQrHint(c),
                    const SizedBox(height: PfSpace.lg),
                    if (_errorMessage != null) _buildError(_errorMessage!),
                    if (_method == _UnlockMethod.wallet &&
                        !isBalanceLoading &&
                        !isBalanceUnavailable &&
                        !hasEnoughMoney &&
                        !hasEdition)
                      _buildInsufficientBanner(missingVnd),
                    _buildPrimaryAction(
                      hasEnoughMoney,
                      missingVnd: missingVnd,
                      isBalanceLoading: isBalanceLoading,
                      isBalanceUnavailable: isBalanceUnavailable,
                      hasEdition: hasEdition,
                    ),
                    const SizedBox(height: PfSpace.md),
                    Text(
                      'Số tiền chỉ bị trừ khi bạn bấm thanh toán. Đổi giá sau này không ảnh hưởng tập bạn đã mua.',
                      textAlign: TextAlign.center,
                      style: PfText.labelMd.copyWith(color: c.onSurfaceMeta),
                    ),
                    if (_showVietQrOption)
                      PfLinkButton(
                        key: const ValueKey('unlock-method-switch'),
                        label: _method == _UnlockMethod.wallet ? 'Chuyển khoản VietQR' : 'Trừ số dư Ví',
                        onPressed: _isProcessing
                            ? null
                            : () => setState(
                                () => _method = _method == _UnlockMethod.wallet
                                    ? _UnlockMethod.vietQr
                                    : _UnlockMethod.wallet,
                              ),
                      ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  /// Trên Android (CH Play) chỉ mở khóa bằng số dư Ví (nạp Ví qua Google Play Billing), không hiện VietQR.
  bool get _showVietQrOption => kIsWeb || !Platform.isAndroid;

  int get _pageCount => widget.chapter.pages.isNotEmpty ? widget.chapter.pages.length : widget.chapter.pageCount;
  int get _freePages => widget.chapter.pages.where((p) => !p.isPaywalled).length;

  Widget _buildHeader(PfColors c) {
    final series = widget.series;
    final meta = [
      ?series?.title,
      if (_pageCount > 0) '$_pageCount trang',
      if (_freePages > 0) 'Bạn đã xem hết $_freePages trang miễn phí',
    ].join(' · ');
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (series != null) ...[
          PfCover(title: series.title, imageUrl: series.coverUrl, width: 64, shadow: false),
          const SizedBox(width: PfSpace.md),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: PfSpace.sm, vertical: 2),
                decoration: BoxDecoration(color: c.surfaceContainerLow, borderRadius: PfRadius.pill),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.lock_rounded, size: 12, color: c.onSurfaceMeta),
                    const SizedBox(width: 4),
                    Text('Tập trả phí', style: PfText.labelSm.copyWith(color: c.onSurfaceMeta)),
                  ],
                ),
              ),
              const SizedBox(height: PfSpace.xs),
              Semantics(
                header: true,
                child: Text(
                  'Mở khóa ${PfFormat.episode(widget.chapter.chapterNumber).toLowerCase()}',
                  style: PfText.displayMd.copyWith(color: c.onSurface, height: 1.15),
                ),
              ),
              if (meta.isNotEmpty) ...[
                const SizedBox(height: PfSpace.xs),
                Text(meta, style: PfText.bodySm.copyWith(color: c.onSurfaceMeta)),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildEditionBox(PfColors c) {
    return Container(
      key: const ValueKey('unlock-edition'),
      padding: const EdgeInsets.all(PfSpace.md),
      decoration: BoxDecoration(
        color: c.primaryContainer,
        borderRadius: PfRadius.tileAll,
        border: Border.all(color: c.primary, width: 2),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${PfFormat.episode(widget.chapter.chapterNumber)} · ấn bản ${contentLanguageLabel(widget.language)}',
                  style: PfText.bodySm.copyWith(color: c.onSurface, fontWeight: FontWeight.w600),
                ),
                Text('Mở khóa vĩnh viễn cho tài khoản này', style: PfText.labelMd.copyWith(color: c.onSurfaceMeta)),
              ],
            ),
          ),
          const SizedBox(width: PfSpace.sm),
          Text(
            formatVnd(_priceVnd),
            style: PfText.headlineLg.copyWith(color: c.onSurface, fontFeatures: PfText.tabular),
          ),
        ],
      ),
    );
  }

  Widget _buildWalletStrip(PfColors c, int? balance, {bool isLoading = false}) {
    final after = balance == null ? null : balance - _priceVnd;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: PfSpace.md, vertical: PfSpace.sm),
      decoration: BoxDecoration(color: c.surfaceContainerLow, borderRadius: PfRadius.tileAll),
      child: Column(
        children: [
          Row(
            children: [
              Text('Số dư Ví', style: PfText.labelMd.copyWith(color: c.onSurfaceMeta)),
              const Spacer(),
              Text(
                balance == null ? (isLoading ? 'Đang tải...' : '—') : formatVnd(balance),
                key: const ValueKey('unlock-balance'),
                style: PfText.bodySm.copyWith(color: c.onSurface, fontFeatures: PfText.tabular),
              ),
            ],
          ),
          if (after != null && after >= 0)
            Row(
              children: [
                Text('Sau thanh toán', style: PfText.labelMd.copyWith(color: c.onSurfaceMeta)),
                const Spacer(),
                Text(
                  formatVnd(after),
                  key: const ValueKey('unlock-balance-after'),
                  style: PfText.labelMd.copyWith(color: c.onSurfaceMeta, fontFeatures: PfText.tabular),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildVietQrHint(PfColors c) {
    return Container(
      padding: const EdgeInsets.all(PfSpace.md),
      decoration: BoxDecoration(color: c.surfaceContainerLow, borderRadius: PfRadius.tileAll),
      child: Text(
        'Hệ thống tạo mã VietQR ${formatVnd(_priceVnd)} chuyển thẳng vào tài khoản của Studio. '
        'Tập được mở khóa ngay khi Studio xác nhận đã nhận tiền.',
        style: PfText.bodySm.copyWith(color: c.onSurface),
      ),
    );
  }

  Widget _buildError(String message) => Padding(
    padding: const EdgeInsets.only(bottom: PfSpace.md),
    child: PfStatusStrip(
      key: const ValueKey('unlock-error'),
      message: message,
      tone: PfTone.error,
      icon: Icons.error_outline_rounded,
    ),
  );

  Widget _buildInsufficientBanner(int missingVnd) => Padding(
    padding: const EdgeInsets.only(bottom: PfSpace.md),
    child: PfStatusStrip(
      message: 'Số dư Ví chưa đủ, còn thiếu ${formatVnd(missingVnd)}.',
      tone: PfTone.warning,
      icon: Icons.warning_amber_rounded,
    ),
  );

  Widget _buildPrimaryAction(
    bool hasEnoughMoney, {
    int missingVnd = 0,
    bool isBalanceLoading = false,
    bool isBalanceUnavailable = false,
    bool hasEdition = false,
  }) {
    PfPrimaryButton button(String label, VoidCallback? onPressed, {Key? key, bool loading = false}) =>
        PfPrimaryButton(key: key, label: label, expand: true, loading: loading, onPressed: onPressed);

    if (hasEdition) {
      return button('Đọc ngay', _isProcessing ? null : () => _finishUnlocked('Ấn bản đã sẵn sàng để đọc.'));
    }
    if (_priceChanged) {
      return button('Tải lại giá ấn bản', _isProcessing ? null : _reloadOffer, loading: _isProcessing);
    }
    if (_method == _UnlockMethod.vietQr) {
      return button(
        'Tạo mã VietQR ${formatVnd(_priceVnd)}',
        _isProcessing ? null : _createVietQrOrder,
        loading: _isProcessing,
      );
    }
    if (isBalanceLoading) return button('Đang tải số dư...', null);
    if (isBalanceUnavailable) {
      return button('Thử tải lại số dư', () => ref.read(walletNotifierProvider.notifier).refresh());
    }
    if (!hasEnoughMoney) {
      return button(
        'Nạp thêm ${formatVnd(missingVnd)} vào Ví',
        () => _openTopupDialog(missingVnd),
        key: const ValueKey('unlock-topup-button'),
      );
    }
    return button(
      'Thanh toán ${formatVnd(_priceVnd)} & Đọc ngay',
      _isProcessing ? null : _unlockWithWallet,
      key: const ValueKey('unlock-pay-button'),
      loading: _isProcessing,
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

  const ChapterPurchaseOptionsSheet({super.key, required this.chapter, required this.series, this.language = 'vi'});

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
