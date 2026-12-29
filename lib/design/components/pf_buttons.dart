import 'package:flutter/material.dart';

import '../pf_tokens.dart';

/// Thân nút kiểu khung truyện: viền mực 2, bo 4, bóng cứng 2; nhấn thì lún đúng bằng bóng.
class _InkButton extends StatefulWidget {
  const _InkButton({
    required this.child,
    required this.onPressed,
    required this.background,
    required this.pressedBackground,
    required this.foreground,
    required this.compact,
    this.dimmed = false,
  });

  final Widget child;
  final VoidCallback? onPressed;
  final Color background;
  final Color pressedBackground;
  final Color foreground;
  final bool compact;

  /// Làm mờ khi bị khoá (đang tải thì không mờ).
  final bool dimmed;

  @override
  State<_InkButton> createState() => _InkButtonState();
}

class _InkButtonState extends State<_InkButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    final down = _down && widget.onPressed != null;
    final style = widget.compact ? PfText.button.copyWith(fontSize: 14) : PfText.button;
    return Semantics(
      container: true,
      button: true,
      enabled: widget.onPressed != null,
      child: Opacity(
        opacity: widget.dimmed ? 0.65 : 1,
        child: AnimatedContainer(
          duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : PfMotion.press,
          curve: PfMotion.stateChangeCurve,
          transform: Matrix4.translationValues(down ? 2 : 0, down ? 2 : 0, 0),
          decoration: BoxDecoration(
            color: down ? widget.pressedBackground : widget.background,
            border: Border.all(color: c.pen, width: PfStroke.control),
            borderRadius: PfRadius.controlAll,
            boxShadow: down ? const [] : PfShadow.hard(c),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: widget.onPressed,
              onHighlightChanged: (v) => setState(() => _down = v),
              borderRadius: PfRadius.controlAll,
              splashFactory: NoSplash.splashFactory,
              highlightColor: Colors.transparent,
              child: ConstrainedBox(
                // Trừ viền 2 px mỗi cạnh để cả nút cao đúng 44 / 52.
                constraints: BoxConstraints(minHeight: (widget.compact ? 44 : 52) - PfStroke.control * 2),
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: widget.compact ? PfSpace.lg - 2 : PfSpace.xl - 4,
                    vertical: PfSpace.xs,
                  ),
                  child: IconTheme.merge(
                    data: IconThemeData(color: widget.foreground, size: widget.compact ? 18 : 20),
                    child: DefaultTextStyle.merge(
                      style: style.copyWith(color: widget.foreground),
                      textAlign: TextAlign.center,
                      child: widget.child,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Widget _buttonRow(Widget? icon, String label) => Row(
  mainAxisSize: MainAxisSize.min,
  mainAxisAlignment: MainAxisAlignment.center,
  children: [
    if (icon != null) ...[icon, const SizedBox(width: PfSpace.sm)],
    Flexible(child: Text(label, maxLines: 2, overflow: TextOverflow.ellipsis)),
  ],
);

/// Nút chính: nền cam đậm, chữ trắng, viền mực, bóng cứng.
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

  /// Cao 44px, chữ 14.
  final bool compact;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    final button = _InkButton(
      onPressed: loading ? null : onPressed,
      background: c.primary,
      pressedBackground: c.primaryPressed,
      foreground: c.onPrimary,
      compact: compact,
      dimmed: onPressed == null && !loading,
      child: loading
          ? Center(
              widthFactor: 1,
              heightFactor: 1,
              child: SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(strokeWidth: 2.4, color: c.onPrimary),
              ),
            )
          : _buttonRow(icon == null ? null : Icon(icon), label),
    );
    return expand ? SizedBox(width: double.infinity, child: button) : button;
  }
}

/// Nút phụ: như nút chính nhưng nền trắng.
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
    final button = _InkButton(
      onPressed: onPressed,
      background: c.surfaceContainer,
      pressedBackground: c.surfaceContainerLow,
      foreground: foreground ?? c.penText,
      compact: compact,
      dimmed: onPressed == null,
      child: _buttonRow(icon, label),
    );
    return expand ? SizedBox(width: double.infinity, child: button) : button;
  }
}

/// Nút icon 44px (tìm kiếm, chuông…), có thể kèm huy hiệu số. [filled] là ô cam viền mực (nút "Đọc tiếp").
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

  /// Nền cam đặc (nút play "Đọc tiếp").
  final bool filled;
  final Color? background;
  final Color? foreground;

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    final bg = background ?? (filled ? c.primary : Colors.transparent);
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
                    borderRadius: PfRadius.controlAll,
                    boxShadow: filled ? PfShadow.hard(c) : const [],
                  ),
                  child: Material(
                    color: bg,
                    shape: RoundedRectangleBorder(
                      borderRadius: PfRadius.controlAll,
                      side: filled ? BorderSide(color: c.pen, width: PfStroke.control) : BorderSide.none,
                    ),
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

/// Huy hiệu số chưa đọc.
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
      decoration: BoxDecoration(color: context.pf.tagNewBg, borderRadius: PfRadius.pill),
      child: Text(
        label,
        style: (small ? PfText.labelSm.copyWith(fontSize: 10, fontWeight: FontWeight.w700) : PfText.labelSm).copyWith(
          color: context.pf.onTagNew,
          height: 1,
          fontFeatures: PfText.tabular,
        ),
      ),
    );
  }
}

/// Liên kết chữ cam "Xem tất cả ›", không nền không viền.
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
        foregroundColor: foreground ?? context.pf.onPrimaryContainer,
        textStyle: PfText.labelMd.copyWith(fontWeight: FontWeight.w700),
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
    final fg = color ?? (active ? c.accentText : c.onSurfaceSecondary);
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
