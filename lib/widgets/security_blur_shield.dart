import 'dart:ui';
import 'package:flutter/material.dart';

import '../design/pf_ui.dart';

/// Lớp màn chắn bảo mật che phủ nội dung bản quyền khi ứng dụng mất tiêu điểm,
/// người dùng chuyển đa nhiệm hoặc bấm phím chụp màn hình (PrintScreen / Snipping Tool).
class SecurityBlurShield extends StatelessWidget {
  final VoidCallback onDismiss;
  final String? title;
  final String? message;

  const SecurityBlurShield({super.key, required this.onDismiss, this.title, this.message});

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    return BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
      child: Container(
        color: c.surfaceContainer.withValues(alpha: 0.94),
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(PfSpace.lg),
                decoration: BoxDecoration(
                  color: c.surfaceContainerLow,
                  border: Border.all(color: c.pen, width: PfStroke.panel),
                ),
                child: Icon(Icons.shield_outlined, size: 48, color: c.accentText),
              ),
              const SizedBox(height: PfSpace.xl),
              Text(
                title ?? '🔒 NỘI DUNG BẢN QUYỀN ĐANG ĐƯỢC BẢO VỆ',
                textAlign: TextAlign.center,
                style: PfText.titleMd.copyWith(color: c.onSurface),
              ),
              const SizedBox(height: PfSpace.md),
              Text(
                message ??
                    'Màn hình tạm thời được che chắn bảo mật khi ứng dụng mất tiêu điểm hoặc khi phát hiện công cụ chụp màn hình theo chính sách bản quyền PanelForge Studio.',
                textAlign: TextAlign.center,
                style: PfText.bodyMd.copyWith(color: c.onSurfaceMeta),
              ),
              const SizedBox(height: PfSpace.xl),
              PfPrimaryButton(
                label: 'Tiếp Tục Đọc / Xem Bản Thảo',
                icon: Icons.lock_open_rounded,
                onPressed: onDismiss,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
