import 'package:flutter/material.dart';

import '../pf_tokens.dart';
import 'pf_buttons.dart';

/// Khung truyện: viền mực 3, góc vuông, nền trắng, đệm 16, không bóng.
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
    return Container(
      decoration: BoxDecoration(
        color: color ?? c.surfaceContainer,
        border: border ?? Border.all(color: c.pen, width: PfStroke.panel),
      ),
      child: Material(
        type: MaterialType.transparency,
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

/// Khung có dải đầu nền cam nhạt (tiêu đề + liên kết "Xem tất cả ›"), kẻ mực 3 bên dưới.
/// [padding] là đệm của phần thân.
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
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            constraints: const BoxConstraints(minHeight: 52),
            padding: const EdgeInsets.symmetric(horizontal: PfSpace.lg, vertical: PfSpace.xs),
            decoration: BoxDecoration(
              color: c.surfaceContainerLow,
              border: Border(
                bottom: BorderSide(color: c.pen, width: PfStroke.panel),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(title, style: PfText.panelTitle.copyWith(color: c.onSurface)),
                  ),
                ),
                ?trailing,
                if (trailing == null && onAction != null) PfLinkButton(label: actionLabel, onPressed: onAction),
              ],
            ),
          ),
          Padding(padding: padding, child: child),
        ],
      ),
    );
  }
}

/// Khối nền than cũ, chữ trắng. Sẽ bỏ khi sửa từng màn: Trang chủ còn đặt chữ trắng lên nó nên chưa đổi nền
/// ở đây được. Màn mới dùng `PfFeaturePanel`.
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

/// Danh sách trong khung, các dòng ngăn bằng kẻ mảnh chạy hết khung.
class PfDividedCard extends StatelessWidget {
  const PfDividedCard({super.key, required this.children, this.horizontalPadding = PfSpace.lg});

  final List<Widget> children;
  final double horizontalPadding;

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    return PfCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) Divider(height: 1, thickness: 1, color: c.outline),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
              child: children[i],
            ),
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

/// Thanh tiến độ đọc: cao 6, vuông.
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
        child: SizedBox(
          width: double.infinity,
          height: 6,
          child: Stack(
            children: [
              Positioned.fill(child: ColoredBox(color: context.pf.outline)),
              FractionallySizedBox(
                widthFactor: v,
                child: ColoredBox(
                  color: context.pf.isDark ? context.pf.marker : context.pf.primary,
                  child: const SizedBox.expand(),
                ),
              ),
            ],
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
    final (bg, fg, iconColor, line) = switch (tone) {
      PfTone.info => (c.infoBg, c.infoFg, c.infoFg, c.infoBorder),
      PfTone.success => (c.successBg, c.successFg, c.successIcon, c.successBorder),
      PfTone.warning => (c.warningBg, c.warningFg, c.warningIcon, c.warningBorder),
      PfTone.error => (c.errorBg, c.errorFg, c.errorIcon, c.errorBorder),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: PfSpace.md, vertical: PfSpace.md),
      decoration: BoxDecoration(
        color: bg,
        border: Border.all(color: line),
      ),
      child: Row(
        children: [
          if (icon != null) ...[Icon(icon, size: 20, color: iconColor), const SizedBox(width: PfSpace.sm)],
          Expanded(
            child: Text(message, style: PfText.labelMd.copyWith(color: fg)),
          ),
          if (action != null) ...[const SizedBox(width: PfSpace.sm), action!],
        ],
      ),
    );
  }
}
