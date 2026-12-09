import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/api_dtos.dart';
import '../../models/comic_package_models.dart';
import '../../services/preview_service.dart';
import '../../services/screen_security_service.dart';
import '../../widgets/watermark_overlay.dart';

/// Chữ watermark mặc định khi API không trả `watermarkText` (BR-16).
const String kPreviewWatermarkFallback = 'PANELFORGE CONFIDENTIAL PREVIEW';

/// Phạm vi góp ý của người duyệt.
enum PreviewFeedbackScope { chapter, page, panel }

/// F-22 — Màn xem thử chương cho người duyệt bên ngoài, mở từ `/review/invite/{token}`.
///
/// Không cần đăng nhập; gọi `/api/preview/open`, hiện các trang cuộn dọc, mỗi trang phủ
/// watermark lặp chéo không tắt được (BR-16), chạm vào khung để chọn khung, và gửi góp ý
/// qua `/api/preview/feedback`. Hành vi theo bản web `PublicPreviewView.tsx`.
class PreviewChapterPage extends ConsumerStatefulWidget {
  final String token;

  const PreviewChapterPage({super.key, required this.token});

  @override
  ConsumerState<PreviewChapterPage> createState() => _PreviewChapterPageState();
}

class _PreviewChapterPageState extends ConsumerState<PreviewChapterPage> {
  PreviewChapterDto? _chapter;
  PreviewException? _error;
  bool _loading = true;

  /// Ảnh trang chỉ giữ trong bộ nhớ (không cache đĩa) — bản chưa phát hành.
  final Map<String, Future<Uint8List>> _images = {};
  bool _imageRetryUsed = false;

  int _currentPageIndex = 0;
  PreviewPanelDto? _selectedPanel;

  PreviewApi get _api => ref.read(previewApiProvider);

  @override
  void initState() {
    super.initState();
    // Chống chụp / quay màn hình như ở reader (Android FLAG_SECURE, iOS capture shield).
    ScreenSecurityService.enableNativeProtection();
    _load();
  }

