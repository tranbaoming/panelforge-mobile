import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';

/// Thông số chuyển động dùng chung (thời lượng, đường cong) + tôn trọng cài đặt "Giảm chuyển động" của hệ điều hành.
class ForgeMotion {
  ForgeMotion._();

  static const Duration press = Duration(milliseconds: 120);
  static const Duration short = Duration(milliseconds: 220);
  static const Duration medium = Duration(milliseconds: 320);
  static const Duration entrance = Duration(milliseconds: 380);

  /// Khoảng trễ giữa các phần tử khi hiện lần lượt.
  static const Duration stagger = Duration(milliseconds: 45);

  /// Chỉ vài phần tử đầu (màn hình đầu tiên) hiện lần lượt; phần tử sau hiện ngay để cuộn không bị trễ.
  static const int maxStaggered = 8;

  static const Curve enterCurve = Curves.easeOutCubic;
  static const Curve exitCurve = Curves.easeInCubic;

  /// true khi người dùng bật "Giảm chuyển động" / tắt hiệu ứng → bỏ qua animation.
  static bool reduced(BuildContext context) => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  /// Chuyển trang: iOS giữ kiểu Cupertino (vuốt mép để quay lại), nền tảng khác trượt nhẹ + mờ dần.
  static const PageTransitionsTheme pageTransitions = PageTransitionsTheme(
    builders: {
      TargetPlatform.android: ForgePageTransitionsBuilder(),
      TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
      TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
      TargetPlatform.windows: ForgePageTransitionsBuilder(),
      TargetPlatform.linux: ForgePageTransitionsBuilder(),
      TargetPlatform.fuchsia: ForgePageTransitionsBuilder(),
    },
  );
}

/// Trang mới trượt từ phải 8% + hiện dần; trang cũ lùi nhẹ sang trái.
class ForgePageTransitionsBuilder extends PageTransitionsBuilder {
  const ForgePageTransitionsBuilder();

  @override
  Duration get transitionDuration => ForgeMotion.medium;

  @override
  Duration get reverseTransitionDuration => ForgeMotion.short;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (ForgeMotion.reduced(context)) return child;
    final primary = CurvedAnimation(
      parent: animation,
      curve: ForgeMotion.enterCurve,
      reverseCurve: ForgeMotion.exitCurve,
    );
    final secondary = CurvedAnimation(parent: secondaryAnimation, curve: ForgeMotion.enterCurve);
    return SlideTransition(
      position: Tween(begin: Offset.zero, end: const Offset(-0.04, 0)).animate(secondary),
      child: SlideTransition(
        position: Tween(begin: const Offset(0.08, 0), end: Offset.zero).animate(primary),
        child: FadeTransition(opacity: primary, child: child),
      ),
    );
  }
}

/// Hiện dần + trượt nhẹ lên khi phần tử xuất hiện lần đầu; [index] tạo độ trễ để danh sách hiện lần lượt.
/// Không dùng Timer: độ trễ nằm trong chính AnimationController (an toàn cho widget test).
class FadeSlideIn extends StatefulWidget {
  final Widget child;
  final int index;
  final double offsetY;

  /// Trượt ngang thay vì dọc (hàng ngang trên Trang chủ).
  final bool horizontal;

  const FadeSlideIn({super.key, required this.child, this.index = 0, this.offsetY = 18, this.horizontal = false});

  @override
  State<FadeSlideIn> createState() => _FadeSlideInState();
}

