import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../pf_tokens.dart';

/// Nhãn đặc góc vuông, chữ trắng: nhãn chính nền cam, nhãn phụ ([PfTag.ink], UP) nền mực.
class PfTag extends StatelessWidget {
  const PfTag(this.label, {super.key, this.background, this.foreground}) : _kind = _TagKind.main;

  /// Nhãn đứng sau nhãn chính trong cùng hàng.
  const PfTag.ink(this.label, {super.key}) : _kind = _TagKind.ink, background = null, foreground = null;

  const PfTag.up({super.key}) : label = 'UP', _kind = _TagKind.up, background = null, foreground = null;

  const PfTag.newTag({super.key}) : label = 'MỚI', _kind = _TagKind.fresh, background = null, foreground = null;

  final String label;
  final Color? background;
  final Color? foreground;
  final _TagKind _kind;

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    final (bg, fg) = switch (_kind) {
      _TagKind.main => (c.primary, c.onPrimary),
      _TagKind.fresh => (c.tagNewBg, c.onTagNew),
      _TagKind.ink => (c.pen, Colors.white),
      // Chế độ tối giữ nhãn UP màu cũ.
      _TagKind.up => c.isDark ? (c.primary, c.onPrimary) : (c.pen, Colors.white),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: PfSpace.sm, vertical: 2),
      color: background ?? bg,
      child: Text(
        label,
        style: PfText.labelSm.copyWith(color: foreground ?? fg, fontWeight: FontWeight.w800),
      ),
    );
  }
}

enum _TagKind { main, ink, up, fresh }

/// Ảnh bìa tỉ lệ 2:3, viền mực 2, góc vuông, nhãn góc trái trên; không có ảnh → nền cam nhạt + chữ cái đầu.
/// [tilted] là bìa nghiêng -4° có bóng cứng, dùng trong khung nổi bật.
class PfCover extends StatelessWidget {
  const PfCover({
    super.key,
    required this.title,
    this.imageUrl,
    this.tag,
    this.width,
    this.aspectRatio = 2 / 3,
    this.bottomShade = false,
    this.radius = PfRadius.cover,
    this.shadow = false,
    this.tilted = false,
  });

  final String title;
  final String? imageUrl;
  final Widget? tag;
  final double? width;
  final double aspectRatio;

  /// Gradient tối ở đáy bìa (kiểu cũ, web không dùng).
  final bool bottomShade;
  final double radius;

  /// Bóng cứng lệch 4.
  final bool shadow;
  final bool tilted;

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
          ColoredBox(color: c.surfaceContainerLow),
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
          IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: Border.all(color: c.pen, width: PfStroke.control),
                borderRadius: radius == 0 ? null : BorderRadius.circular(radius),
              ),
            ),
          ),
          if (tag != null) Positioned(top: 0, left: 0, child: tag!),
        ],
      ),
    );
    cover = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        boxShadow: shadow || tilted ? PfShadow.hard(c, 4) : const [],
      ),
      child: AspectRatio(aspectRatio: aspectRatio, child: cover),
    );
    if (tilted) {
      cover = Transform.rotate(angle: -4 * math.pi / 180, child: cover);
    }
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
    return ColoredBox(
      color: c.surfaceContainerLow,
      child: Center(
        child: Text(
          t.isEmpty ? '?' : t.characters.first.toUpperCase(),
          style: PfText.displayLg.copyWith(fontSize: 40, height: 1, color: c.onPrimaryContainer),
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
    this.bottomShade = false,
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
          style: PfText.bodySm.copyWith(color: c.onSurface, fontWeight: FontWeight.w800),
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

/// Dòng truyện trong danh sách: bìa 60×90, tên + nhãn, dòng meta, dòng phụ, phần đuôi.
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
    this.coverWidth = 60,
    this.coverHeight = 90,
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
                    // Hết chỗ thì nhãn xuống dòng dưới tên thay vì tràn.
                    Wrap(
                      spacing: PfSpace.sm,
                      runSpacing: 2,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: PfText.titleMd.copyWith(color: c.onSurface),
                        ),
                        ?tag,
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
