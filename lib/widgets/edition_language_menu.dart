import 'package:flutter/material.dart';
import '../models/api_dtos.dart';
import '../design/pf_ui.dart';

/// Chọn bản phát hành theo ngôn ngữ (vi gốc / en / ja) của chương đang đọc.
///
/// Khác với bộ chọn lớp chữ dịch của gói CBZ: mỗi bản ngôn ngữ là ảnh trang riêng do Publisher phát hành,
/// mua theo từng ngôn ngữ — bản chưa mua hiện ổ khóa + giá.
class EditionLanguageMenu extends StatelessWidget {
  final String current;
  final List<ChapterLanguageOption> options;
  final ValueChanged<String> onSelected;

  const EditionLanguageMenu({super.key, required this.current, required this.options, required this.onSelected});

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      key: const ValueKey('edition-language-menu'),
      initialValue: current,
      tooltip: 'Ngôn ngữ đọc',
      onSelected: onSelected,
      // Ô chọn viền mực "VI ▾" trên thanh trên trình đọc (M5).
      padding: EdgeInsets.zero,
      icon: Container(
        constraints: const BoxConstraints(minHeight: 44),
        padding: const EdgeInsets.only(left: PfSpace.sm, right: PfSpace.xs),
        decoration: BoxDecoration(
          color: context.pf.surfaceContainer,
          border: Border.all(color: context.pf.pen, width: PfStroke.control),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(current.toUpperCase(), style: PfText.bodySm.copyWith(color: context.pf.penText)),
            Icon(Icons.expand_more_rounded, size: 18, color: context.pf.penText),
          ],
        ),
      ),
      itemBuilder: (context) => options.map((o) {
        final selected = o.language == current;
        return PopupMenuItem<String>(
          value: o.language,
          child: Row(
            children: [
              Icon(
                selected ? Icons.check_circle_rounded : Icons.circle_outlined,
                size: 16,
                color: selected ? context.pf.accentText : context.pf.onSurfaceInactive,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  contentLanguageLabel(o.language),
                  style: PfText.labelMd.copyWith(
                    color: context.pf.onSurface,
                    fontWeight: selected ? FontWeight.w700 : null,
                  ),
                ),
              ),
              if (!o.isUnlocked) ...[
                Icon(Icons.lock_rounded, size: 14, color: context.pf.accentText),
                const SizedBox(width: 4),
                Text(formatVnd(o.priceVnd), style: PfText.labelSm.copyWith(color: context.pf.onSurface)),
              ],
            ],
          ),
        );
      }).toList(),
    );
  }
}
