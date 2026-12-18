import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../models/api_dtos.dart';
import '../design/pf_ui.dart';
import '../theme/app_theme.dart';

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
      // Viên thuốc "🌐 VI ▾" trên thanh trên trình đọc (M5).
      icon: Container(
        constraints: const BoxConstraints(minHeight: 36),
        padding: const EdgeInsets.symmetric(horizontal: PfSpace.md),
        decoration: BoxDecoration(
          color: context.pf.stageEnd,
          borderRadius: PfRadius.pill,
          border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.translate_rounded, size: 16, color: PfColors.onStage),
            const SizedBox(width: PfSpace.xs),
            Text(current.toUpperCase(), style: PfText.labelMd.copyWith(color: PfColors.onStage)),
            const Icon(Icons.arrow_drop_down_rounded, size: 18, color: PfColors.onStage),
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
                color: selected ? AppColors.primary : Colors.grey,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  contentLanguageLabel(o.language),
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
              if (!o.isUnlocked) ...[
                const Icon(Icons.lock_rounded, size: 14, color: AppColors.primary),
                const SizedBox(width: 4),
                Text(formatVnd(o.priceVnd), style: GoogleFonts.plusJakartaSans(fontSize: 12)),
              ],
            ],
          ),
        );
      }).toList(),
    );
  }
}
