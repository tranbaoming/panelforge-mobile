import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:panelforge/design/pf_gallery_page.dart';
import 'package:panelforge/design/pf_ui.dart';

Widget _host(Widget child, {bool dark = false}) => MaterialApp(
  theme: PfTheme.light,
  darkTheme: PfTheme.dark,
  themeMode: dark ? ThemeMode.dark : ThemeMode.light,
  home: Scaffold(body: Center(child: child)),
);

void main() {
  testWidgets('PfUnderlineTabs reports taps and marks the selected tab', (tester) async {
    var selected = 0;
    await tester.pumpWidget(
      StatefulBuilder(
        builder: (context, setState) => _host(
          PfUnderlineTabs(
            labels: const ['Mới cập nhật', 'Dành cho bạn', 'Xếp hạng'],
            selectedIndex: selected,
            onChanged: (i) => setState(() => selected = i),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Xếp hạng'));
    await tester.pumpAndSettle();
    expect(selected, 2);
    final xepHang = tester.widget<Text>(find.text('Xếp hạng'));
    final moi = tester.widget<Text>(find.text('Mới cập nhật'));
    expect(xepHang.style!.color, PfColors.light.onSurface);
    expect(moi.style!.color, PfColors.light.onSurfaceMeta);
  });

  testWidgets('PfChipBar selects one chip and shows counts', (tester) async {
    var selected = 0;
    await tester.pumpWidget(
      StatefulBuilder(
        builder: (context, setState) => _host(
          PfChipBar(
            labels: const ['Tất cả', 'Tập mới', 'Giao dịch'],
            counts: const [4, 2, 2],
            selectedIndex: selected,
            onChanged: (i) => setState(() => selected = i),
          ),
        ),
      ),
    );

    expect(find.text('4'), findsOneWidget);
    await tester.tap(find.text('Tập mới'));
    await tester.pumpAndSettle();
    expect(selected, 1);
  });

  testWidgets('PfStarRatingInput picks the tapped star', (tester) async {
    var value = 0;
    await tester.pumpWidget(
      StatefulBuilder(
        builder: (context, setState) =>
            _host(PfStarRatingInput(value: value, onChanged: (v) => setState(() => value = v))),
      ),
    );

    expect(find.byIcon(Icons.star_outline_rounded), findsNWidgets(5));
    await tester.tap(find.bySemanticsLabel('4 sao'));
    await tester.pumpAndSettle();
    expect(value, 4);
    expect(find.byIcon(Icons.star_rounded), findsNWidgets(4));
  });

  testWidgets('PfSettingsRow.toggle flips from the row and from the switch', (tester) async {
    var on = false;
    await tester.pumpWidget(
      StatefulBuilder(
        builder: (context, setState) => _host(
          PfSettingsRow.toggle(title: 'Giữ màn hình sáng', value: on, onChanged: (v) => setState(() => on = v)),
        ),
      ),
    );

    await tester.tap(find.text('Giữ màn hình sáng'));
    await tester.pumpAndSettle();
    expect(on, isTrue);
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(on, isFalse);
  });

  testWidgets('PfBottomNavBar shows the unread badge and switches tabs', (tester) async {
    var index = 0;
    await tester.pumpWidget(
      StatefulBuilder(
        builder: (context, setState) => MaterialApp(
          theme: PfTheme.light,
          home: Scaffold(
            bottomNavigationBar: PfBottomNavBar(
              currentIndex: index,
              onTap: (i) => setState(() => index = i),
              items: const [
                PfNavItem(label: 'Truyện', icon: Icons.menu_book_outlined, selectedIcon: Icons.menu_book),
                PfNavItem(
                  label: 'Thông báo',
                  icon: Icons.notifications_outlined,
                  selectedIcon: Icons.notifications,
                  badgeCount: 3,
                ),
              ],
            ),
          ),
        ),
      ),
    );

    expect(find.text('3'), findsOneWidget);
    expect(find.bySemanticsLabel('Thông báo, 3 chưa đọc'), findsOneWidget);
    await tester.tap(find.text('Thông báo'));
    await tester.pumpAndSettle();
    expect(index, 1);
    expect(find.byIcon(Icons.notifications), findsOneWidget);
  });

  testWidgets('showPfSheet opens a titled sheet that closes from the close button', (tester) async {
    await tester.pumpWidget(
      _host(
        Builder(
          builder: (context) => TextButton(
            onPressed: () => showPfSheet<void>(context, title: 'Ngôn ngữ đọc', builder: (_) => const Text('VI')),
            child: const Text('open'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Ngôn ngữ đọc'), findsOneWidget);
    await tester.tap(find.byTooltip('Đóng'));
    await tester.pumpAndSettle();
    expect(find.text('Ngôn ngữ đọc'), findsNothing);
  });

  testWidgets('PfMessageCard.loadError shows retry', (tester) async {
    var retried = false;
    await tester.pumpWidget(_host(PfMessageCard.loadError(onAction: () => retried = true)));
    expect(find.text('Không tải được dữ liệu'), findsOneWidget);
    await tester.tap(find.text('Thử lại'));
    expect(retried, isTrue);
  });

  testWidgets('PfCover falls back to the title initial without an image', (tester) async {
    await tester.pumpWidget(
      _host(
        const SizedBox(
          width: 90,
          child: PfCover(title: 'rồng giấy', tag: PfTag.newTag()),
        ),
      ),
    );
    expect(find.text('R'), findsOneWidget);
    expect(find.text('MỚI'), findsOneWidget);
  });

  testWidgets('component gallery renders in light and dark without errors', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MaterialApp(theme: PfTheme.light, home: const PfGalleryPage()));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Component gallery'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byTooltip('Đổi sáng / tối'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
    await tester.drag(find.byType(ListView).first, const Offset(0, -2000));
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
  });
}
