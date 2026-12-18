import 'package:flutter/material.dart';

import '../pf_tokens.dart';

/// Nhãn viên thuốc trên bìa: UP (xanh), MỚI (đỏ hồng) hoặc tùy chỉnh.
class PfTag extends StatelessWidget {
  const PfTag(this.label, {super.key, this.background, this.foreground});

  const PfTag.up({super.key}) : label = 'UP', background = null, foreground = null;

  const PfTag.newTag({super.key}) : label = 'MỚI', background = PfColors.tagNew, foreground = const Color(0xFF18181B);

  final String label;
  final Color? background;
  final Color? foreground;

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: PfSpace.sm, vertical: 2),
      decoration: BoxDecoration(color: background ?? c.primary, borderRadius: PfRadius.pill),
      child: Text(label, style: PfText.labelSm.copyWith(color: foreground ?? c.onPrimary)),
    );
  }
}

/// Ảnh bìa tỉ lệ 3:4, bo 10px, bóng nhẹ, nhãn góc trái trên; không có ảnh → khối stage + chữ cái đầu.
class PfCover extends StatelessWidget {
  const PfCover({
    super.key,
    required this.title,
    this.imageUrl,
    this.tag,
    this.width,
    this.aspectRatio = 3 / 4,
    this.bottomShade = false,
    this.radius = PfRadius.cover,
    this.shadow = true,
  });

  final String title;
  final String? imageUrl;
  final Widget? tag;
  final double? width;
  final double aspectRatio;

  /// Gradient tối ở đáy bìa (lưới 3 cột trang chủ).
  final bool bottomShade;
  final double radius;
  final bool shadow;

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    final url = imageUrl;
    final fallback = _CoverFallback(title: title);
    Widget cover = ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(color: c.stageStart),
          if (url == null || url.isEmpty)
            fallback
          else
            Image.network(
              url,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => fallback,
              frameBuilder: (context, child, frame, sync) => sync || frame != null
                  ? child
                  : AnimatedOpacity(opacity: 0, duration: PfMotion.stateChange, child: child),
            ),
          if (bottomShade)
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.center,
                  colors: [c.stageStart.withValues(alpha: 0.7), Colors.transparent],
                ),
              ),
            ),
          if (tag != null) Positioned(top: PfSpace.xs, left: PfSpace.xs, child: tag!),
        ],
      ),
    );
    cover = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        boxShadow: shadow && !c.isDark ? PfShadow.cover : const [],
      ),
      child: AspectRatio(aspectRatio: aspectRatio, child: cover),
    );
    return Semantics(
      image: true,
      label: 'Bìa $title',
      child: width == null ? cover : SizedBox(width: width, child: cover),
    );
  }
}

class _CoverFallback extends StatelessWidget {
  const _CoverFallback({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    final t = title.trim();
    return DecoratedBox(
      decoration: BoxDecoration(gradient: c.stageGradient),
      child: Center(
        child: Text(
          t.isEmpty ? '?' : t.characters.first.toUpperCase(),
          style: PfText.brandLogo.copyWith(fontSize: 40, height: 1, color: PfColors.onStageMeta),
        ),
      ),
    );
  }
}

/// Ô truyện trong lưới / hàng ngang: bìa + tên (2 dòng) + dòng phụ.
class PfCoverTile extends StatelessWidget {
  const PfCoverTile({
    super.key,
    required this.title,
    this.imageUrl,
    this.subtitle,
    this.subtitleWidget,
    this.tag,
    this.onTap,
    this.width,
    this.bottomShade = true,
    this.titleMaxLines = 2,
    this.subtitleMaxLines = 1,
  });

  final String title;
  final String? imageUrl;
  final String? subtitle;

