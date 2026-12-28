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
    this.footer,
  });

  /// Thường là `PfCover(tilted: true)`.
  final Widget cover;
  final String title;
  final List<Widget> tags;
  final String? subtitle;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    final side = BorderSide(color: c.pen, width: PfStroke.panel);
    return Container(
      decoration: BoxDecoration(color: c.surfaceContainer, border: Border.fromBorderSide(side)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          IntrinsicHeight(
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
                        Text(title, style: PfText.featureTitle.copyWith(color: c.onSurface)),
                        if (subtitle != null) ...[
                          const SizedBox(height: PfSpace.xs),
                          Text(subtitle!, style: PfText.bodySm.copyWith(color: c.onSurface)),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (footer != null)
            Container(
              padding: const EdgeInsets.all(PfSpace.lg),
              decoration: BoxDecoration(border: Border(top: side)),
              child: footer,
            ),
        ],
      ),
    );
  }
}
