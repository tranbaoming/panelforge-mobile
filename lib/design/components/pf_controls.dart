import 'package:flutter/material.dart';

import '../pf_tokens.dart';

/// Tab gạch chân (Mới cập nhật / Dành cho bạn / Xếp hạng; tab Thư viện…).
class PfUnderlineTabs extends StatelessWidget {
  const PfUnderlineTabs({
    super.key,
    required this.labels,
    required this.selectedIndex,
    required this.onChanged,
    this.scrollable = false,
  });

  final List<String> labels;
  final int selectedIndex;
  final ValueChanged<int> onChanged;

  /// Nhiều tab (6 tab Thư viện) → cuộn ngang, tab ôm chữ; ít tab → chia đều.
  final bool scrollable;

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    Widget tab(int i) {
      final selected = i == selectedIndex;
      final text = Text(
        labels[i],
        maxLines: 1,
        overflow: scrollable ? TextOverflow.ellipsis : TextOverflow.visible,
        style: PfText.bodySm.copyWith(color: selected ? c.onSurface : c.onSurfaceMeta),
      );
      return Semantics(
        selected: selected,
        button: true,
        child: InkWell(
          onTap: () => onChanged(i),
          child: AnimatedContainer(
            duration: PfMotion.stateChange,
            curve: PfMotion.stateChangeCurve,
            constraints: const BoxConstraints(minHeight: 44),
            padding: EdgeInsets.symmetric(horizontal: scrollable ? PfSpace.md : PfSpace.xs),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: selected ? PfColors.accent : Colors.transparent, width: 2)),
            ),
            // Tab chia đều: thu nhỏ chữ thay vì cắt "Dành cho b…" trên máy hẹp.
            child: scrollable ? text : FittedBox(fit: BoxFit.scaleDown, child: text),
          ),
        ),
      );
    }

    final row = scrollable
        ? SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [for (var i = 0; i < labels.length; i++) tab(i)]),
          )
        : Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            // Chia bề rộng theo độ dài nhãn để nhãn dài ("Dành cho bạn") đủ chỗ.
            children: [for (var i = 0; i < labels.length; i++) Expanded(flex: labels[i].length + 4, child: tab(i))],
          );
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.outline)),
      ),
      child: row,
    );
  }
}

/// Chip lọc / hành động: đang chọn = nền tối đặc, chữ trắng; còn lại = nền xám nhạt viền mảnh.
class PfChip extends StatelessWidget {
  const PfChip({
    super.key,
    required this.label,
    this.selected = false,
    this.onTap,
    this.count,
    this.icon,
    this.trailingIcon,
    this.accentSelected = false,
    this.dense = false,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  /// Số đếm cạnh nhãn ("Tập mới 2").
  final int? count;
  final IconData? icon;

  /// Icon sau nhãn (mũi tên mở danh sách chọn).
  final IconData? trailingIcon;

  /// Đang chọn dùng nền xanh (chip thứ trong lịch ra tập) thay vì nền tối.
  final bool accentSelected;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    final bg = selected ? (accentSelected ? c.primary : (c.isDark ? c.onSurface : c.stageEnd)) : c.surfaceContainerLow;
    final fg = selected
        ? (accentSelected ? c.onPrimary : (c.isDark ? c.surface : PfColors.onStage))
        : c.onSurfaceSecondary;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: PfRadius.pill,
          child: AnimatedContainer(
            duration: PfMotion.stateChange,
            curve: PfMotion.stateChangeCurve,
            constraints: BoxConstraints(minHeight: dense ? 36 : 44),
            padding: EdgeInsets.symmetric(horizontal: dense ? PfSpace.md : PfSpace.lg),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: PfRadius.pill,
              border: Border.all(color: selected ? bg : c.outline),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[Icon(icon, size: 18, color: fg), const SizedBox(width: PfSpace.xs)],
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: PfText.labelMd.copyWith(color: fg),
                  ),
                ),
                if (trailingIcon != null) ...[
                  const SizedBox(width: PfSpace.xs),
                  Icon(trailingIcon, size: 18, color: fg),
                ],
                if (count != null) ...[
                  const SizedBox(width: PfSpace.xs),
                  Text(
                    '$count',
                    style: PfText.labelSm.copyWith(color: fg.withValues(alpha: 0.7), fontFeatures: PfText.tabular),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Hàng chip cuộn ngang, một lựa chọn.
class PfChipBar extends StatelessWidget {
  const PfChipBar({
    super.key,
    required this.labels,
    required this.selectedIndex,
    required this.onChanged,
    this.counts,
    this.padding = const EdgeInsets.symmetric(horizontal: PfSpace.screenMargin),
    this.accentSelected = false,
  });

  final List<String> labels;
  final int selectedIndex;
  final ValueChanged<int> onChanged;
  final List<int?>? counts;
  final EdgeInsetsGeometry padding;
  final bool accentSelected;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: padding,
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++) ...[
            if (i > 0) const SizedBox(width: PfSpace.sm),
            PfChip(
              label: labels[i],
              selected: i == selectedIndex,
              count: counts?[i],
              accentSelected: accentSelected,
              onTap: () => onChanged(i),
            ),
          ],
        ],
      ),
    );
  }
}

