import 'dart:io';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';
import '../design/pf_ui.dart';
import '../models/comic_model.dart';
import '../models/comic_package_models.dart';
import '../services/reader_image_auth.dart';
import 'locked_page_tile.dart';
import 'text_region_overlay.dart';

class AdaptiveWebtoonView extends StatefulWidget {
  final ChapterItem chapter;
  final ReaderThemeMode themeMode;
  final double tileSpacing;
  final LoadedComicPackage? package;
  final String? selectedLanguage;
  final int initialPage;
  final ValueChanged<int> onPageChanged;
  final VoidCallback onTapScreen;
  final ValueChanged<TextRegion>? onRegionTap;
  final Widget? chapterEnd;
  final EdgeInsets scrollPadding;

  /// Bấm "Mở khóa trang" trên trang trả phí lẻ chưa mua.
  final ValueChanged<ComicPageData>? onUnlockPage;

  /// Giá mở khóa chương ghi trên ô trang khóa.
  final int unlockPriceVnd;

  /// HTTP headers (gồm Cookie phiên từ DEC-04 helper) cho ảnh trang truyện.
  final Map<String, String>? imageHttpHeaders;

  const AdaptiveWebtoonView({
    super.key,
    required this.chapter,
    required this.themeMode,
    this.tileSpacing = 0.0,
    this.package,
    this.selectedLanguage,
    this.initialPage = 1,
    required this.onPageChanged,
    required this.onTapScreen,
    this.onRegionTap,
    this.chapterEnd,
    this.scrollPadding = const EdgeInsets.symmetric(vertical: 24),
    this.onUnlockPage,
    this.unlockPriceVnd = 0,
    this.imageHttpHeaders,
  });

  @override
  State<AdaptiveWebtoonView> createState() => AdaptiveWebtoonViewState();
}

class AdaptiveWebtoonViewState extends State<AdaptiveWebtoonView> {
  final _items = ItemPositionsListener.create();
  final _scrollController = ItemScrollController();
  late int _currentPage = widget.initialPage;

  double get _pageAlignment => (widget.scrollPadding.top / MediaQuery.sizeOf(context).height).clamp(0.0, 0.3);

  @override
  void initState() {
    super.initState();
    _items.itemPositions.addListener(_onScroll);
  }

  @override
  void dispose() {
    _items.itemPositions.removeListener(_onScroll);
    super.dispose();
  }

  void _onScroll() {
    final pageCount = widget.chapter.pages.length;
    final positions = _items.itemPositions.value;
    final endVisible = positions.any((item) => item.index == pageCount && item.itemLeadingEdge < 0.85);
    final visiblePages = positions.where((item) => item.index < pageCount && item.itemTrailingEdge > _pageAlignment + 0.01);
    final page = visiblePages.isEmpty
        ? (endVisible ? pageCount : _currentPage)
        : visiblePages.reduce((a, b) => a.index < b.index ? a : b).index + 1;
    if (page != _currentPage) {
      _currentPage = page;
      widget.onPageChanged(page);
    }
  }

  void jumpToPage(int page) {
    if (widget.chapter.pages.isEmpty || !_scrollController.isAttached) return;
    final clampedPage = page.clamp(1, widget.chapter.pages.length);
    if (_currentPage != clampedPage) {
      _currentPage = clampedPage;
      widget.onPageChanged(clampedPage);
    }
    _scrollController.jumpTo(index: clampedPage - 1, alignment: _pageAlignment);
  }

