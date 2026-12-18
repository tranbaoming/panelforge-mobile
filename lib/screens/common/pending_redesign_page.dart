import 'package:flutter/material.dart';

import '../../design/pf_ui.dart';

/// Chỗ giữ route cho màn redesign chưa dựng (TASK-40.x). Mỗi task màn hình thay chỗ này bằng màn thật.
class PendingRedesignPage extends StatelessWidget {
  const PendingRedesignPage({super.key, required this.title, required this.mockup, this.isTabRoot = false});

  final String title;

  /// Mã màn trong bộ mockup (M7, M10…).
  final String mockup;

  /// Màn gốc của tab (không có nút quay lại).
  final bool isTabRoot;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: isTabRoot ? PfRootTopBar(title: title) : PfPushedTopBar(title: title),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(PfSpace.screenMargin),
          child: PfMessageCard(
            tone: PfTone.info,
            icon: Icons.construction_rounded,
            title: '$title đang được làm mới',
            message: 'Màn hình $mockup sẽ có trong bản cập nhật giao diện sắp tới.',
          ),
        ),
      ),
    );
  }
}