  @override
  void dispose() {
    ScreenSecurityService.disableNativeProtection();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final chapter = await _api.open(widget.token);
      if (!mounted) return;
      setState(() {
        _chapter = chapter;
        _images.clear();
        _loading = false;
        if (_currentPageIndex >= chapter.pages.length) _currentPageIndex = 0;
      });
    } on PreviewException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _chapter = e.kind == PreviewErrorKind.invalidLink ? null : _chapter;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = const PreviewException(PreviewErrorKind.other, 'Không mở được bản xem thử.');
        _loading = false;
      });
    }
  }

  Future<Uint8List> _imageFor(PreviewPageDto page) {
    return _images.putIfAbsent(page.pageId, () => _api.fetchImage(page.relativeImageUrl));
  }

  /// Token ảnh có hạn ngắn: ảnh lỗi 403 thì gọi lại /open đúng MỘT lần để lấy token ảnh mới.
  /// Nếu /open cũng 403 (link vừa bị thu hồi) → màn lỗi, không còn ảnh nào.
  void _onImageError(PreviewException e) {
    if (e.kind != PreviewErrorKind.invalidLink || _imageRetryUsed) return;
    _imageRetryUsed = true;
    _load();
  }

  void _selectPanel(int pageIndex, PreviewPanelDto panel) {
    setState(() {
      _currentPageIndex = pageIndex;
      _selectedPanel = _selectedPanel?.panelId == panel.panelId ? null : panel;
    });
  }

  void _selectPage(int pageIndex) {
    if (_currentPageIndex == pageIndex) return;
    setState(() {
      _currentPageIndex = pageIndex;
      _selectedPanel = null;
    });
  }

  Future<void> _openFeedbackSheet() async {
    final chapter = _chapter;
    if (chapter == null) return;
    final result = await showModalBottomSheet<_FeedbackResult>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => _FeedbackSheet(
        token: widget.token,
        chapter: chapter,
        initialPageIndex: _currentPageIndex,
        selectedPanel: _selectedPanel,
        api: _api,
      ),
    );
    if (!mounted || result == null) return;
    if (result.revoked) {
      setState(() {
        _chapter = null;
        _images.clear();
        _error = const PreviewException(PreviewErrorKind.invalidLink, kPreviewInvalidLinkMessage, statusCode: 403);
      });
      return;
    }
    if (result.sent) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(key: Key('preview-feedback-sent'), content: Text('Đã gửi góp ý')));
    }
  }

  @override
  Widget build(BuildContext context) {
    // Lỗi được xét TRƯỚC trạng thái loading (bài học TASK-437): không để spinner che màn lỗi.
    final error = _error;
    if (error != null && (error.kind == PreviewErrorKind.invalidLink || _chapter == null)) {
      return _PreviewErrorScaffold(error: error, onRetry: _load);
    }
    final chapter = _chapter;
    if (chapter == null) {
      return const Scaffold(
        backgroundColor: Color(0xFF13161F),
        body: Center(child: CircularProgressIndicator(key: Key('preview-loading'))),
      );
    }

    final watermark = chapter.watermarkText.trim().isNotEmpty
        ? chapter.watermarkText.trim()
        : kPreviewWatermarkFallback;
    final chapterLabel = _chapterLabel(chapter);

    return Scaffold(
      backgroundColor: const Color(0xFF13161F),
      appBar: AppBar(
        backgroundColor: const Color(0xFF1E2330),
        foregroundColor: Colors.white,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(chapter.seriesTitle, key: const Key('preview-series-title'), style: const TextStyle(fontSize: 16)),
            Text(
              chapterLabel,
              key: const Key('preview-chapter-title'),
              style: const TextStyle(fontSize: 12, color: Colors.white70),
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('preview-feedback-button'),
        backgroundColor: const Color(0xFFF97316),
        foregroundColor: Colors.white,
        onPressed: _openFeedbackSheet,
        icon: const Icon(Icons.rate_review_outlined),
        label: const Text('Góp ý'),
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            color: const Color(0xFF282E3E),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: const Row(
              children: [
                Icon(Icons.shield_outlined, size: 16, color: Color(0xFFFBBF24)),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Bản xem thử chưa phát hành · có watermark · chạm vào khung để chọn khung góp ý',
                    style: TextStyle(fontSize: 12, color: Colors.white70),
                  ),
                ),
              ],
            ),
          ),
          if (_loading) const LinearProgressIndicator(minHeight: 2, color: Color(0xFFF97316)),
          if (_error != null)
            // Lỗi tạm thời khi đã có nội dung (ví dụ tải lại token ảnh mất mạng).
            MaterialBanner(
              content: Text(_error!.message),
              actions: [TextButton(onPressed: _load, child: const Text('Thử lại'))],
            ),
          Expanded(
            child: chapter.pages.isEmpty
                ? const Center(
                    child: Text('Chương này chưa có trang để xem thử.', style: TextStyle(color: Colors.white70)),
                  )
                : ListView.builder(
                    key: const Key('preview-page-list'),
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
                    itemCount: chapter.pages.length,
                    itemBuilder: (context, index) {
                      final page = chapter.pages[index];
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _PreviewPageView(
                          key: ValueKey('preview-page-${page.pageId}'),
                          page: page,
                          index: index,
                          isCurrent: index == _currentPageIndex,
                          selectedPanelId: index == _currentPageIndex ? _selectedPanel?.panelId : null,
                          watermarkText: watermark,
                          image: _imageFor(page),
                          onImageError: _onImageError,
                          onTapPage: () => _selectPage(index),
                          onTapPanel: (panel) => _selectPanel(index, panel),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

String _chapterLabel(PreviewChapterDto chapter) {
  final n = chapter.chapterNumber;
  final number = n == n.roundToDouble() ? n.toInt().toString() : n.toString();
  final title = chapter.chapterTitle?.trim();
  return (title == null || title.isEmpty) ? 'Chương $number' : 'Chương $number: $title';
}

// ─────────────────────────────────────────────────────────────────────────────
// Màn lỗi
// ─────────────────────────────────────────────────────────────────────────────

class _PreviewErrorScaffold extends StatelessWidget {
  final PreviewException error;
  final VoidCallback onRetry;

  const _PreviewErrorScaffold({required this.error, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final invalid = error.kind == PreviewErrorKind.invalidLink;
    final network = error.kind == PreviewErrorKind.network;
    return Scaffold(
      backgroundColor: const Color(0xFF13161F),
      appBar: AppBar(backgroundColor: const Color(0xFF13161F), foregroundColor: Colors.white),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            key: Key(invalid ? 'preview-error-invalid' : (network ? 'preview-error-network' : 'preview-error-other')),
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                invalid ? Icons.link_off : (network ? Icons.wifi_off : Icons.error_outline),
                size: 56,
                color: const Color(0xFFF97316),
              ),
              const SizedBox(height: 16),
              Text(
                invalid ? kPreviewInvalidLinkMessage : error.message,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              Text(
                invalid ? 'Hãy liên hệ người đã gửi link để nhận link xem thử mới.' : 'Bản xem thử chưa tải được.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white60, fontSize: 13),
              ),
              if (!invalid) ...[
                const SizedBox(height: 20),
                FilledButton.icon(
                  key: const Key('preview-retry'),
                  style: FilledButton.styleFrom(backgroundColor: const Color(0xFFF97316)),
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Thử lại'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Một trang: ảnh (trong bộ nhớ) + khung chạm được + watermark bắt buộc
// ─────────────────────────────────────────────────────────────────────────────

class _PreviewPageView extends StatefulWidget {
  final PreviewPageDto page;
  final int index;
  final bool isCurrent;
  final String? selectedPanelId;
  final String watermarkText;
  final Future<Uint8List> image;
  final ValueChanged<PreviewException> onImageError;
  final VoidCallback onTapPage;
  final ValueChanged<PreviewPanelDto> onTapPanel;

  const _PreviewPageView({
    super.key,
    required this.page,
    required this.index,
    required this.isCurrent,
    required this.selectedPanelId,
    required this.watermarkText,
    required this.image,
    required this.onImageError,
    required this.onTapPage,
    required this.onTapPanel,
  });

  @override
  State<_PreviewPageView> createState() => _PreviewPageViewState();
}

class _PreviewPageViewState extends State<_PreviewPageView> {
  /// Tỉ lệ khung trang; 2/3 cho tới khi biết kích thước thật của ảnh.
  double _aspect = 2 / 3;
  Uint8List? _bytes;
  PreviewException? _error;
  ImageStream? _stream;
  ImageStreamListener? _listener;

  @override
  void initState() {
    super.initState();
    _watch(widget.image);
  }

  @override
  void didUpdateWidget(covariant _PreviewPageView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.image, widget.image)) _watch(widget.image);
  }

  void _watch(Future<Uint8List> future) {
    _bytes = null;
    _error = null;
    future.then(
      (bytes) {
        if (!mounted || !identical(future, widget.image)) return;
        setState(() => _bytes = bytes);
        _resolveAspect(bytes);
      },
      onError: (Object e) {
        if (!mounted || !identical(future, widget.image)) return;
        final err = e is PreviewException
            ? e
            : const PreviewException(PreviewErrorKind.other, 'Không tải được ảnh trang.');
        setState(() => _error = err);
        widget.onImageError(err);
      },
    );
  }

  void _resolveAspect(Uint8List bytes) {
    _detachStream();
    final stream = MemoryImage(bytes).resolve(ImageConfiguration.empty);
    final listener = ImageStreamListener((info, _) {
      final w = info.image.width, h = info.image.height;
      if (mounted && w > 0 && h > 0) setState(() => _aspect = w / h);
      _detachStream();
    }, onError: (_, _) => _detachStream());
    _stream = stream;
    _listener = listener;
    stream.addListener(listener);
  }

  void _detachStream() {
    final s = _stream, l = _listener;
    if (s != null && l != null) s.removeListener(l);
    _stream = null;
    _listener = null;
  }

  @override
  void dispose() {
    _detachStream();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final page = widget.page;
    Widget content;
    if (_bytes != null) {
      content = Image.memory(
        _bytes!,
        key: Key('preview-page-image-${page.pageId}'),
        fit: BoxFit.fill,
        gaplessPlayback: true,
        semanticLabel: 'Trang ${page.pageNumber}',
      );
    } else if (_error != null) {
      content = Container(
        color: const Color(0xFF1E2330),
        alignment: Alignment.center,
        child: Text(_error!.message, style: const TextStyle(color: Colors.white60, fontSize: 12)),
      );
    } else {
      content = Container(
        color: const Color(0xFF1E2330),
        alignment: Alignment.center,
        child: const SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 2)),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 6, left: 2),
          child: Text(
            'Trang ${page.pageNumber}${widget.isCurrent ? ' · đang chọn' : ''}',
            style: TextStyle(
              fontSize: 12,
              color: widget.isCurrent ? const Color(0xFFF97316) : Colors.white54,
              fontWeight: widget.isCurrent ? FontWeight.w700 : FontWeight.w400,
            ),
          ),
        ),
        GestureDetector(
          onTap: widget.onTapPage,
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border.all(color: widget.isCurrent ? const Color(0xFFF97316) : Colors.transparent, width: 2),
            ),
            child: AspectRatio(
              aspectRatio: _aspect,
              child: LayoutBuilder(
                builder: (context, box) {
                  return Stack(
                    fit: StackFit.expand,
                    children: [
                      content,
                      for (final panel in page.panels) ..._panelBox(panel, box.biggest),
                      // Watermark bắt buộc (BR-16): luôn vẽ đè trên ảnh, bỏ qua thao tác chạm, không có nút tắt.
                      // ClipRect: CustomPaint của watermark vẽ tràn ra ngoài trang nếu không cắt.
                      Positioned.fill(
                        child: ClipRect(
                          child: WatermarkOverlay(
                            key: Key('preview-watermark-${page.pageId}'),
                            text: widget.watermarkText,
                            angle: -0.5,
                            spacingX: 60,
                            spacingY: 70,
                            textStyle: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 1.2,
                              color: Color(0x5C8A8A8A),
                              shadows: [Shadow(color: Color(0x33FFFFFF), offset: Offset(1, 1))],
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ],
    );
  }

  List<Widget> _panelBox(PreviewPanelDto panel, Size size) {
    final r = parsePreviewPanelRect(panel.boundingBox);
    if (r == null) return const [];
    final selected = widget.selectedPanelId == panel.panelId;
    return [
      Positioned(
        left: r.left * size.width,
        top: r.top * size.height,
        width: r.width * size.width,
        height: r.height * size.height,
        child: GestureDetector(
          key: Key('preview-panel-${panel.panelId}'),
          behavior: HitTestBehavior.opaque,
          onTap: () => widget.onTapPanel(panel),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: selected ? const Color(0x33F97316) : Colors.transparent,
              border: Border.all(
                color: selected ? const Color(0xFFF97316) : const Color(0x33F97316),
                width: selected ? 2 : 1,
              ),
            ),
            child: Align(
              alignment: Alignment.topLeft,
              child: selected
                  ? Container(
                      margin: const EdgeInsets.all(4),
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      color: const Color(0xFFF97316),
                      child: Text(
                        'Khung ${panel.panelNumber}',
                        style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ),
        ),
      ),
    ];
  }
}

/// Đổi `boundingBox` của khung (chuỗi JSON hoặc "x,y,w,h") thành hình chữ nhật tỉ lệ 0..1 trên trang.
/// Hỗ trợ các dạng như `parseBoundingBox` của web: `normalized {x,y,w,h}`, toạ độ 0..1,
/// px (`unit: px` / > 100 / có `pageWidthPx`) và phần trăm 0..100. Không đọc được → null.
Rect? parsePreviewPanelRect(String? raw, {double pageWidth = 1200, double pageHeight = 1800}) {
  if (raw == null || raw.trim().isEmpty) return null;
  final trimmed = raw.trim();
  Map<String, dynamic>? p;
  if (trimmed.startsWith('{')) {
    try {
      final decoded = jsonDecode(trimmed);
      if (decoded is Map<String, dynamic>) p = decoded;
    } catch (_) {}
  }
  if (p == null) {
    final b = NormalizedBounds.tryParse(trimmed);
    if (b == null) return null;
    final ratio = b.x <= 1 && b.y <= 1 && b.w <= 1 && b.h <= 1;
    return ratio
        ? _clampRect(Rect.fromLTWH(b.x, b.y, b.w, b.h))
        : _clampRect(Rect.fromLTWH(b.x / 100, b.y / 100, b.w / 100, b.h / 100));
  }

  double? num_(dynamic v) => v is num ? v.toDouble() : null;
  final norm = p['normalized'];
  if (norm is Map && num_(norm['x']) != null) {
    final x = num_(norm['x'])!, y = num_(norm['y']) ?? 0, w = num_(norm['w']) ?? 0, h = num_(norm['h']) ?? 0;
    final ratio = x <= 1 && w <= 1;
    return ratio
        ? _clampRect(Rect.fromLTWH(x, y, w, h))
        : _clampRect(Rect.fromLTWH(x / 100, y / 100, w / 100, h / 100));
  }

  final pW = num_(p['pageWidthPx']) ?? pageWidth;
  final pH = num_(p['pageHeightPx']) ?? pageHeight;
  final x = num_(p['x']) ?? 0;
  final y = num_(p['y']) ?? 0;
  final w = num_(p['width']) ?? num_(p['w']);
  final h = num_(p['height']) ?? num_(p['h']);
  if (w == null || h == null || (w <= 0 && h <= 0)) return null;

  if (p['coordinateSpace'] == 'page-normalized' || (x <= 1 && y <= 1 && w <= 1 && h <= 1)) {
    return _clampRect(Rect.fromLTWH(x, y, w, h));
  }
  if (p['unit'] == 'px' || w > 100 || h > 100 || p['pageWidthPx'] != null) {
    return _clampRect(Rect.fromLTWH(x / pW, y / pH, w / pW, h / pH));
  }
  return _clampRect(Rect.fromLTWH(x / 100, y / 100, w / 100, h / 100));
}

Rect? _clampRect(Rect r) {
  final left = r.left.clamp(0.0, 1.0), top = r.top.clamp(0.0, 1.0);
  final right = r.right.clamp(0.0, 1.0), bottom = r.bottom.clamp(0.0, 1.0);
  if (right - left <= 0 || bottom - top <= 0) return null;
  return Rect.fromLTRB(left, top, right, bottom);
}

// ─────────────────────────────────────────────────────────────────────────────
// Bottom sheet góp ý
// ─────────────────────────────────────────────────────────────────────────────

class _FeedbackResult {
  final bool sent;
  final bool revoked;
  const _FeedbackResult({this.sent = false, this.revoked = false});
}

class _FeedbackSheet extends StatefulWidget {
  final String token;
  final PreviewChapterDto chapter;
  final int initialPageIndex;
  final PreviewPanelDto? selectedPanel;
  final PreviewApi api;

  const _FeedbackSheet({
    required this.token,
    required this.chapter,
    required this.initialPageIndex,
    required this.selectedPanel,
    required this.api,
  });

  @override
  State<_FeedbackSheet> createState() => _FeedbackSheetState();
}

class _FeedbackSheetState extends State<_FeedbackSheet> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _message = TextEditingController();
  late PreviewFeedbackScope _scope;
  late int _pageIndex;
  bool _sending = false;
  String? _error;

  bool get _hasPanel => widget.selectedPanel != null;

  @override
  void initState() {
    super.initState();
    _pageIndex = widget.initialPageIndex.clamp(0, widget.chapter.pages.isEmpty ? 0 : widget.chapter.pages.length - 1);
    _scope = _hasPanel
        ? PreviewFeedbackScope.panel
        : (widget.chapter.pages.isEmpty ? PreviewFeedbackScope.chapter : PreviewFeedbackScope.page);
  }

  @override
  void dispose() {
    _name.dispose();
    _message.dispose();
    super.dispose();
  }

  PreviewPageDto? get _page => widget.chapter.pages.isEmpty ? null : widget.chapter.pages[_pageIndex];

  Future<void> _submit() async {
    if (_sending || !(_formKey.currentState?.validate() ?? false)) return;
    final pageId = switch (_scope) {
      PreviewFeedbackScope.chapter => null,
      PreviewFeedbackScope.page => _page?.pageId,
      PreviewFeedbackScope.panel => widget.chapter.pages[widget.initialPageIndex].pageId,
    };
    final panelId = _scope == PreviewFeedbackScope.panel ? widget.selectedPanel?.panelId : null;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await widget.api.submitFeedback(
        PreviewFeedbackRequest(
          token: widget.token,
          message: _message.text,
          pageId: pageId,
          panelId: panelId,
          reviewerName: _name.text,
        ),
      );
      if (mounted) Navigator.of(context).pop(const _FeedbackResult(sent: true));
    } on PreviewException catch (e) {
      if (!mounted) return;
      if (e.kind == PreviewErrorKind.invalidLink) {
        Navigator.of(context).pop(const _FeedbackResult(revoked: true));
        return;
      }
      setState(() {
        _sending = false;
        _error = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _error = 'Không gửi được góp ý. Thử lại sau.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final pages = widget.chapter.pages;
    final panel = widget.selectedPanel;
    final panelPage = pages.isEmpty ? null : pages[widget.initialPageIndex];
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Gửi góp ý', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 12),
              const Text('Phạm vi', style: TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  ChoiceChip(
                    key: const Key('preview-scope-chapter'),
                    label: const Text('Cả chương'),
                    selected: _scope == PreviewFeedbackScope.chapter,
                    onSelected: (_) => setState(() => _scope = PreviewFeedbackScope.chapter),
                  ),
                  if (pages.isNotEmpty)
                    ChoiceChip(
                      key: const Key('preview-scope-page'),
                      label: const Text('Trang này'),
                      selected: _scope == PreviewFeedbackScope.page,
                      onSelected: (_) => setState(() => _scope = PreviewFeedbackScope.page),
                    ),
                  ChoiceChip(
                    key: const Key('preview-scope-panel'),
                    label: Text(
                      panel != null && panelPage != null
                          ? 'Khung đã chọn (Trang ${panelPage.pageNumber} · Khung ${panel.panelNumber})'
                          : 'Khung đã chọn',
                    ),
                    selected: _scope == PreviewFeedbackScope.panel,
                    onSelected: _hasPanel ? (_) => setState(() => _scope = PreviewFeedbackScope.panel) : null,
                  ),
                ],
              ),
              if (!_hasPanel)
                const Padding(
                  padding: EdgeInsets.only(top: 4),
                  child: Text(
                    'Chạm vào một khung trên trang để góp ý riêng cho khung đó.',
                    style: TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                ),
              if (_scope == PreviewFeedbackScope.page && pages.length > 1) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<int>(
                  key: const Key('preview-feedback-page'),
                  initialValue: _pageIndex,
                  decoration: const InputDecoration(labelText: 'Trang', border: OutlineInputBorder()),
                  items: [
                    for (var i = 0; i < pages.length; i++)
                      DropdownMenuItem(value: i, child: Text('Trang ${pages[i].pageNumber}')),
                  ],
                  onChanged: (v) => setState(() => _pageIndex = v ?? _pageIndex),
                ),
              ],
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('preview-reviewer-name'),
                controller: _name,
                maxLength: 100,
                decoration: const InputDecoration(
                  labelText: 'Tên của bạn (không bắt buộc)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 4),
              TextFormField(
                key: const Key('preview-feedback-message'),
                controller: _message,
                minLines: 3,
                maxLines: 6,
                maxLength: 2000,
                decoration: const InputDecoration(labelText: 'Nội dung góp ý *', border: OutlineInputBorder()),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Nhập nội dung góp ý' : null,
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    _error!,
                    key: const Key('preview-feedback-error'),
                    style: const TextStyle(color: Colors.red),
                  ),
                ),
              FilledButton.icon(
                key: const Key('preview-feedback-submit'),
                style: FilledButton.styleFrom(backgroundColor: const Color(0xFFF97316)),
                onPressed: _sending ? null : _submit,
                icon: _sending
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.send),
                label: Text(_sending ? 'Đang gửi...' : 'Gửi góp ý'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
