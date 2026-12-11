import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../core/theme/web_reader_colors.dart';
import '../providers/connectivity_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/motion.dart';

/// Thanh điều hướng dưới cùng theo Catalog và Ví. Dành cho bạn mở từ Catalog.
/// Khi mất kết nối mạng, hiển thị banner ngoại tuyến cho phép nhảy thẳng tới `/downloads`.
class ScaffoldWithNavBar extends ConsumerWidget {
  final StatefulNavigationShell navigationShell;

  const ScaffoldWithNavBar({super.key, required this.navigationShell});

  static const tabs = [
    (0, Icons.home_outlined, 'Trang chủ'),
    (2, Icons.search_rounded, 'Tìm kiếm'),
    (3, Icons.account_balance_wallet_outlined, 'Ví'),
    (4, Icons.person_outline_rounded, 'Cá nhân'),
  ];

  void _onTap(int index) {
    navigationShell.goBranch(index, initialLocation: index == navigationShell.currentIndex);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = navigationShell.currentIndex;
    final isOffline = ref.watch(isOfflineProvider).asData?.value ?? false;

    return Scaffold(
      backgroundColor: ForgeColors.bg,
      body: Column(
        children: [
          if (isOffline) const _OfflineBanner(),
          Expanded(child: _TabFade(index: current, child: navigationShell)),
        ],
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: WebCatalogColors.panel,
          border: const Border(top: BorderSide(color: WebCatalogColors.edge)),
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 60,
            child: Row(
              children: [
                for (final (branch, icon, label) in tabs)
                  Expanded(
                    child: Tooltip(
                      message: label,
                      child: InkWell(
                        onTap: () => _onTap(branch),
                        child: Semantics(
                          selected: branch == current || branch == 0 && current == 1,
                          button: true,
                          child: _NavItem(
                            icon: icon,
                            label: label,
                            active: branch == current || branch == 0 && current == 1,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _OfflineBanner extends StatelessWidget {
  const _OfflineBanner();

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.darkSurface,
      child: SafeArea(
        bottom: false,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: AppColors.darkBorder)),
          ),
          child: Row(
            children: [
              const Icon(Icons.wifi_off_rounded, color: AppColors.primary, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Bạn đang ngoại tuyến',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
              ),
              TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.primary,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: () => context.push('/downloads'),
                child: Text(
                  'Truyện đã tải',
                  style: GoogleFonts.plusJakartaSans(fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  const _NavItem({required this.icon, required this.label, required this.active});

  @override
  Widget build(BuildContext context) {
    final color = active ? WebCatalogColors.primary : WebCatalogColors.ink;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(icon, size: 23, color: color),
        const SizedBox(height: 4),
        // Màn hình hẹp (< 360dp): thu nhỏ nhãn thay vì cắt chữ.
        FittedBox(
          fit: BoxFit.scaleDown,
          child: AnimatedDefaultTextStyle(
            duration: ForgeMotion.short,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 12,
              fontWeight: active ? FontWeight.w800 : FontWeight.w600,
              color: color,
            ),
            child: Text(label, maxLines: 1, softWrap: false),
          ),
        ),
      ],
    );
  }
}

/// Đổi tab: nội dung tab mới hiện dần + trượt nhẹ lên. Giữ nguyên trạng thái tab (không dựng lại navigationShell).
class _TabFade extends StatefulWidget {
  final int index;
  final Widget child;
  const _TabFade({required this.index, required this.child});

  @override
  State<_TabFade> createState() => _TabFadeState();
}

class _TabFadeState extends State<_TabFade> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: ForgeMotion.short,
    value: 1,
  );
  late final Animation<double> _curve = CurvedAnimation(parent: _controller, curve: ForgeMotion.enterCurve);

  @override
  void didUpdateWidget(covariant _TabFade oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.index != widget.index && !ForgeMotion.reduced(context)) {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _curve,
      child: SlideTransition(
        position: Tween(begin: const Offset(0, 0.015), end: Offset.zero).animate(_curve),
        child: widget.child,
      ),
    );
  }
}