/// Công tắc hai chế độ dạng viên thuốc (Thể loại | Xếp hạng, Ngày | Tuần | Tháng).
class PfSegmented extends StatelessWidget {
  const PfSegmented({super.key, required this.labels, required this.selectedIndex, required this.onChanged});

  final List<String> labels;
  final int selectedIndex;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    return Container(
      padding: const EdgeInsets.all(PfSpace.xs),
      decoration: BoxDecoration(
        color: c.surfaceContainerLow,
        borderRadius: PfRadius.pill,
        border: Border.all(color: c.outline),
      ),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: Semantics(
                button: true,
                selected: i == selectedIndex,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onChanged(i),
                  child: AnimatedContainer(
                    duration: PfMotion.stateChange,
                    height: 44,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      // Đang chọn: nền tối như chip (M2), chế độ tối đảo màu.
                      color: i == selectedIndex ? (c.isDark ? c.onSurface : c.stageEnd) : Colors.transparent,
                      borderRadius: PfRadius.pill,
                    ),
                    child: Text(
                      labels[i],
                      style: PfText.bodySm.copyWith(
                        color: i == selectedIndex ? (c.isDark ? c.surface : PfColors.onStage) : c.onSurfaceMeta,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Ô chấm 1–5 sao (bộ truyện M4, tập M5).
class PfStarRatingInput extends StatelessWidget {
  const PfStarRatingInput({super.key, required this.value, required this.onChanged, this.size = 36});

  /// 0 = chưa chấm.
  final int value;
  final ValueChanged<int>? onChanged;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var star = 1; star <= 5; star++)
          Semantics(
            button: true,
            selected: star <= value,
            label: '$star sao',
            child: InkResponse(
              onTap: onChanged == null ? null : () => onChanged!(star),
              radius: size * 0.7,
              child: SizedBox(
                width: size + 8,
                height: size + 8,
                child: AnimatedSwitcher(
                  duration: PfMotion.stateChange,
                  child: Icon(
                    star <= value ? Icons.star_rounded : Icons.star_outline_rounded,
                    key: ValueKey(star <= value),
                    size: size,
                    color: star <= value ? PfColors.star : c.outlineStrong,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Hàng cài đặt: tiêu đề, mô tả, phần đuôi (giá trị ›, công tắc, chevron).
class PfSettingsRow extends StatelessWidget {
  const PfSettingsRow({
    super.key,
    required this.title,
    this.subtitle,
    this.value,
    this.leading,
    this.onTap,
    this.trailing,
    this.destructive = false,
    this.showChevron,
  });

  /// Hàng có công tắc.
  factory PfSettingsRow.toggle({
    Key? key,
    required String title,
    String? subtitle,
    Widget? leading,
    required bool value,
    required ValueChanged<bool>? onChanged,
  }) => PfSettingsRow(
    key: key,
    title: title,
    subtitle: subtitle,
    leading: leading,
    onTap: onChanged == null ? null : () => onChanged(!value),
    trailing: Switch(value: value, onChanged: onChanged),
    showChevron: false,
  );

  final String title;
  final String? subtitle;

  /// Giá trị hiện tại bên phải ("VI ›", "Cuộn dọc ›").
  final String? value;
  final Widget? leading;
  final VoidCallback? onTap;
  final Widget? trailing;
  final bool destructive;
  final bool? showChevron;

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    final chevron = showChevron ?? (trailing == null && onTap != null);
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: PfSpace.md),
          child: Row(
            children: [
              if (leading != null) ...[leading!, const SizedBox(width: PfSpace.md)],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: PfText.bodyMd.copyWith(
                        color: destructive ? context.pf.errorFg : c.onSurface,
                        fontWeight: destructive ? FontWeight.w700 : FontWeight.w500,
                      ),
                    ),
                    if (subtitle != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(subtitle!, style: PfText.labelMd.copyWith(color: c.onSurfaceMeta)),
                      ),
                  ],
                ),
              ),
              if (value != null)
                Padding(
                  padding: const EdgeInsets.only(left: PfSpace.sm),
                  child: Text(value!, style: PfText.labelMd.copyWith(color: c.onSurfaceMeta)),
                ),
              ?trailing,
              if (chevron) Icon(Icons.chevron_right_rounded, color: c.onSurfaceInactive),
            ],
          ),
        ),
      ),
    );
  }
}
