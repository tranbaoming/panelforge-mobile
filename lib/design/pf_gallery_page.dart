import 'package:flutter/material.dart';

import 'pf_ui.dart';

/// Trang debug (`/debug/components`, chỉ bản debug) hiển thị toàn bộ component redesign
/// để so trực tiếp với ảnh web trong bộ `mobile-ui-handoff`. Nút mặt trăng đổi sáng / tối ngay trong trang.
class PfGalleryPage extends StatefulWidget {
  const PfGalleryPage({super.key});

  @override
  State<PfGalleryPage> createState() => _PfGalleryPageState();
}

class _PfGalleryPageState extends State<PfGalleryPage> {
  bool _dark = false;
  int _tab = 0;
  int _chip = 0;
  int _segment = 0;
  int _rating = 4;
  bool _toggle = true;
  int _nav = 0;

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: _dark ? PfTheme.dark : PfTheme.light,
      child: Builder(builder: _buildPage),
    );
  }

  Widget _buildPage(BuildContext context) {
    final c = context.pf;
    Widget section(String name, Widget child) => Padding(
      padding: const EdgeInsets.fromLTRB(PfSpace.screenMargin, PfSpace.lg, PfSpace.screenMargin, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [PfGroupLabel(name.toUpperCase()), child],
      ),
    );

    return Scaffold(
      appBar: PfPushedTopBar(
        title: 'Component gallery',
        trailing: IconButton(
          tooltip: 'Đổi sáng / tối',
          icon: Icon(_dark ? Icons.light_mode_rounded : Icons.dark_mode_rounded, color: c.onSurface),
          onPressed: () => setState(() => _dark = !_dark),
        ),
      ),
      bottomNavigationBar: PfBottomNavBar(
        currentIndex: _nav,
        onTap: (i) => setState(() => _nav = i),
        items: const [
          PfNavItem(label: 'Truyện', icon: Icons.menu_book_outlined, selectedIcon: Icons.menu_book_rounded),
          PfNavItem(label: 'Thư viện', icon: Icons.bookmarks_outlined, selectedIcon: Icons.bookmarks_rounded),
          PfNavItem(
            label: 'Ví',
            icon: Icons.account_balance_wallet_outlined,
            selectedIcon: Icons.account_balance_wallet_rounded,
          ),
          PfNavItem(
            label: 'Thông báo',
            icon: Icons.notifications_outlined,
            selectedIcon: Icons.notifications_rounded,
            badgeCount: 3,
          ),
          PfNavItem(label: 'Hồ sơ', icon: Icons.person_outline_rounded, selectedIcon: Icons.person_rounded),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: PfSpace.xxl),
        children: [
          PfRootTopBar(
            actions: [
              PfCircleIconButton(icon: Icons.search_rounded, tooltip: 'Tìm kiếm', onPressed: () {}),
              PfCircleIconButton(
                icon: Icons.notifications_outlined,
                tooltip: 'Thông báo',
                badgeCount: 3,
                onPressed: () {},
              ),
            ],
          ),
          const PfOfflineBanner(),
          section(
            'Chữ',
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Thư viện Ổ Ễ Ậ', style: PfText.pageTitle.copyWith(color: c.onSurface)),
                Text('Bếp Đêm Sài Gòn', style: PfText.featureTitle.copyWith(color: c.onSurface)),
                Text('Tiêu đề mục', style: PfText.headlineLg.copyWith(color: c.onSurface)),
                Text(
                  '50.000 ₫',
                  style: PfText.displayLg.copyWith(color: c.onSurface, fontFeatures: PfText.tabular),
                ),
                Text(
                  'Quán ăn chỉ mở từ nửa đêm, mỗi món ăn kể lại một ký ức.',
                  style: PfText.bodyMd.copyWith(color: c.onSurfaceSecondary),
                ),
                Text('Chương 4 · 7 thg 12, 2026', style: PfText.labelMd.copyWith(color: c.onSurfaceMeta)),
              ],
            ),
          ),
          section(
            'Khung nổi bật',
            PfFeaturePanel(
              cover: const PfCover(title: 'Bếp Đêm Sài Gòn', tilted: true),
              tags: const [PfTag('Hoàn thành'), PfTag.ink('4 chương')],
              title: 'Bếp Đêm Sài Gòn',
              subtitle: 'Studio Bình Minh',
              footer: Row(
                children: [
                  Expanded(
                    child: PfPrimaryButton(label: 'Đọc chương 1', icon: Icons.play_arrow_outlined, onPressed: () {}),
                  ),
                  const SizedBox(width: PfSpace.md),
                  PfOutlineButton(label: 'Lưu', onPressed: () {}),
                ],
              ),
            ),
          ),
          section(
            'Thẻ + tabs + chip + lưới bìa',
            PfCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PfUnderlineTabs(
                    labels: const ['Mới cập nhật', 'Dành cho bạn', 'Xếp hạng'],
                    selectedIndex: _tab,
                    onChanged: (i) => setState(() => _tab = i),
                  ),
                  const SizedBox(height: PfSpace.md),
                  PfChipBar(
                    padding: EdgeInsets.zero,
                    labels: const ['Hôm nay', 'Hôm qua', 'T2', 'T3', 'T4'],
                    selectedIndex: _chip,
                    onChanged: (i) => setState(() => _chip = i),
                  ),
                  const SizedBox(height: PfSpace.md),
                  PfCoverGrid(
                    children: [
                      PfCoverTile(title: 'Tiệm Sửa Ký Ức', subtitle: 'Tập 36', tag: const PfTag.up(), onTap: () {}),
                      PfCoverTile(title: 'Rồng Giấy', subtitle: 'Tập 24', tag: const PfTag.newTag(), onTap: () {}),
                      PfCoverTile(title: 'Đêm Mưa Hạ', subtitle: 'Tập 5', onTap: () {}),
                    ],
                  ),
                ],
              ),
            ),
          ),
          section(
            'Thẻ có tiêu đề',
            PfSectionCard(
              title: 'Phổ biến hôm nay',
              onAction: () {},
              child: SizedBox(
                height: 250,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    for (final t in const ['Tiệm Sửa Ký Ức', 'Rồng Giấy', 'Kiếm Sĩ Tro'])
                      Padding(
                        padding: const EdgeInsets.only(right: PfSpace.md),
                        child: PfCoverTile(
                          width: 120,
                          title: t,
                          titleMaxLines: 1,
                          bottomShade: false,
                          subtitleWidget: const PfRatingText(rating: 4.9),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          section(
            'Danh sách',
            PfDividedCard(
              children: [
                PfSeriesRow(
                  title: 'Tiệm Sửa Ký Ức',
                  tag: const PfTag.up(),
                  meta: 'Lam Thu · Kỳ ảo',
                  detail: const PfRatingText(rating: 4.9, suffix: '1,2 Tr lượt xem'),
                  onTap: () {},
                ),
                PfSeriesRow(
                  title: 'Tiệm Trà Ma',
                  tag: const PfTag.newTag(),
                  meta: 'Hà My · Siêu nhiên',
                  detail: const PfRatingText(rating: 4.7, suffix: '390 N lượt xem'),
                  onTap: () {},
                ),
              ],
            ),
          ),
          section(
            'Nút',
            Wrap(
              spacing: PfSpace.sm,
              runSpacing: PfSpace.sm,
              children: [
                PfPrimaryButton(label: 'Đọc tiếp tập 36', onPressed: () {}),
                PfOutlineButton(label: 'Tiếp tục với Google', onPressed: () {}),
                PfCircleIconButton(icon: Icons.play_arrow_rounded, tooltip: 'Đọc tiếp', filled: true, onPressed: () {}),
                PfIconLabelButton(
                  icon: Icons.notifications_active_outlined,
                  label: 'Theo dõi',
                  active: true,
                  onPressed: () {},
                ),
                PfIconLabelButton(icon: Icons.bookmark_border_rounded, label: 'Đọc sau', onPressed: () {}),
                const PfPrimaryButton(label: 'Đang xử lý', onPressed: null, loading: true),
                const PfPrimaryButton(label: 'Tạo mã QR', onPressed: null),
                PfLinkButton(label: 'Đọc chương mới nhất →', onPressed: () {}),
              ],
            ),
          ),
          section(
            'Công tắc chế độ + chấm sao + tiến độ',
            PfCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  PfSegmented(
                    labels: const ['Thể loại', 'Xếp hạng'],
                    selectedIndex: _segment,
                    onChanged: (i) => setState(() => _segment = i),
                  ),
                  const SizedBox(height: PfSpace.lg),
                  PfStarRatingInput(value: _rating, onChanged: (v) => setState(() => _rating = v)),
                  const SizedBox(height: PfSpace.lg),
                  const PfProgressBar(value: 0.5),
                ],
              ),
            ),
          ),
          section(
            'Cài đặt',
            PfDividedCard(
              children: [
                PfSettingsRow(title: 'Ngôn ngữ đọc mặc định', value: 'VI', onTap: () {}),
                PfSettingsRow.toggle(
                  title: 'Chế độ đọc ban đêm',
                  value: _toggle,
                  onChanged: (v) => setState(() => _toggle = v),
                ),
                PfSettingsRow(title: 'Bảo mật hai lớp (2FA)', onTap: () {}),
                PfSettingsRow(title: 'Đăng xuất', destructive: true, onTap: () {}),
              ],
            ),
          ),
          section(
            'Trạng thái',
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const PfStatusStrip(icon: Icons.hourglass_top_rounded, message: 'Đang chờ thanh toán · còn 14:52'),
                const SizedBox(height: PfSpace.sm),
                const PfStatusStrip(
                  tone: PfTone.success,
                  icon: Icons.check_circle_outline,
                  message: 'Đã mở khoá chương 5',
                ),
                const SizedBox(height: PfSpace.sm),
                const PfStatusStrip(
                  tone: PfTone.error,
                  icon: Icons.error_outline,
                  message: 'Thanh toán không thành công',
                ),
                const SizedBox(height: PfSpace.sm),
                const PfStatusStrip(tone: PfTone.info, icon: Icons.info_outline, message: 'Chương mới ra thứ Bảy'),
                const SizedBox(height: PfSpace.md),
                const TextField(decoration: InputDecoration(hintText: 'Nhập số tiền')),
                const SizedBox(height: PfSpace.md),
                PfMessageCard.loadError(onAction: () {}),
                const SizedBox(height: PfSpace.md),
                const PfCoverGridSkeleton(count: 3),
                const SizedBox(height: PfSpace.md),
                Row(
                  children: [
                    Expanded(
                      child: PfOutlineButton(
                        label: 'Mở sheet',
                        onPressed: () => showPfSheet<void>(
                          context,
                          title: 'Ngôn ngữ đọc',
                          builder: (_) =>
                              const Padding(padding: EdgeInsets.all(PfSpace.xl), child: Text('Nội dung sheet')),
                        ),
                      ),
                    ),
                    const SizedBox(width: PfSpace.sm),
                    Expanded(
                      child: PfOutlineButton(
                        label: 'Hiện toast',
                        onPressed: () => showPfToast(context, 'Đã thêm vào Đọc sau'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
