import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../models/comic_model.dart';
import '../theme/app_theme.dart';
import 'motion.dart';

/// Thành phần giao diện dùng chung cho trang chủ / khám phá / chi tiết truyện (Dark Mode, nhấn cam).

String formatViews(int views) {
  if (views >= 1000000) return '${(views / 1000000).toStringAsFixed(1)}M';
  if (views >= 1000) return '${(views / 1000).toStringAsFixed(1)}K';
  return '$views';
}

/// Chiều cao cần thêm cho [textHeight] px chữ khi người đọc phóng to cỡ chữ (Cài đặt → Cỡ chữ / cỡ chữ hệ thống).
/// Dùng cho các hàng / lưới có chiều cao cố định để thẻ không bị tràn.
double textScaleExtra(BuildContext context, double textHeight) =>
    (MediaQuery.textScalerOf(context).scale(100) / 100 - 1).clamp(0.0, 2.0) * textHeight;

String timeAgo(DateTime? time) {
  if (time == null) return 'Mới';
  final diff = DateTime.now().difference(time);
  if (diff.inMinutes < 1) return 'Vừa Xong';
  if (diff.inMinutes < 60) return '${diff.inMinutes} Phút Trước';
  if (diff.inHours < 24) return '${diff.inHours} Giờ Trước';
  if (diff.inDays < 30) return '${diff.inDays} Ngày Trước';
  return '${time.day.toString().padLeft(2, '0')}/${time.month.toString().padLeft(2, '0')}/${time.year}';
}

/// Ảnh bìa: Backend chưa có ảnh bìa bộ truyện → dùng ảnh bìa chương nếu có, ngược lại khối màu kèm chữ cái đầu.
class SeriesCover extends StatelessWidget {
  final SeriesItem series;
  final String? imageUrl;
  final double radius;

  const SeriesCover({super.key, required this.series, this.imageUrl, this.radius = 10});

  @override
  Widget build(BuildContext context) {
    final placeholder = _GradientCover(series: series);
    final url = imageUrl ?? series.coverUrl;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: url == null || url.isEmpty
          ? placeholder
          : Image.network(url, fit: BoxFit.cover, errorBuilder: (_, _, _) => placeholder),
    );
  }
}

class _GradientCover extends StatelessWidget {
  final SeriesItem series;
  const _GradientCover({required this.series});

  // Ảnh bìa dự phòng: gradient slate trầm (#1E2330 → #13161F) với sắc độ rất nhẹ để các bìa vẫn phân biệt được.
  static const _palettes = [
    [Color(0xFF1E2330), Color(0xFF13161F)],
    [Color(0xFF222A36), Color(0xFF13171F)],
    [Color(0xFF262435), Color(0xFF14141D)],
    [Color(0xFF1D2A2E), Color(0xFF12181C)],
    [Color(0xFF2A2530), Color(0xFF16141B)],
  ];

  @override
  Widget build(BuildContext context) {
    final colors = _palettes[series.id.hashCode.abs() % _palettes.length];
    final initials = series.title.trim().isEmpty ? '?' : series.title.trim().characters.first.toUpperCase();
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: colors),
      ),
      alignment: Alignment.center,
      child: Text(
        initials,
        style: GoogleFonts.bebasNeue(fontSize: 48, color: ForgeColors.muted.withValues(alpha: 0.55)),
      ),
    );
  }
}

/// Tiêu đề section in hoa + mũi tên `>` (bấm để xem tất cả).
class ForgeSectionHeader extends StatelessWidget {
  final String title;
  final VoidCallback? onMore;
  const ForgeSectionHeader({super.key, required this.title, this.onMore});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onMore,
      child: Padding(
        // Không thụt lề trái: các màn dùng header này (Thông báo, Đã tải) đã có padding 16 ở ListView,
        // thụt thêm 16 làm tiêu đề lệch so với nội dung bên dưới.
        padding: const EdgeInsets.fromLTRB(0, 18, 0, 10),
        child: Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: ForgeColors.text,
                  letterSpacing: 0.3,
                ),
              ),
            ),
            if (onMore != null) Icon(Icons.chevron_right_rounded, color: ForgeColors.text, size: 24),
          ],
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  final String text;
  final Color color;
  final IconData? icon;
  const _Badge({required this.text, required this.color, this.icon});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(5)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 11, color: Colors.white), const SizedBox(width: 3)],
          Text(
            text,
            style: GoogleFonts.plusJakartaSans(fontSize: 10, fontWeight: FontWeight.w800, color: Colors.white),
          ),
        ],
      ),
    );
  }
}

/// Thẻ truyện: bìa 3:4 bo 10px, badge HOT (trên phải), lượt xem (dưới trái), badge thời gian (trên trái, tuỳ chọn),
/// tên truyện tối đa 2 dòng và "Chapter X".
class ComicCard extends StatelessWidget {
  final SeriesItem series;
  final bool isHot;
  final String? timeBadge;
  final double? width;
  final VoidCallback onTap;

