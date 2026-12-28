import 'package:flutter/material.dart';

import '../design/pf_ui.dart';
import '../models/comic_package_models.dart';

class TextRegionOverlay extends StatelessWidget {
  final int pageIndex;
  final double containerWidth;
  final double containerHeight;
  final LoadedComicPackage? package;
  final String? selectedLanguage;
  final ValueChanged<TextRegion>? onRegionTap;

  const TextRegionOverlay({
    super.key,
    required this.pageIndex,
    required this.containerWidth,
    required this.containerHeight,
    this.package,
    this.selectedLanguage,
    this.onRegionTap,
  });

  @override
  Widget build(BuildContext context) {
    if (package == null || selectedLanguage == null) {
      return const SizedBox.shrink();
    }

    final regions = package!.getTextRegionsForPage(pageIndex);
    if (regions.isEmpty) {
      return const SizedBox.shrink();
    }

    return Stack(
      children: regions.map((region) {
        final translation = package!.getTranslation(selectedLanguage!, region.id);
        final displayText = translation?.text ?? '';
        if (displayText.isEmpty) return const SizedBox.shrink();

        final bounds = region.bounds;
        final left = (bounds.x * containerWidth).clamp(0.0, containerWidth - 20);
        final top = (bounds.y * containerHeight).clamp(0.0, containerHeight - 20);
        final width = (bounds.w * containerWidth).clamp(24.0, containerWidth - left);
        final height = (bounds.h * containerHeight).clamp(20.0, containerHeight - top);

        return Positioned(
          left: left,
          top: top,
          width: width,
          height: height,
          child: GestureDetector(
            onTap: () => onRegionTap?.call(region),
            behavior: HitTestBehavior.opaque,
            child: _buildBubbleContent(region, displayText),
          ),
        );
      }).toList(),
    );
  }

  /// Lời dịch nằm trên trang truyện nên luôn là mực trên giấy trắng, không theo chế độ sáng / tối.
  /// Hình ô cho biết loại lời: thuyết minh vuông, suy nghĩ bo tròn, âm thanh nền cam, thoại viền mực.
  Widget _buildBubbleContent(TextRegion region, String text) {
    return switch (region.type.toLowerCase()) {
      'narration' => _bubble(
        text,
        color: PfColors.warningContainer,
        border: PfColors.star,
        style: PfText.labelSm.copyWith(color: PfColors.ink, fontSize: 11, height: 1.2, fontStyle: FontStyle.italic),
      ),
      'thought' => _bubble(
        text,
        color: PfColors.paper,
        border: PfColors.light.outlineStrong,
        radius: const BorderRadius.all(Radius.circular(16)),
        style: PfText.labelSm.copyWith(color: PfColors.ink, fontSize: 10, height: 1.2),
      ),
      'sfx' => _bubble(
        text,
        color: PfColors.light.primary,
        border: PfColors.ink,
        maxLines: 2,
        style: PfText.labelSm.copyWith(color: PfColors.paper, fontWeight: FontWeight.w900),
      ),
      _ => _bubble(
        text,
        color: PfColors.paper,
        border: PfColors.ink,
        radius: PfRadius.controlAll,
        style: PfText.labelSm.copyWith(color: PfColors.ink, fontSize: 11, height: 1.25, fontWeight: FontWeight.w700),
      ),
    };
  }

  Widget _bubble(
    String text, {
    required Color color,
    required Color border,
    required TextStyle style,
    BorderRadius radius = PfRadius.cardAll,
    int maxLines = 4,
  }) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.95),
      borderRadius: radius,
      border: Border.all(color: border, width: 1.5),
    ),
    child: Center(
      child: Text(text, style: style, textAlign: TextAlign.center, maxLines: maxLines, overflow: TextOverflow.ellipsis),
    ),
  );
}
