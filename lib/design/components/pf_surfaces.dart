import 'package:flutter/material.dart';

import '../pf_tokens.dart';
import 'pf_buttons.dart';

/// Thẻ trắng bo 18px, đệm 16px, bóng nhẹ (ở chế độ tối là thẻ xám than không bóng).
class PfCard extends StatelessWidget {
  const PfCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(PfSpace.lg),
    this.onTap,
    this.color,
    this.border,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? color;
  final BoxBorder? border;

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color ?? c.surfaceContainer,
        borderRadius: PfRadius.cardAll,
        boxShadow: PfShadow.cardFor(c),
        // Ở chế độ tối thẻ gần màu stage/nền → viền mảnh để giữ mép.
        border: border ?? (c.isDark ? Border.all(color: c.outline) : null),
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: PfRadius.cardAll,
        clipBehavior: Clip.antiAlias,
        child: onTap == null
            ? Padding(padding: padding, child: child)
            : InkWell(
                onTap: onTap,
                child: Padding(padding: padding, child: child),
              ),
      ),
    );
  }
}

/// Thẻ có tiêu đề headline + liên kết "Xem tất cả ›".
class PfSectionCard extends StatelessWidget {
  const PfSectionCard({
    super.key,
    required this.title,
    required this.child,
    this.actionLabel = 'Xem tất cả ›',
    this.onAction,
    this.trailing,
    this.padding = const EdgeInsets.all(PfSpace.lg),
  });

  final String title;
  final Widget child;
  final String actionLabel;
  final VoidCallback? onAction;

  /// Thay liên kết bằng widget khác (ví dụ "296 tập").
  final Widget? trailing;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    return PfCard(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(title, style: PfText.headlineLg.copyWith(color: c.onSurface)),
                  ),
                ),
                ?trailing,
                if (trailing == null && onAction != null) PfLinkButton(label: actionLabel, onPressed: onAction),
              ],
            ),
          ),
          const SizedBox(height: PfSpace.md),
          child,
        ],
      ),
    );
  }
}

/// Khối "charcoal stage" gradient tối, chữ trắng.
class PfStage extends StatelessWidget {
  const PfStage({
    super.key,
    required this.child,
    this.height,
    this.padding = EdgeInsets.zero,
    this.borderRadius,
    this.background,
  });

  final Widget child;
  final double? height;
  final EdgeInsetsGeometry padding;
  final BorderRadius? borderRadius;

  /// Ảnh/hình nền phủ dưới lớp gradient (hero, header chi tiết).
  final Widget? background;

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    return Container(
      height: height,
      clipBehavior: borderRadius == null ? Clip.none : Clip.antiAlias,
      decoration: BoxDecoration(gradient: c.stageGradient, borderRadius: borderRadius),
      child: DefaultTextStyle.merge(
        style: const TextStyle(color: PfColors.onStage),
        child: IconTheme.merge(
          data: const IconThemeData(color: PfColors.onStage),
          child: background == null
              ? Padding(padding: padding, child: child)
              : Stack(
                  fit: StackFit.passthrough,
                  children: [
                    Positioned.fill(child: background!),
                    Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.bottomCenter,
                            end: Alignment.topCenter,
                            colors: [
                              c.stageStart,
                              c.stageStart.withValues(alpha: 0.55),
                              c.stageStart.withValues(alpha: 0.2),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Padding(padding: padding, child: child),
                  ],
                ),
        ),
      ),
    );
  }
}

/// Danh sách trong thẻ trắng, các dòng ngăn bằng hairline.
class PfDividedCard extends StatelessWidget {
  const PfDividedCard({super.key, required this.children, this.horizontalPadding = PfSpace.lg});

  final List<Widget> children;
  final double horizontalPadding;

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    return PfCard(
      padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) Divider(height: 1, thickness: 1, color: c.outline),
            children[i],
          ],
        ],
      ),
    );
  }
}

/// Nhãn nhóm nhỏ trên thẻ ("Tài khoản", "HÔM NAY"…).
class PfGroupLabel extends StatelessWidget {
  const PfGroupLabel(this.text, {super.key, this.padding = const EdgeInsets.fromLTRB(4, 0, 4, PfSpace.sm)});

  final String text;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Semantics(
        header: true,
        child: Text(text, style: PfText.labelSm.copyWith(color: context.pf.onSurfaceMeta, letterSpacing: 0.6)),
      ),
    );
  }
}

/// Thanh tiến độ mảnh (tiến độ đọc).
class PfProgressBar extends StatelessWidget {
  const PfProgressBar({super.key, required this.value, this.maxWidth = 160});

  final double value;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final v = value.clamp(0.0, 1.0);
    return Semantics(
      value: '${(v * 100).round()}%',
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: ClipRRect(
          borderRadius: PfRadius.pill,
          child: SizedBox(
            height: 6,
            child: Stack(
              children: [
                Positioned.fill(child: ColoredBox(color: context.pf.outline)),
                FractionallySizedBox(
                  widthFactor: v,
                  child: const DecoratedBox(
                    decoration: BoxDecoration(color: PfColors.accent, borderRadius: PfRadius.pill),
                    child: SizedBox.expand(),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Dải trạng thái màu (cảnh báo vàng, thành công xanh lá, lỗi hồng).
enum PfTone { info, success, warning, error }

class PfStatusStrip extends StatelessWidget {
  const PfStatusStrip({super.key, required this.message, this.tone = PfTone.warning, this.icon, this.action});

  final String message;
  final PfTone tone;
  final IconData? icon;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    final (bg, fg) = switch (tone) {
      PfTone.info => (c.primaryContainer, c.onPrimaryContainer),
      PfTone.success => (PfColors.successContainer, PfColors.success),
      PfTone.warning => (PfColors.warningContainer, PfColors.warning),
      PfTone.error => (PfColors.errorContainer, PfColors.error),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: PfSpace.md, vertical: PfSpace.md),
      decoration: BoxDecoration(color: bg, borderRadius: PfRadius.tileAll),
      child: Row(
        children: [
          if (icon != null) ...[Icon(icon, size: 20, color: fg), const SizedBox(width: PfSpace.sm)],
          Expanded(
            child: Text(message, style: PfText.labelMd.copyWith(color: fg)),
          ),
          if (action != null) ...[const SizedBox(width: PfSpace.sm), action!],
        ],
      ),
    );
  }
}
