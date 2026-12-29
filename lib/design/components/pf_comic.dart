import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../pf_tokens.dart';

/// Nền nét tốc độ (`--comic-rays` của web): chỉ dùng sau bìa ở khung lớn, khung nhỏ để nền `surfaceContainerLow`.
class PfRays extends StatelessWidget {
  const PfRays({super.key, this.child});

  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    return ClipRect(
      child: CustomPaint(
        painter: _RaysPainter(paper: c.surfaceContainer, ink: c.pen),
        child: child,
      ),
    );
  }
}

class _RaysPainter extends CustomPainter {
  const _RaysPainter({required this.paper, required this.ink});

  final Color paper;
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final center = rect.center;
    final r = size.bottomRight(Offset.zero).distance / 2;
    canvas.drawRect(rect, Paint()..color = paper);

    final rays = Path();
    void wedge(double from, double to) {
      Offset at(double deg) => center + Offset.fromDirection((deg - 90) * math.pi / 180, r);
      final a = at(from);
      final b = at(to);
      rays
        ..moveTo(center.dx, center.dy)
        ..lineTo(a.dx, a.dy)
        ..lineTo(b.dx, b.dy)
        ..close();
    }

    // Lặp mỗi 9 độ: một nét dày và một nét mảnh.
    for (var deg = 0.0; deg < 360; deg += 9) {
      wedge(deg, deg + 0.75);
      wedge(deg + 4.05, deg + 4.45);
    }
    canvas.drawPath(rays, Paint()..color = ink);
    // Nhạt dần về tâm để bìa nổi lên.
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          colors: [paper, paper.withValues(alpha: 0)],
          stops: const [0.34, 0.72],
        ).createShader(Rect.fromCircle(center: center, radius: r)),
    );
  }

  @override
  bool shouldRepaint(_RaysPainter oldDelegate) => oldDelegate.paper != paper || oldDelegate.ink != ink;
}

/// Biểu tượng PanelForge: chữ P ghép khối mực và cam (`logo-mark.svg` của web).
class PfLogoMark extends StatelessWidget {
  const PfLogoMark({super.key, this.size = 28, this.ink});

  final double size;

  /// Màu khối mực; mặc định theo màu chữ, đặt trên nền tối thì truyền màu sáng.
  final Color? ink;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _LogoPainter(ink ?? context.pf.penText));
}

class _LogoPainter extends CustomPainter {
  const _LogoPainter(this.ink);

  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..scale(size.width / 192)
      ..translate(-32, -32);
    final black = Path()
      ..addRect(const Rect.fromLTRB(32, 32, 96, 224))
      ..moveTo(112, 32)
      ..lineTo(168, 32)
      ..arcToPoint(const Offset(168, 144), radius: const Radius.circular(56))
      ..lineTo(112, 144)
      ..close();
    canvas
      ..drawPath(black, Paint()..color = ink)
      ..drawRect(const Rect.fromLTRB(112, 160, 224, 224), Paint()..color = PfColors.accent);
  }

  @override
  bool shouldRepaint(_LogoPainter oldDelegate) => oldDelegate.ink != ink;
}

/// Khung nổi bật (chi tiết truyện, hạng 1, cuối chương…): bìa nghiêng trên nét tốc độ bên trái, chữ bên phải,
/// hàng nút trải hết khung bên dưới; các vùng ngăn nhau bằng kẻ mực 3.
class PfFeaturePanel extends StatelessWidget {
  const PfFeaturePanel({
    super.key,
    required this.cover,
    required this.title,
    this.tags = const [],
    this.subtitle,
    this.details = const [],
    this.footer,
    this.footerPadding = const EdgeInsets.all(PfSpace.lg),
    this.titleMaxLines,
    this.titleSize,
    this.onTap,
  });

  /// Thường là `PfCover(tilted: true)`.
  final Widget cover;
  final String title;
  final List<Widget> tags;
  final String? subtitle;

  /// Các dòng dưới tên Studio (lượt xem, sao, nút…).
  final List<Widget> details;
  final Widget? footer;
  final EdgeInsetsGeometry footerPadding;
  final int? titleMaxLines;