  const ComicCard({
    super.key,
    required this.series,
    required this.onTap,
    this.isHot = false,
    this.timeBadge,
    this.width,
  });

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      child: SizedBox(
        width: width,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AspectRatio(
                aspectRatio: 3 / 4,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    SeriesCover(series: series),
                    if (timeBadge != null)
                      Positioned(
                        top: 6,
                        left: 6,
                        child: _Badge(text: timeBadge!, color: Colors.black.withValues(alpha: 0.65)),
                      ),
                    if (isHot)
                      const Positioned(
                        top: 6,
                        right: 6,
                        child: _Badge(text: 'HOT', color: ForgeColors.hot),
                      ),
                    Positioned(
                      left: 6,
                      bottom: 6,
                      child: _Badge(
                        text: formatViews(series.views),
                        color: Colors.black.withValues(alpha: 0.6),
                        icon: Icons.visibility_rounded,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Text(
                series.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: ForgeColors.text,
                  height: 1.25,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'Chapter ${series.totalChapters}',
                style: GoogleFonts.plusJakartaSans(fontSize: 11.5, color: ForgeColors.muted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Lưới 2 cột các thẻ truyện (dùng cho Xem tất cả / Khám phá / Tìm kiếm).
class ComicGrid extends StatelessWidget {
  final List<SeriesItem> series;
  final Set<String> hotIds;
  final bool showTimeBadge;
  final DateTime? Function(SeriesItem)? updatedAt;
  final void Function(SeriesItem) onOpen;
  final bool shrinkWrap;

  const ComicGrid({
    super.key,
    required this.series,
    required this.onOpen,
    this.hotIds = const {},
    this.showTimeBadge = false,
    this.updatedAt,
    this.shrinkWrap = false,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // Ô 2 cột tỉ lệ 0.56, cộng thêm chỗ cho chữ khi phóng to cỡ chữ.
        final cellWidth = (constraints.maxWidth - 32 - 12) / 2;
        return GridView.builder(
          shrinkWrap: shrinkWrap,
          physics: shrinkWrap ? const NeverScrollableScrollPhysics() : const BouncingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            crossAxisSpacing: 12,
            mainAxisSpacing: 14,
            mainAxisExtent: cellWidth / 0.56 + textScaleExtra(context, 60),
          ),
          itemCount: series.length,
          itemBuilder: (context, i) {
            final s = series[i];
            return FadeSlideIn(
              index: i,
              child: ComicCard(
                series: s,
                isHot: hotIds.contains(s.id),
                timeBadge: showTimeBadge ? timeAgo(updatedAt?.call(s)) : null,
                onTap: () => onOpen(s),
              ),
            );
          },
        );
      },
    );
  }
}

/// Trạng thái trống / lỗi gọn gàng.
class ForgeEmptyState extends StatelessWidget {
  final IconData icon;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  const ForgeEmptyState({super.key, required this.icon, required this.message, this.actionLabel, this.onAction});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 48),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 44, color: ForgeColors.muted),
          const SizedBox(height: 12),
          Text(
            message,
            textAlign: TextAlign.center,
            style: GoogleFonts.plusJakartaSans(fontSize: 14, color: ForgeColors.muted),
          ),
          if (actionLabel != null) ...[
            const SizedBox(height: 14),
            ElevatedButton(
              onPressed: onAction,
              style: ElevatedButton.styleFrom(backgroundColor: ForgeColors.accent, foregroundColor: Colors.white),
              child: Text(actionLabel!),
            ),
          ],
        ],
      ),
    );
  }
}

// ─── Bố cục mobile mới (Trang chủ / Dành cho bạn / Tìm kiếm) ────────────────

/// Ảnh nhỏ đại diện cho một chương. Backend chưa có ảnh riêng từng chương → dùng bìa bộ truyện
/// phủ tối + số chương lớn để các dòng vẫn phân biệt được.
class ChapterThumbnail extends StatelessWidget {
  final SeriesItem series;
  final String number;
  final double width;
  final double height;
  const ChapterThumbnail({super.key, required this.series, required this.number, this.width = 124, this.height = 88});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      height: height,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: Stack(
          fit: StackFit.expand,
          children: [
            SeriesCover(series: series, radius: 0),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.black.withValues(alpha: 0.15), Colors.black.withValues(alpha: 0.7)],
                ),
              ),
            ),
            Positioned(
              right: 8,
              bottom: 2,
              child: Text(
                number,
                style: GoogleFonts.bebasNeue(fontSize: height * 0.5, color: Colors.white, height: 1),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Tên riêng của chương để làm phụ đề: bỏ tiền tố "Chương N:" mà Backend ghép sẵn ("Chương 2: Huyết Chiến" → "Huyết Chiến").
/// Trả chuỗi rỗng khi chương không có tên riêng.
String chapterSubtitle(String title) {
  final stripped = title.replaceFirst(RegExp(r'^\s*Chương\s*[\d.]+\s*[:\-–.]?\s*', caseSensitive: false), '');
  return stripped.trim();
}
