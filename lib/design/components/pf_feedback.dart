import 'package:flutter/material.dart';

import '../pf_tokens.dart';
import 'pf_buttons.dart';
import 'pf_covers.dart';
import 'pf_surfaces.dart';

/// Mở bottom sheet theo mockup: nền trắng, góc vuông, kẻ mực trên, grab handle, tiêu đề + nút đóng.
Future<T?> showPfSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  String? title,
  bool isScrollControlled = true,
  bool useRootNavigator = true,
  bool showClose = true,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: isScrollControlled,
    useRootNavigator: useRootNavigator,
    useSafeArea: true,
    sheetAnimationStyle: const AnimationStyle(
      duration: PfMotion.sheetEnter,
      reverseDuration: PfMotion.sheetExit,
      curve: PfMotion.sheetEnterCurve,
      reverseCurve: PfMotion.sheetExitCurve,
    ),
    builder: (context) => PfSheetFrame(title: title, showClose: showClose, child: builder(context)),
  );
}

/// Khung bên trong sheet (dùng được cả khi tự dựng sheet).
class PfSheetFrame extends StatelessWidget {
  const PfSheetFrame({super.key, required this.child, this.title, this.showClose = true});

  final Widget child;
  final String? title;
  final bool showClose;

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: PfSpace.sm),
            Center(
              child: Container(width: 40, height: 4, decoration: BoxDecoration(color: c.outlineStrong)),
            ),
            if (title != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(PfSpace.xl, PfSpace.md, PfSpace.sm, 0),
                child: Row(
                  children: [
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text(title!, style: PfText.headlineLg.copyWith(color: c.onSurface)),
                      ),
                    ),
                    if (showClose)
                      IconButton(
                        tooltip: 'Đóng',
                        icon: Icon(Icons.close_rounded, color: c.onSurfaceMeta),
                        onPressed: () => Navigator.of(context).maybePop(),
                      ),
                  ],
                ),
              )
            else
              const SizedBox(height: PfSpace.md),
            Flexible(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(PfSpace.lg, PfSpace.sm, PfSpace.lg, PfSpace.lg),
                child: child,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Toast nổi phía dưới (M15-D).
void showPfToast(BuildContext context, String message, {IconData? icon, String? actionLabel, VoidCallback? onAction}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(pfToastSnackBar(message, icon: icon, actionLabel: actionLabel, onAction: onAction));
}

/// SnackBar kiểu toast (nền, viền và màu chữ lấy từ `snackBarTheme`), cho nơi đã giữ sẵn `ScaffoldMessenger` (vd. sau khi đóng sheet).
SnackBar pfToastSnackBar(String message, {IconData? icon, String? actionLabel, VoidCallback? onAction}) => SnackBar(
  duration: const Duration(seconds: 3),
  content: Row(
    children: [
      Builder(
        builder: (context) => Icon(
          icon ?? Icons.check_circle_rounded,
          size: 20,
          color: context.pf.isDark ? Colors.white : context.pf.primary,
        ),
      ),
      const SizedBox(width: PfSpace.sm),
      Expanded(child: Text(message)),
    ],
  ),
  action: actionLabel == null ? null : SnackBarAction(label: actionLabel, onPressed: onAction ?? () {}),
);

/// Khối xương (skeleton) nhấp nháy nhẹ.
class PfSkeleton extends StatefulWidget {
  const PfSkeleton({super.key, this.width, this.height = 16, this.radius = PfRadius.tile});

  final double? width;
  final double height;
  final double radius;

  @override
  State<PfSkeleton> createState() => _PfSkeletonState();
}

class _PfSkeletonState extends State<PfSkeleton> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    return ExcludeSemantics(
      child: FadeTransition(
        opacity: Tween(begin: 0.55, end: 1.0).animate(_controller),
        child: Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            color: c.isDark ? c.outlineStrong : c.outline.withValues(alpha: 0.6),
            borderRadius: BorderRadius.circular(widget.radius),
          ),
        ),
      ),
    );
  }
}

/// Skeleton của lưới bìa 3 cột (M15-B).
class PfCoverGridSkeleton extends StatelessWidget {
  const PfCoverGridSkeleton({super.key, this.count = 6});

