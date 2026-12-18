import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/comic_model.dart';
import '../navigation/read_guard.dart';
import '../providers/api_providers.dart';
import '../services/api_client.dart';
import '../services/catalog_service.dart';
import '../design/pf_ui.dart';

/// RDR-04: đánh giá 1–5 sao cho chương đang đọc, hiện ở thanh dưới trình đọc khi tới trang cuối.
/// Mỗi độc giả một đánh giá mỗi chương, chạm lại để sửa; chưa đăng nhập thì mời đăng nhập.
class ChapterRatingBar extends ConsumerStatefulWidget {
  final SeriesItem series;
  final String chapterId;
  final String? language;
  final Color textColor;
  final CatalogService? catalogService;

  const ChapterRatingBar({
    super.key,
    required this.series,
    required this.chapterId,
    required this.textColor,
    this.language,
    this.catalogService,
  });

  @override
  ConsumerState<ChapterRatingBar> createState() => _ChapterRatingBarState();
}

class _ChapterRatingBarState extends ConsumerState<ChapterRatingBar> {
  double _average = 0;
  int _count = 0;
  int? _mine;
  bool _saving = false;

  CatalogService get _service => widget.catalogService ?? ref.read(catalogServiceProvider);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant ChapterRatingBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.chapterId != widget.chapterId) _load();
  }

  Future<void> _load() async {
    try {
      final r = await _service.getChapterRating(widget.chapterId);
      if (!mounted) return;
      setState(() {
        _average = r.average;
        _count = r.count;
        _mine = r.mine;
      });
    } on ApiException {
      // Điểm chương chỉ là thông tin phụ: không tải được thì vẫn cho đánh giá.
    }
  }

  Future<void> _rate(int stars) async {
    if (_saving) return;
    if (!await ensureLoggedInForReading(context, ref, series: widget.series)) return;
    setState(() => _saving = true);
    try {
      final r = await _service.rateChapter(widget.chapterId, stars, lang: widget.language);
      if (!mounted) return;
      setState(() {
        _average = r.average;
        _count = r.count;
        _mine = r.mine ?? stars;
      });
    } catch (e) {
      if (!mounted) return;
      showPfToast(
        context,
        e is ApiException ? e.message : 'Không gửi được đánh giá. Vui lòng thử lại.',
        icon: Icons.error_outline_rounded,
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final soft = widget.textColor.withValues(alpha: 0.6);
    final edition = widget.language == null ? '' : ' (ấn bản ${widget.language!.toUpperCase()})';
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          header: true,
          child: Text(
            'Bạn chấm tập này bao nhiêu sao?',
            textAlign: TextAlign.center,
            style: PfText.headlineLg.copyWith(color: widget.textColor),
          ),
        ),
        const SizedBox(height: PfSpace.sm),
        Semantics(
          label: 'Đánh giá tập của bạn',
          child: Wrap(
            alignment: WrapAlignment.center,
            children: List.generate(5, (i) {
              final stars = i + 1;
              final filled = (_mine ?? 0) >= stars;
              return IconButton(
                key: ValueKey('chapter-rate-$stars'),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                tooltip: '$stars sao',
                onPressed: _saving ? null : () => _rate(stars),
                icon: Icon(
                  filled ? Icons.star_rounded : Icons.star_outline_rounded,
                  color: filled ? PfColors.star : soft,
                  size: 32,
                ),
              );
            }),
          ),
        ),
        if (_count > 0)
          Text(
            'Trung bình ${_average.toStringAsFixed(1).replaceAll('.', ',')} ★ · '
            '${PfFormat.grouped(_count)} lượt đánh giá$edition',
            textAlign: TextAlign.center,
            style: PfText.labelMd.copyWith(color: soft, fontFeatures: PfText.tabular),
          ),
      ],
    );
  }
}