  /// Thay dòng phụ bằng widget (ví dụ sao + điểm).
  final Widget? subtitleWidget;
  final Widget? tag;
  final VoidCallback? onTap;
  final double? width;
  final bool bottomShade;
  final int titleMaxLines;
  final int subtitleMaxLines;

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        PfCover(title: title, imageUrl: imageUrl, tag: tag, bottomShade: bottomShade),
        const SizedBox(height: PfSpace.xs),
        Text(
          title,
          maxLines: titleMaxLines,
          overflow: TextOverflow.ellipsis,
          style: PfText.bodySm.copyWith(color: c.onSurface, height: 1.25),
        ),
        if (subtitleWidget != null)
          Padding(padding: const EdgeInsets.only(top: 2), child: subtitleWidget)
        else if (subtitle != null)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              subtitle!,
              maxLines: subtitleMaxLines,
              overflow: TextOverflow.ellipsis,
              style: PfText.labelMd.copyWith(color: c.onSurfaceMeta, fontFeatures: PfText.tabular),
            ),
          ),
      ],
    );
    final tile = onTap == null
        ? content
        : Semantics(
            button: true,
            child: InkWell(onTap: onTap, borderRadius: PfRadius.tileAll, child: content),
          );
    return width == null ? tile : SizedBox(width: width, child: tile);
  }
}

/// Sao vàng + điểm ("★ 4,9"), tùy chọn kèm phần đuôi ("· 1,2 Tr lượt xem").
class PfRatingText extends StatelessWidget {
  const PfRatingText({super.key, required this.rating, this.suffix, this.color, this.iconSize = 15});

  final double rating;
  final String? suffix;
  final Color? color;
  final double iconSize;

  /// Định dạng số kiểu Việt Nam: 4,9.
  static String format(double v) => v.toStringAsFixed(1).replaceAll('.', ',');

  @override
  Widget build(BuildContext context) {
    final fg = color ?? context.pf.onSurfaceMeta;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.star_rounded, size: iconSize, color: PfColors.star),
        const SizedBox(width: 2),
        Flexible(
          child: Text(
            suffix == null ? format(rating) : '${format(rating)} · $suffix',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: PfText.labelMd.copyWith(color: fg, fontFeatures: PfText.tabular),
          ),
        ),
      ],
    );
  }
}

/// Dòng truyện trong danh sách: bìa 72×88, tên + nhãn, dòng meta, dòng phụ, phần đuôi.
class PfSeriesRow extends StatelessWidget {
  const PfSeriesRow({
    super.key,
    required this.title,
    this.imageUrl,
    this.tag,
    this.meta,
    this.detail,
    this.leading,
    this.trailing,
    this.onTap,
    this.coverWidth = 72,
    this.coverHeight = 88,
  });

  final String title;
  final String? imageUrl;
  final Widget? tag;
  final String? meta;
  final Widget? detail;

  /// Vật đứng trước bìa (số hạng trong M2/M3).
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onTap;
  final double coverWidth;
  final double coverHeight;

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    return Semantics(
      button: onTap != null,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: PfSpace.lg),
          child: Row(
            children: [
              if (leading != null) ...[leading!, const SizedBox(width: PfSpace.md)],
              PfCover(title: title, imageUrl: imageUrl, width: coverWidth, aspectRatio: coverWidth / coverHeight),
              const SizedBox(width: PfSpace.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: PfText.titleMd.copyWith(color: c.onSurface),
                          ),
                        ),
                        if (tag != null) ...[const SizedBox(width: PfSpace.sm), tag!],
                      ],
                    ),
                    if (meta != null) ...[
                      const SizedBox(height: PfSpace.xs),
                      Text(
                        meta!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: PfText.labelMd.copyWith(color: c.onSurfaceMeta),
                      ),
                    ],
                    if (detail != null) ...[const SizedBox(height: PfSpace.xs), detail!],
                  ],
                ),
              ),
              if (trailing != null) ...[const SizedBox(width: PfSpace.sm), trailing!],
            ],
          ),
        ),
      ),
    );
  }
}

/// Lưới bìa N cột có chiều cao tự nhiên (không cắt chữ khi cỡ chữ lớn): xếp từng hàng [Row] các ô bằng nhau.
class PfCoverGrid extends StatelessWidget {
  const PfCoverGrid({
    super.key,
    required this.children,
    this.columns = 3,
    this.columnSpacing = PfSpace.md,
    this.rowSpacing = PfSpace.lg,
  });

  final List<Widget> children;
  final int columns;
  final double columnSpacing;
  final double rowSpacing;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var start = 0; start < children.length; start += columns) {
      if (rows.isNotEmpty) rows.add(SizedBox(height: rowSpacing));
      rows.add(
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < columns; i++) ...[
              if (i > 0) SizedBox(width: columnSpacing),
              Expanded(child: start + i < children.length ? children[start + i] : const SizedBox()),
            ],
          ],
        ),
      );
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows);
  }
}
