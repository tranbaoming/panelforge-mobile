import 'package:flutter/material.dart';

import '../design/pf_ui.dart';
import '../models/comic_model.dart';

/// Sheet mời đăng nhập khi người đọc chưa có tài khoản bấm đọc một chương:
/// bìa nghiêng trên nền tia, lời mời, nút **Tiếp Theo** (→ màn nhập Email) và **Để sau**.
/// Trả `true` khi bấm Tiếp Theo; `false` khi bấm Để sau / vuốt đóng.
class ReadLoginPromptSheet extends StatelessWidget {
  final SeriesItem? series;
  const ReadLoginPromptSheet({super.key, this.series});

  static Future<bool> show(BuildContext context, {SeriesItem? series}) async {
    final result = await showPfSheet<bool>(context, builder: (_) => ReadLoginPromptSheet(series: series));
    return result ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    final s = series;
    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            decoration: BoxDecoration(
              border: Border.all(color: c.pen, width: PfStroke.panel),
            ),
            child: PfRays(
              child: Padding(
                padding: const EdgeInsets.all(PfSpace.xl),
                child: Center(
                  child: s == null
                      ? const PfLogoMark(size: 72)
                      : PfCover(title: s.title, imageUrl: s.coverUrl, width: 124, tilted: true),
                ),
              ),
            ),
          ),
          const SizedBox(height: PfSpace.lg),
          Text(
            'Đăng nhập để theo dõi truyện bạn yêu thích và lưu lại lịch sử đọc nhé!',
            textAlign: TextAlign.center,
            style: PfText.titleMd.copyWith(color: c.onSurface),
          ),
          const SizedBox(height: PfSpace.lg),
          PfPrimaryButton(
            key: const ValueKey('read-login-next'),
            label: 'Tiếp Theo',
            expand: true,
            onPressed: () => Navigator.of(context).pop(true),
          ),
          const SizedBox(height: PfSpace.sm),
          Center(
            child: PfLinkButton(
              key: const ValueKey('read-login-later'),
              label: 'Để sau',
              foreground: c.onSurfaceMeta,
              onPressed: () => Navigator.of(context).pop(false),
            ),
          ),
        ],
      ),
    );
  }
}
