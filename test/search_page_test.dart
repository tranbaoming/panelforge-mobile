import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:panelforge/design/pf_ui.dart';
import 'package:panelforge/models/comic_model.dart';
import 'package:panelforge/screens/explore/search_page.dart';
import 'package:panelforge/services/preferences_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _now = DateTime(2026, 12, 16);

SeriesItem _series(
  String id,
  String title,
  String studio, {
  String genre = 'Kỳ ảo',
  int views = 0,
  DateTime? created,
}) => SeriesItem(
  id: id,
  title: title,
  author: studio,
  artist: studio,
  format: ComicFormat.webtoon,
  coverGradientStart: '',
  coverGradientEnd: '',
  synopsisQuote: '',
  fullSynopsis: '',
  views: views,
  readProgressChapter: 0,
  totalChapters: 7,
  genres: [genre],
  chapters: const [],
  editorialNote: '',
  createdAt: created ?? DateTime(2025),
);

final _catalog = [
  _series('s1', 'Tiệm Sửa Ký Ức', 'Lam Thu', views: 900),
  _series('s2', 'Rồng Giấy', 'Minh Khôi', views: 500, created: DateTime(2026, 12, 10)),
  _series('s3', 'Kiếm Sĩ Tro', 'Lam Thu', genre: 'Hành động', views: 300),
  for (var i = 4; i <= 10; i++) _series('s$i', 'Truyện số $i', 'Studio $i', views: 100 - i),
];

Widget _app() {
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => SearchPage(loadCatalog: () async => _catalog, now: _now),
      ),
      GoRoute(path: '/series/:id', builder: (_, state) => Text('detail ${state.pathParameters['id']}')),
    ],
  );
  return MaterialApp.router(theme: PfTheme.light, routerConfig: router);
}

Future<void> _type(WidgetTester tester, String text) async {
  await tester.enterText(find.byKey(const ValueKey('search-field')), text);
  await tester.pumpAndSettle();
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await PreferencesService.init();
  });

  test('foldVietnamese drops diacritics and case', () {
    expect(foldVietnamese('Kiếm Sĩ TRO'), 'kiem si tro');
    expect(foldVietnamese('Đêm'), 'dem');
  });

  test('searchSeries matches title, studio and genre, most viewed first', () {
    expect(searchSeries(_catalog, 'lam thu').map((s) => s.id), ['s1', 's3']);
    expect(searchSeries(_catalog, 'hanh dong').map((s) => s.id), ['s3']);
    expect(searchSeries(_catalog, '  '), isEmpty);
  });

  testWidgets('empty query shows Thịnh hành top 8 by views with tags, no recent card', (tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    expect(find.text('Tìm truyện, tác giả…'), findsOneWidget);
    expect(find.text('Tìm gần đây'), findsNothing);
    expect(find.text('Thịnh hành'), findsOneWidget);
    expect(find.byKey(const ValueKey('trending-s1')), findsOneWidget);
    expect(find.byKey(const ValueKey('trending-s8')), findsOneWidget);
    expect(find.byKey(const ValueKey('trending-s9')), findsNothing);
    expect(find.text('MỚI'), findsOneWidget);
    expect(tester.getTopLeft(find.text('Tiệm Sửa Ký Ức')).dy, lessThan(tester.getTopLeft(find.text('Rồng Giấy')).dy));
  });

  testWidgets('filters as the user types, without diacritics, and opens the detail', (tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    await _type(tester, 'kiem');
    expect(find.text('1 kết quả'), findsOneWidget);
    expect(find.byKey(const ValueKey('result-s3')), findsOneWidget);
    expect(find.text('Thịnh hành'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('result-s3')));
    await tester.pumpAndSettle();
    expect(find.text('detail s3'), findsOneWidget);
    expect(PreferencesService.getRecentSearches(), ['kiem']);
  });

  testWidgets('shows the not-found card and the clear button resets the query', (tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    await _type(tester, 'zzz');
    expect(find.text('Không tìm thấy truyện phù hợp'), findsOneWidget);

    await tester.tap(find.byTooltip('Xóa từ khóa'));
    await tester.pumpAndSettle();
    expect(find.text('Thịnh hành'), findsOneWidget);
  });

  testWidgets('recent searches are saved on submit, reusable and removable one by one', (tester) async {
    await PreferencesService.addRecentSearch('Lam Thu');
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    await _type(tester, 'rồng giấy');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(PreferencesService.getRecentSearches(), ['rồng giấy', 'Lam Thu']);

    await tester.tap(find.byTooltip('Xóa từ khóa'));
    await tester.pumpAndSettle();
    expect(find.text('Tìm gần đây'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('recent-Lam Thu')));
    await tester.pumpAndSettle();
    expect(find.text('2 kết quả'), findsOneWidget);

    await tester.tap(find.byTooltip('Xóa từ khóa'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Xóa rồng giấy'));
    await tester.pumpAndSettle();
    expect(PreferencesService.getRecentSearches(), ['Lam Thu']);
    expect(find.byKey(const ValueKey('recent-rồng giấy')), findsNothing);
  });

  testWidgets('load error shows retry card', (tester) async {
    var calls = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: PfTheme.light,
        home: SearchPage(
          loadCatalog: () async {
            calls++;
            if (calls == 1) throw Exception('offline');
            return _catalog;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Không tải được dữ liệu'), findsOneWidget);
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(find.text('Thịnh hành'), findsOneWidget);
  });
}
