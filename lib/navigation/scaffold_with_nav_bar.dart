import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/auto_download_service.dart';
import 'package:go_router/go_router.dart';
import '../design/pf_ui.dart';
import '../providers/connectivity_provider.dart';
import '../providers/notification_providers.dart';
import '../widgets/motion.dart';

/// Vỏ 5 tab của redesign: Truyện / Thư viện / Ví / Thông báo / Hồ sơ (thứ tự trùng nhánh trong `app_router.dart`).
/// Mất mạng thì hiện dải "Đang ngoại tuyến" kèm lối tới truyện đã tải.
class ScaffoldWithNavBar extends ConsumerWidget {
  final StatefulNavigationShell navigationShell;

  const ScaffoldWithNavBar({super.key, required this.navigationShell});

  static const tabLabels = ['Truyện', 'Thư viện', 'Ví', 'Thông báo', 'Hồ sơ'];

  void _onTap(int index) {
    navigationShell.goBranch(index, initialLocation: index == navigationShell.currentIndex);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = navigationShell.currentIndex;
    final isOffline = ref.watch(isOfflineProvider).asData?.value ?? false;
    final unread = ref.watch(bellBadgeCountProvider);
    ref.watch(autoDownloadProvider);

    return Scaffold(
      body: Column(
        children: [
          if (isOffline)
            ColoredBox(
              color: PfColors.warningContainer,
              child: SafeArea(
                bottom: false,
                child: PfOfflineBanner(actionLabel: 'Truyện đã tải', onAction: () => context.push('/downloads')),
              ),
            ),
          Expanded(
            child: MediaQuery.removePadding(
              context: context,
              removeTop: isOffline,
              child: _TabFade(index: current, child: navigationShell),
            ),
          ),
        ],
      ),
      bottomNavigationBar: PfBottomNavBar(
        currentIndex: current,
        onTap: _onTap,
        items: [
          const PfNavItem(label: 'Truyện', icon: Icons.menu_book_outlined, selectedIcon: Icons.menu_book_rounded),
          const PfNavItem(label: 'Thư viện', icon: Icons.bookmarks_outlined, selectedIcon: Icons.bookmarks_rounded),
          const PfNavItem(
            label: 'Ví',
            icon: Icons.account_balance_wallet_outlined,
            selectedIcon: Icons.account_balance_wallet_rounded,
          ),
          PfNavItem(
            label: 'Thông báo',
            icon: Icons.notifications_outlined,
            selectedIcon: Icons.notifications_rounded,
            badgeCount: unread,
          ),
          const PfNavItem(label: 'Hồ sơ', icon: Icons.person_outline_rounded, selectedIcon: Icons.person_rounded),
        ],
      ),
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
  late final AnimationController _controller = AnimationController(vsync: this, duration: ForgeMotion.short, value: 1);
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