  Widget _buildImageContent(BuildContext context, String pathOrUrl) {
    final isNetwork = pathOrUrl.startsWith('http://') || pathOrUrl.startsWith('https://');
    if (isNetwork) {
      final memCacheWidth = ReaderImageAuth.memCacheWidthForContext(context, maxLogicalWidth: 800);
      return CachedNetworkImage(
        imageUrl: pathOrUrl,
        httpHeaders: widget.imageHttpHeaders,
        fit: BoxFit.fitWidth,
        width: double.infinity,
        memCacheWidth: memCacheWidth,
        placeholder: (context, url) => Container(
          height: 450,
          color: Colors.black12,
          child: Center(
            child: CircularProgressIndicator(color: context.pf.primary),
          ),
        ),
        errorWidget: (context, url, error) => _buildImageErrorWidget(),
      );
    }

    final file = File(pathOrUrl);
    if (file.existsSync()) {
      return Image.file(
        file,
        fit: BoxFit.contain,
        errorBuilder: (context, error, stackTrace) => _buildImageErrorWidget(),
      );
    }

    if (pathOrUrl.startsWith('file://')) {
      final sanitized = pathOrUrl.replaceFirst('file://', '');
      final altFile = File(sanitized);
      if (altFile.existsSync()) {
        return Image.file(
          altFile,
          fit: BoxFit.contain,
          errorBuilder: (context, error, stackTrace) => _buildImageErrorWidget(),
        );
      }
    }

    return _buildImageErrorWidget();
  }

  Widget _buildImageErrorWidget() {
    return Container(
      height: 300,
      color: Colors.black12,
      padding: const EdgeInsets.all(16),
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.broken_image_rounded, size: 40, color: Colors.white54),
            const SizedBox(height: 8),
            Text(
            'Không thể tải ảnh trang truyện',
              style: PfText.labelSm.copyWith(color: Colors.white70),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pages = widget.chapter.pages;
    final surfaceColor = Color(widget.themeMode.surfaceColor);
    final textColor = Color(widget.themeMode.textColor);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTapScreen,
      child: ScrollablePositionedList.builder(
        itemScrollController: _scrollController,
        itemPositionsListener: _items,
        initialScrollIndex: pages.isEmpty ? 0 : widget.initialPage.clamp(1, pages.length) - 1,
        initialAlignment: widget.initialPage > 1 ? _pageAlignment : 0,
        padding: widget.scrollPadding,
        physics: const BouncingScrollPhysics(),
        addAutomaticKeepAlives: false,
        itemCount: pages.length + (widget.chapterEnd == null ? 0 : 1),
        itemBuilder: (context, index) {
          if (index == pages.length) {
            return widget.chapterEnd!;
          }
          final page = pages[index];
          final isLast = index == pages.length - 1;
          // Cụm trang khóa liền nhau chỉ hiện một ô ở trang đầu; các trang sau giữ chỗ để số trang không lệch.
          if (page.isPaywalled && index > 0 && pages[index - 1].isPaywalled) return const SizedBox(height: 1);

          return Container(
            margin: EdgeInsets.only(
              bottom: isLast ? 0 : widget.tileSpacing,
            ),
            child: Center(
              child: Container(
                constraints: const BoxConstraints(maxWidth: 800),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (page.isPaywalled)
                      LockedPageTile(
                        page: page,
                        lastPageNumber: pages.skip(index).takeWhile((p) => p.isPaywalled).last.pageNumber,
                        priceVnd: widget.unlockPriceVnd,
                        onUnlock: widget.onUnlockPage == null ? null : () => widget.onUnlockPage!(page),
                      )
                    else if (page.imageUrl != null && page.imageUrl!.isNotEmpty)
                      LayoutBuilder(
                        builder: (context, constraints) {
                          return Stack(
                            children: [
                              _buildImageContent(context, page.imageUrl!),
                              if (widget.package != null && widget.selectedLanguage != null)
                                Positioned.fill(
                                  child: TextRegionOverlay(
                                    pageIndex: index,
                                    containerWidth: constraints.maxWidth,
                                    containerHeight: constraints.maxWidth * 1.45,
                                    package: widget.package,
                                    selectedLanguage: widget.selectedLanguage,
                                    onRegionTap: widget.onRegionTap,
                                  ),
                                ),
                            ],
                          );
                        },
                      )
                    else
                      // Trang đã phát hành chưa có ảnh.
                      Container(
                        height: 380,
                        decoration: BoxDecoration(
                          color: surfaceColor,
                          border: Border.all(color: textColor.withValues(alpha: 0.1)),
                        ),
                        child: Center(
                          child: Text(
                            'Trang ${page.pageNumber} chưa có ảnh',
                            style: PfText.labelMd.copyWith(
                              color: textColor.withValues(alpha: 0.6),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
