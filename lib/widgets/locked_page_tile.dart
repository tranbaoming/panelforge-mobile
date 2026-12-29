import 'package:flutter/material.dart';

import '../design/pf_ui.dart';
import '../models/comic_model.dart';

/// Trang của chương trả phí nằm ngoài phần xem trước (Publisher chọn trang xem trước trên web).
///
/// Server không trả ảnh thật cho trang này (ImageUrl = null, endpoint ảnh 403) nên ô chỉ hiện khung báo khóa
/// và một nút "Mở khóa chương" — mua ấn bản mở toàn bộ trang (Ví / VietQR).
/// Nhiều trang khóa liền nhau dùng chung một ô: truyền [lastPageNumber] là trang cuối của cụm.
class LockedPageTile extends StatelessWidget {
  final ComicPageData page;
  final int? lastPageNumber;

  /// Giá mở khóa chương ghi trên nút; 0 = không ghi.
  final int priceVnd;
  final VoidCallback? onUnlock;

  const LockedPageTile({super.key, required this.page, this.lastPageNumber, this.priceVnd = 0, this.onUnlock});

  @override
  Widget build(BuildContext context) {
    final last = lastPageNumber ?? page.pageNumber;
    return Container(
      width: double.infinity,
      constraints: BoxConstraints(minHeight: MediaQuery.sizeOf(context).height * 0.6),
      color: context.pf.surfaceContainerLow,
      padding: const EdgeInsets.symmetric(horizontal: PfSpace.xl, vertical: PfSpace.xxl),
      alignment: Alignment.center,
      child: PfLockPanel(
        title: last > page.pageNumber
            ? 'Trang ${page.pageNumber}–$last • Hết phần xem trước'
            : 'Trang ${page.pageNumber} • Hết phần xem trước',
        message: 'Mở khóa ấn bản này để đọc toàn bộ trang',
        children: [
          PfPrimaryButton(
            key: ValueKey('unlock-chapter-from-page-${page.pageNumber}'),
            label: priceVnd > 0 ? 'Mở khóa chương · ${PfFormat.vnd(priceVnd)}' : 'Mở khóa chương',
            icon: Icons.lock_open_rounded,
            expand: true,
            onPressed: onUnlock,
          ),
        ],
      ),
    );
  }
}

/// Khung báo khóa: nền trắng, viền mực 3, bóng cứng; dùng cho trang khóa và chương khóa.
class PfLockPanel extends StatelessWidget {
  const PfLockPanel({super.key, required this.title, this.message, this.children = const []});

  final String title;
  final String? message;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    return Container(
      constraints: const BoxConstraints(maxWidth: 420),
      decoration: BoxDecoration(boxShadow: PfShadow.hard(c, 6)),
      child: PfCard(
        padding: const EdgeInsets.all(PfSpace.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: c.surfaceContainerLow,
                  border: Border.all(color: c.pen, width: PfStroke.control),
                ),
                child: Icon(Icons.lock_outline_rounded, color: c.accentText, size: 28),
              ),
            ),
            const SizedBox(height: PfSpace.lg),
            Text(
              title,
              textAlign: TextAlign.center,
              style: PfText.panelTitle.copyWith(color: c.onSurface),
            ),
            if (message != null) ...[
              const SizedBox(height: PfSpace.xs),
              Text(
                message!,
                textAlign: TextAlign.center,
                style: PfText.bodyMd.copyWith(color: c.onSurfaceMeta),
              ),
            ],
            const SizedBox(height: PfSpace.xl),
            ...children,
          ],
        ),
      ),
    );
  }
}