  final int count;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Đang tải',
      child: PfCoverGrid(
        children: List.generate(
          count,
          (_) => const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AspectRatio(
                aspectRatio: 2 / 3,
                child: PfSkeleton(radius: PfRadius.cover),
              ),
              SizedBox(height: PfSpace.sm),
              PfSkeleton(height: 12),
              SizedBox(height: PfSpace.xs),
              PfSkeleton(height: 10, width: 48),
            ],
          ),
        ),
      ),
    );
  }
}

/// Skeleton danh sách hàng (bìa nhỏ + 2 dòng chữ) cho các màn dạng list (M15-B).
class PfListSkeleton extends StatelessWidget {
  const PfListSkeleton({super.key, this.count = 5, this.leadingSize = 48});

  final int count;
  final double leadingSize;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Đang tải',
      child: Padding(
        padding: const EdgeInsets.all(PfSpace.screenMargin),
        child: Column(
          children: [
            for (var i = 0; i < count; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: PfSpace.md),
                child: Row(
                  children: [
                    PfSkeleton(width: leadingSize, height: leadingSize),
                    const SizedBox(width: PfSpace.md),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          PfSkeleton(height: 14),
                          SizedBox(height: PfSpace.sm),
                          PfSkeleton(height: 12, width: 120),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Khung lỗi / trống: icon trong ô vuông, tiêu đề, mô tả, nút hành động (M15-C).
class PfMessageCard extends StatelessWidget {
  const PfMessageCard({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.actionLabel,
    this.onAction,
    this.tone = PfTone.error,
  });

  /// Thẻ lỗi tải dữ liệu chuẩn.
  const PfMessageCard.loadError({
    super.key,
    required this.onAction,
    this.message = 'Vui lòng kiểm tra kết nối mạng và thử lại.',
  }) : icon = Icons.wifi_off_rounded,
       title = 'Không tải được dữ liệu',
       actionLabel = 'Thử lại',
       tone = PfTone.error;

  final IconData icon;
  final String title;
  final String? message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final PfTone tone;

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    final (bg, fg) = switch (tone) {
      PfTone.error => (c.errorBg, c.errorIcon),
      PfTone.warning => (c.warningBg, c.warningIcon),
      PfTone.success => (c.successBg, c.successIcon),
      PfTone.info => (c.primaryContainer, c.accentText),
    };
    return PfCard(
      padding: const EdgeInsets.all(PfSpace.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(color: bg, borderRadius: PfRadius.controlAll),
            child: Icon(icon, color: fg, size: 28),
          ),
          const SizedBox(height: PfSpace.lg),
          Text(
            title,
            textAlign: TextAlign.center,
            style: PfText.titleMd.copyWith(color: c.onSurface),
          ),
          if (message != null) ...[
            const SizedBox(height: PfSpace.xs),
            Text(
              message!,
              textAlign: TextAlign.center,
              style: PfText.labelMd.copyWith(color: c.onSurfaceMeta),
            ),
          ],
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: PfSpace.lg),
            PfPrimaryButton(label: actionLabel!, onPressed: onAction, compact: true),
          ],
        ],
      ),
    );
  }
}

/// Dải "Đang ngoại tuyến" dưới top bar (M15-A).
class PfOfflineBanner extends StatelessWidget {
  const PfOfflineBanner({
    super.key,
    this.message = 'Đang ngoại tuyến · chỉ đọc được truyện đã tải',
    this.actionLabel,
    this.onAction,
  });

  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Container(
        width: double.infinity,
        color: context.pf.warningBg,
        padding: const EdgeInsets.symmetric(horizontal: PfSpace.screenMargin, vertical: PfSpace.sm),
        child: Row(
          children: [
            Icon(Icons.cloud_off_rounded, size: 18, color: context.pf.warningFg),
            const SizedBox(width: PfSpace.sm),
            Expanded(
              child: Text(message, style: PfText.labelMd.copyWith(color: context.pf.warningFg)),
            ),
            if (actionLabel != null && onAction != null)
              TextButton(
                onPressed: onAction,
                style: TextButton.styleFrom(
                  foregroundColor: context.pf.warningFg,
                  textStyle: PfText.bodySm,
                  minimumSize: const Size(44, 36),
                  padding: const EdgeInsets.symmetric(horizontal: PfSpace.sm),
                ),
                child: Text(actionLabel!),
              ),
          ],
        ),
      ),
    );
  }
}