class _FadeSlideInState extends State<FadeSlideIn> with SingleTickerProviderStateMixin {
  AnimationController? _controller;
  Animation<double>? _progress;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_controller != null) return;
    if (ForgeMotion.reduced(context) || widget.index >= ForgeMotion.maxStaggered) return;
    final delay = ForgeMotion.stagger * widget.index;
    final total = delay + ForgeMotion.entrance;
    final start = delay.inMicroseconds / total.inMicroseconds;
    _controller = AnimationController(vsync: this, duration: total)..forward();
    _progress = CurvedAnimation(
      parent: _controller!,
      curve: Interval(start, 1, curve: ForgeMotion.enterCurve),
    );
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final progress = _progress;
    if (progress == null) return widget.child;
    return AnimatedBuilder(
      animation: progress,
      builder: (context, child) {
        final t = progress.value;
        final shift = (1 - t) * widget.offsetY;
        return Opacity(
          opacity: t.clamp(0.0, 1.0),
          child: Transform.translate(offset: widget.horizontal ? Offset(shift, 0) : Offset(0, shift), child: child),
        );
      },
      child: widget.child,
    );
  }
}

/// Co nhẹ khi chạm (phản hồi xúc giác bằng hình). Chỉ nghe con trỏ — không chặn onTap / cuộn của widget con;
/// kéo quá 10px (đang cuộn) thì nhả ra ngay.
class PressableScale extends StatefulWidget {
  final Widget child;
  final double pressedScale;

  const PressableScale({super.key, required this.child, this.pressedScale = 0.96});

  @override
  State<PressableScale> createState() => _PressableScaleState();
}

class _PressableScaleState extends State<PressableScale> {
  bool _pressed = false;
  Offset? _downAt;

  void _set(bool value) {
    if (_pressed != value && mounted) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    if (ForgeMotion.reduced(context)) return widget.child;
    return Listener(
      onPointerDown: (e) {
        _downAt = e.position;
        _set(true);
      },
      onPointerMove: (e) {
        if (_downAt != null && (e.position - _downAt!).distance > 10) _set(false);
      },
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: AnimatedScale(
        scale: _pressed ? widget.pressedScale : 1,
        duration: ForgeMotion.press,
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}

/// Nảy nhẹ mỗi khi [active] chuyển sang true (Yêu thích, Theo dõi, Đọc sau...).
class PopOnActivate extends StatefulWidget {
  final bool active;
  final Widget child;

  const PopOnActivate({super.key, required this.active, required this.child});

  @override
  State<PopOnActivate> createState() => _PopOnActivateState();
}

class _PopOnActivateState extends State<PopOnActivate> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(vsync: this, duration: ForgeMotion.medium);
  late final Animation<double> _scale = TweenSequence<double>([
    TweenSequenceItem(tween: Tween(begin: 1.0, end: 1.3).chain(CurveTween(curve: Curves.easeOut)), weight: 40),
    TweenSequenceItem(tween: Tween(begin: 1.3, end: 1.0).chain(CurveTween(curve: Curves.elasticOut)), weight: 60),
  ]).animate(_controller);

  @override
  void didUpdateWidget(covariant PopOnActivate oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active && !ForgeMotion.reduced(context)) {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ScaleTransition(scale: _scale, child: widget.child);
}

/// Hiệu ứng lấp lánh cho khung xương (skeleton) lúc đang tải. Bọc nhiều [SkeletonBox] trong một [Shimmer].
class Shimmer extends StatefulWidget {
  final Widget child;

  const Shimmer({super.key, required this.child});

  @override
  State<Shimmer> createState() => _ShimmerState();
}

class _ShimmerState extends State<Shimmer> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (ForgeMotion.reduced(context)) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final base = ForgeColors.chip;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final highlight = Color.lerp(base, dark ? Colors.white : Colors.black, dark ? 0.10 : 0.06)!;
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final t = _controller.value;
        return ShaderMask(
          blendMode: BlendMode.srcATop,
          shaderCallback: (bounds) => LinearGradient(
            begin: Alignment(-1.0 + 3 * t - 1, -0.3),
            end: Alignment(1.0 + 3 * t - 1, 0.3),
            colors: [base, highlight, base],
            stops: const [0.25, 0.5, 0.75],
          ).createShader(bounds),
          child: child,
        );
      },
      child: widget.child,
    );
  }
}

/// Khối xám bo góc trong khung xương.
class SkeletonBox extends StatelessWidget {
  final double? width;
  final double? height;
  final double radius;
  final BoxShape shape;

