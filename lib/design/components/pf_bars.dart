import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../pf_tokens.dart';
import 'pf_buttons.dart';
import 'pf_comic.dart';

/// Logo: chữ P khối mực và cam + chữ "PanelForge" một màu.
class PfBrandLogo extends StatelessWidget {
  const PfBrandLogo({super.key, this.onStage = false});

  /// Logo trắng trên nền stage (M14).
  final bool onStage;

  @override
  Widget build(BuildContext context) {
    final ink = onStage ? PfColors.onStage : context.pf.penText;
    return Semantics(
      label: 'PanelForge',
      child: ExcludeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            PfLogoMark(ink: ink),
            const SizedBox(width: PfSpace.sm),
            Text('PanelForge', style: PfText.brandLogo.copyWith(color: ink)),
          ],
        ),
      ),
    );
  }
}

/// Top bar của màn gốc trong tab (56px, nền thẻ, hairline dưới): logo + nút tròn bên phải.
class PfRootTopBar extends StatelessWidget implements PreferredSizeWidget {
  const PfRootTopBar({super.key, this.title, this.actions = const []});

  /// Không có [title] thì hiện logo.
  final String? title;
  final List<Widget> actions;

  @override
  Size get preferredSize => const Size.fromHeight(PfSpace.topBar);

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    return Material(
      color: c.surfaceContainer,
      child: SafeArea(
        bottom: false,
        child: Container(
          height: PfSpace.topBar,
          padding: const EdgeInsets.symmetric(horizontal: PfSpace.screenMargin),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: c.outline)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: title == null
                      ? const FittedBox(fit: BoxFit.scaleDown, child: PfBrandLogo())
                      : FittedBox(
                          // Cỡ 44 chạm mép thanh 56px ở chữ có hai dấu (Ệ, Ổ) nên dùng 36.
                          // Thanh cao cố định: máy hẹp hoặc cỡ chữ lớn thì thu tiêu đề lại thay vì cắt dấu.
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            title!,
                            maxLines: 1,
                            style: PfText.pageTitle.copyWith(fontSize: 36, color: c.onSurface),
                          ),
                        ),
                ),
              ),
              for (var i = 0; i < actions.length; i++) ...[if (i > 0) const SizedBox(width: PfSpace.xs), actions[i]],
            ],
          ),
        ),
      ),
    );
  }
}

/// Top bar của màn được push: chevron quay lại, tiêu đề giữa, ô phải tùy chọn.
class PfPushedTopBar extends StatelessWidget implements PreferredSizeWidget {
  const PfPushedTopBar({super.key, required this.title, this.trailing, this.onBack, this.bottom});

  final String title;
  final Widget? trailing;
  final VoidCallback? onBack;

  /// Khối dính dưới thanh (ví dụ tab thứ trong M17).
  final PreferredSizeWidget? bottom;

  @override
  Size get preferredSize => Size.fromHeight(PfSpace.topBar + (bottom?.preferredSize.height ?? 0));

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    return Material(
      color: c.surfaceContainer,
      child: SafeArea(
        bottom: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              height: PfSpace.topBar,
              padding: const EdgeInsets.symmetric(horizontal: PfSpace.sm),
              decoration: bottom == null
                  ? BoxDecoration(
                      border: Border(bottom: BorderSide(color: c.outline)),
                    )
                  : null,
              child: Row(
                children: [
                  PfBackButton(onPressed: onBack),
                  Expanded(
                    child: Text(
                      title,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: PfText.titleMd.copyWith(color: c.onSurface),
                    ),
                  ),
                  SizedBox(width: 44, height: 44, child: trailing),
                ],
              ),
            ),
            if (bottom != null)
              DecoratedBox(
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: c.outline)),
                ),
                child: bottom,
              ),
          ],
        ),
      ),
    );
  }
}

/// Nút chevron quay lại 44px.
class PfBackButton extends StatelessWidget {
  const PfBackButton({super.key, this.onPressed, this.color});

  final VoidCallback? onPressed;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 44,
      height: 44,
      child: IconButton(
        tooltip: 'Quay lại',
        padding: EdgeInsets.zero,
        icon: Icon(Icons.chevron_left_rounded, size: 28, color: color ?? context.pf.onSurface),
        onPressed: onPressed ?? () => _back(context),
      ),
    );
  }
}

/// Quay lại; trang mở thẳng (deep link) không còn gì để pop thì về Trang chủ.
void _back(BuildContext context) {
  final router = GoRouter.maybeOf(context);
  if (router == null) {
    Navigator.of(context).maybePop();
  } else if (router.canPop()) {
    router.pop();
  } else {
    router.go('/');
  }
}

/// Một mục của thanh tab dưới.
class PfNavItem {
  const PfNavItem({required this.label, required this.icon, required this.selectedIcon, this.badgeCount = 0});

  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final int badgeCount;
}

/// Thanh tab dưới 64px + safe area: vạch cam 3px ở mép trên, rộng hết ô của tab đang mở.
class PfBottomNavBar extends StatelessWidget {
  const PfBottomNavBar({super.key, required this.items, required this.currentIndex, required this.onTap});

  final List<PfNavItem> items;
  final int currentIndex;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    return Material(
      color: c.surfaceContainer,
      child: Container(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: c.outline)),
        ),
        child: SafeArea(
          top: false,
          minimum: const EdgeInsets.only(bottom: PfSpace.xs),
          child: SizedBox(
            height: PfSpace.bottomBar,
            child: Row(
              children: [
                for (var i = 0; i < items.length; i++)
                  Expanded(
                    child: _NavButton(item: items[i], selected: i == currentIndex, onTap: () => onTap(i)),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NavButton extends StatelessWidget {
  const _NavButton({required this.item, required this.selected, required this.onTap});

  final PfNavItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    final color = selected ? c.accentText : (c.isDark ? c.onSurfaceMeta : c.penText);
    final badge = item.badgeCount > 0 ? (item.badgeCount > 99 ? '99+' : '${item.badgeCount}') : null;
    return Semantics(
      button: true,
      selected: selected,
      label: badge == null ? item.label : '${item.label}, $badge chưa đọc',
      child: Tooltip(
        message: item.label,
        child: InkResponse(
          onTap: onTap,
          containedInkWell: true,
          highlightShape: BoxShape.rectangle,
          child: ExcludeSemantics(
            child: Stack(
              alignment: Alignment.center,
              children: [
                if (selected) Positioned(top: 0, left: 0, right: 0, child: Container(height: 3, color: c.marker)),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Icon(selected ? item.selectedIcon : item.icon, size: 24, color: color),
                        if (badge != null)
                          Positioned(top: -4, right: -8, child: PfCountBadge(label: badge, small: true)),
                      ],
                    ),
                    const SizedBox(height: 2),
                    // Cỡ chữ hệ thống lớn hoặc máy hẹp: thu nhãn lại thay vì xuống dòng và tràn thanh.
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(item.label, maxLines: 1, style: PfText.labelSm.copyWith(color: color)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
