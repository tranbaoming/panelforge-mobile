import 'package:flutter/material.dart';

import '../pf_tokens.dart';

/// Nút viên thuốc xanh đặc (CTA chính), có bóng xanh nhẹ.
class PfPrimaryButton extends StatelessWidget {
  const PfPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.expand = false,
    this.compact = false,
    this.loading = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  /// Rộng hết chiều ngang.
  final bool expand;

  /// Cao 44px, chữ body-sm (nút "Đọc ngay" trên hero).
  final bool compact;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    final enabled = onPressed != null && !loading;
    final text = compact ? PfText.bodySm : PfText.titleMd;
    final child = loading
        ? SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2.4, color: c.onPrimary))
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[Icon(icon, size: compact ? 18 : 20), const SizedBox(width: PfSpace.sm)],
              Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis)),
            ],
          );
    final button = AnimatedContainer(
      duration: PfMotion.stateChange,
      curve: PfMotion.stateChangeCurve,
      decoration: BoxDecoration(
        borderRadius: PfRadius.pill,
        boxShadow: enabled && !c.isDark ? PfShadow.primaryButton : const [],
      ),
      child: FilledButton(
        onPressed: enabled ? onPressed : null,
        style: FilledButton.styleFrom(
          minimumSize: Size(0, compact ? 44 : 52),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          padding: EdgeInsets.symmetric(horizontal: compact ? PfSpace.lg : PfSpace.xl),
          textStyle: text,
        ),
        child: child,
      ),
    );
    return expand ? SizedBox(width: double.infinity, child: button) : button;
  }
}

/// Nút viên thuốc viền (phụ).
class PfOutlineButton extends StatelessWidget {
  const PfOutlineButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.expand = false,
    this.compact = false,
    this.foreground,
  });

  final String label;
  final VoidCallback? onPressed;
  final Widget? icon;
  final bool expand;
  final bool compact;
  final Color? foreground;

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    final button = OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        foregroundColor: foreground ?? c.onSurface,
        side: BorderSide(color: c.outlineStrong),
        minimumSize: Size(0, compact ? 44 : 52),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        padding: EdgeInsets.symmetric(horizontal: compact ? PfSpace.lg : PfSpace.xl),
        textStyle: compact ? PfText.bodySm : PfText.titleMd,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[icon!, const SizedBox(width: PfSpace.sm)],
          Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis)),
        ],
      ),
    );
    return expand ? SizedBox(width: double.infinity, child: button) : button;
  }
}

/// Nút tròn 44px nền xám nhạt (tìm kiếm, chuông…), có thể kèm huy hiệu số.
class PfCircleIconButton extends StatelessWidget {
  const PfCircleIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.badgeCount = 0,
    this.filled = false,
    this.background,
    this.foreground,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final int badgeCount;

  /// Nền xanh đặc (nút play "Đọc tiếp").
  final bool filled;
  final Color? background;
  final Color? foreground;

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    final bg = background ?? (filled ? c.primary : c.surfaceContainerLow);
    final fg = foreground ?? (filled ? c.onPrimary : c.onSurface);
    final label = badgeCount > 0 ? '$tooltip, $badgeCount chưa đọc' : tooltip;
    return Semantics(
      button: true,
      label: label,
      child: Tooltip(
        message: tooltip,
        excludeFromSemantics: true,
        child: SizedBox(
          width: 44,
          height: 44,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    boxShadow: filled && !c.isDark ? PfShadow.primaryButton : const [],
                  ),
                  child: Material(
                    color: bg,
                    shape: const CircleBorder(),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: onPressed,
                      child: Icon(icon, size: filled ? 24 : 22, color: fg),
                    ),
                  ),
                ),
              ),
              if (badgeCount > 0)
                Positioned(
                  top: 4,
                  right: 4,
                  child: ExcludeSemantics(child: PfCountBadge(label: badgeCount > 99 ? '99+' : '$badgeCount')),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Huy hiệu số nền đỏ hồng.
class PfCountBadge extends StatelessWidget {
  const PfCountBadge({super.key, required this.label, this.small = false});

  final String label;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final size = small ? 16.0 : 20.0;
    return Container(
      constraints: BoxConstraints(minWidth: size),
      height: size,
      padding: const EdgeInsets.symmetric(horizontal: PfSpace.xs),
      alignment: Alignment.center,
      decoration: const BoxDecoration(color: PfColors.tagNew, borderRadius: PfRadius.pill),
      child: Text(
        label,
        style: (small ? PfText.labelSm.copyWith(fontSize: 10, fontWeight: FontWeight.w700) : PfText.labelSm).copyWith(
          color: const Color(0xFF18181B),
          height: 1,
          fontFeatures: PfText.tabular,
        ),
      ),
    );
  }
}

/// Liên kết chữ xanh "Xem tất cả ›".
class PfLinkButton extends StatelessWidget {
  const PfLinkButton({super.key, required this.label, required this.onPressed, this.foreground});

  final String label;
  final VoidCallback? onPressed;

  /// Màu chữ riêng (vd. chữ sáng trên sân khấu than chì).
  final Color? foreground;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        minimumSize: const Size(44, 44),
        padding: const EdgeInsets.symmetric(horizontal: PfSpace.xs),
        foregroundColor: foreground ?? (context.pf.isDark ? context.pf.onPrimaryContainer : context.pf.primary),
        textStyle: PfText.labelMd,
      ),
      child: Text(label),
    );
  }
}

/// Nút icon + nhãn dọc (Theo dõi / Đọc sau / Yêu thích trong M4, các nút bar dưới trình đọc).
class PfIconLabelButton extends StatelessWidget {
  const PfIconLabelButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.active = false,
    this.color,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final bool active;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    final fg = color ?? (active ? c.primary : c.onSurfaceSecondary);
    return Semantics(
      button: true,
      toggled: active,
      child: InkWell(
        onTap: onPressed,
        borderRadius: PfRadius.tileAll,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56, minWidth: 64),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: PfSpace.sm, horizontal: PfSpace.xs),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 24, color: fg),
                const SizedBox(height: PfSpace.xs),
                Text(
                  label,
                  style: PfText.labelMd.copyWith(color: fg),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