  /// Cỡ tên truyện, mặc định 28.
  final double? titleSize;

  /// Chạm vào phần bìa và chữ (không gồm [footer]).
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    final side = BorderSide(color: c.pen, width: PfStroke.panel);
    final top = IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            flex: 37,
            child: DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: BoxDecoration(border: Border(right: side)),
              child: PfRays(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(PfSpace.md, PfSpace.lg, PfSpace.lg, PfSpace.lg),
                  child: Center(child: cover),
                ),
              ),
            ),
          ),
          Expanded(
            flex: 63,
            child: Padding(
              padding: const EdgeInsets.all(PfSpace.lg),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (tags.isNotEmpty) Wrap(spacing: PfSpace.xs, runSpacing: PfSpace.xs, children: tags),
                  const SizedBox(height: PfSpace.sm),
                  Text(
                    title,
                    maxLines: titleMaxLines,
                    overflow: titleMaxLines == null ? null : TextOverflow.ellipsis,
                    style: PfText.featureTitle.copyWith(color: c.onSurface, fontSize: titleSize),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: PfSpace.xs),
                    Text(subtitle!, style: PfText.bodySm.copyWith(color: c.onSurface)),
                  ],
                  for (final d in details) ...[const SizedBox(height: PfSpace.xs), d],
                ],
              ),
            ),
          ),
        ],
      ),
    );
    return Container(
      decoration: BoxDecoration(color: c.surfaceContainer, border: Border.fromBorderSide(side)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (onTap == null)
            top
          else
            Material(
              type: MaterialType.transparency,
              child: InkWell(onTap: onTap, child: top),
            ),
          if (footer != null)
            Container(
              padding: footerPadding,
              decoration: BoxDecoration(border: Border(top: side)),
              child: footer,
            ),
        ],
      ),
    );
  }
}

/// Lưới ô ngăn bằng kẻ mảnh, đặt trong khung có `padding: EdgeInsets.zero`. Ô trong cùng hàng cao bằng nhau.
class PfCellGrid extends StatelessWidget {
  const PfCellGrid({super.key, required this.children, this.columns = 2, this.ruleColor, this.ruleWidth = 1});

  final List<Widget> children;
  final int columns;
  final Color? ruleColor;
  final double ruleWidth;

  @override
  Widget build(BuildContext context) {
    final rule = BorderSide(color: ruleColor ?? context.pf.outline, width: ruleWidth);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var start = 0; start < children.length; start += columns)
          DecoratedBox(
            decoration: BoxDecoration(border: start == 0 ? null : Border(top: rule)),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = start; i < start + columns; i++)
                    Expanded(
                      child: DecoratedBox(
                        decoration: BoxDecoration(border: i == start ? null : Border(left: rule)),
                        child: i < children.length ? children[i] : const SizedBox.shrink(),
                      ),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// Ô thông tin trong [PfCellGrid]: nhãn nhỏ trên, giá trị đậm dưới.
class PfInfoCell extends StatelessWidget {
  const PfInfoCell({super.key, required this.label, required this.value, this.center = true, this.valueStyle});

  final String label;
  final String value;
  final bool center;
  final TextStyle? valueStyle;

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    final align = center ? TextAlign.center : TextAlign.start;
    final text = Text(
      value,
      textAlign: align,
      maxLines: value.contains(' ') ? null : 1,
      style: (valueStyle ?? PfText.titleMd).copyWith(color: c.onSurface),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: PfSpace.md, vertical: PfSpace.md),
      child: Column(
        crossAxisAlignment: center ? CrossAxisAlignment.center : CrossAxisAlignment.start,
        children: [
          Text(
            label,
            textAlign: align,
            style: PfText.labelMd.copyWith(color: c.onSurfaceMeta),
          ),
          const SizedBox(height: 2),
          // Ngày, số tiền không có dấu cách: thu nhỏ thay vì gãy giữa chừng.
          if (value.contains(' ')) text else FittedBox(fit: BoxFit.scaleDown, child: text),
        ],
      ),
    );
  }
}