  const SkeletonBox({super.key, this.width, this.height, this.radius = 8, this.shape = BoxShape.rectangle});

  const SkeletonBox.circle({super.key, required double size})
    : width = size,
      height = size,
      radius = 0,
      shape = BoxShape.circle;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: ForgeColors.chip,
        shape: shape,
        borderRadius: shape == BoxShape.circle ? null : BorderRadius.circular(radius),
      ),
    );
  }
}

/// Khung xương Trang chủ / Dành cho bạn: banner + hàng thẻ truyện + hàng thể loại.
class HomeSkeleton extends StatelessWidget {
  const HomeSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    Widget cardRow() => SizedBox(
      height: 214,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: 4,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (_, _) => const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SkeletonBox(width: 120, height: 160, radius: 8),
            SizedBox(height: 8),
            SkeletonBox(width: 104, height: 12, radius: 4),
            SizedBox(height: 6),
            SkeletonBox(width: 64, height: 10, radius: 4),
          ],
        ),
      ),
    );

    return Shimmer(
      key: const ValueKey('home-skeleton'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(padding: EdgeInsets.fromLTRB(16, 12, 16, 20), child: SkeletonBox(height: 190, radius: 14)),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: SkeletonBox(width: 150, height: 18, radius: 4),
          ),
          cardRow(),
          const SizedBox(height: 18),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: SkeletonBox(width: 120, height: 18, radius: 4),
          ),
          SizedBox(
            height: 72,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              physics: const NeverScrollableScrollPhysics(),
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: 6,
              separatorBuilder: (_, _) => const SizedBox(width: 14),
              itemBuilder: (_, _) => const SkeletonBox.circle(size: 60),
            ),
          ),
          const SizedBox(height: 18),
          cardRow(),
        ],
      ),
    );
  }
}

/// Khung xương trang chi tiết truyện: bìa + tên + mô tả + danh sách chương.
class SeriesDetailSkeleton extends StatelessWidget {
  const SeriesDetailSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Shimmer(
      key: const ValueKey('series-detail-skeleton'),
      child: ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SkeletonBox(width: 120, height: 160, radius: 8),
              SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SkeletonBox(height: 20, radius: 4),
                    SizedBox(height: 8),
                    SkeletonBox(width: 140, height: 20, radius: 4),
                    SizedBox(height: 12),
                    SkeletonBox(width: 110, height: 12, radius: 4),
                    SizedBox(height: 12),
                    Row(
                      children: [
                        SkeletonBox(width: 70, height: 24, radius: 12),
                        SizedBox(width: 8),
                        SkeletonBox(width: 56, height: 24, radius: 12),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          const SkeletonBox(height: 12, radius: 4),
          const SizedBox(height: 8),
          const SkeletonBox(height: 12, radius: 4),
          const SizedBox(height: 8),
          const SkeletonBox(width: 200, height: 12, radius: 4),
          const SizedBox(height: 26),
          const SkeletonBox(width: 170, height: 20, radius: 4),
          const SizedBox(height: 16),
          for (var i = 0; i < 4; i++) ...[
            const Row(
              children: [
                SkeletonBox(width: 120, height: 80, radius: 8),
                SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SkeletonBox(width: 110, height: 16, radius: 4),
                      SizedBox(height: 8),
                      SkeletonBox(width: 150, height: 12, radius: 4),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
          ],
        ],
      ),
    );
  }
}

/// Khung xương danh sách (Tìm kiếm, Thể loại...): ảnh nhỏ + hai dòng chữ.
class ListSkeleton extends StatelessWidget {
  final int count;
  const ListSkeleton({super.key, this.count = 6});

  @override
  Widget build(BuildContext context) {
    return Shimmer(
      key: const ValueKey('list-skeleton'),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: Column(
          children: [
            for (var i = 0; i < count; i++)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    SkeletonBox(width: 56, height: 76, radius: 6),
                    SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SkeletonBox(height: 14, radius: 4),
                          SizedBox(height: 8),
                          SkeletonBox(width: 120, height: 11, radius: 4),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
