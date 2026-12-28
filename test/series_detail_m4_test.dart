import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:panelforge/design/pf_ui.dart';
import 'package:panelforge/models/api_dtos.dart';
import 'package:panelforge/models/comic_model.dart';
import 'package:panelforge/providers/api_providers.dart';
import 'package:panelforge/screens/explore/series_detail_page.dart';
import 'package:panelforge/services/catalog_service.dart';
import 'package:panelforge/services/preferences_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _now = DateTime.utc(2026, 12, 18, 12);

/// 3 tập: 1 miễn phí, 2 đã mua (VI), 3 khóa 5.000đ (VI) / 6.000đ (EN); JA chỉ có tập 1 miễn phí.
Map<String, dynamic> _ch(int n, {required bool locked, required bool unlocked, DateTime? at}) => {
  'id': 'ch-$n',
  'chapterNumber': n,
  'title': 'Tên $n',
  'publishedAt': (at ?? DateTime.utc(2026, 12, n)).toIso8601String(),
  'isLocked': locked,
  'isUnlocked': unlocked,
  'priceVnd': locked ? 5000 : 0,
  'languages': [
    {'language': 'vi', 'priceVnd': locked ? 5000 : 0, 'isUnlocked': unlocked},
    {'language': 'en', 'priceVnd': locked ? 6000 : 0, 'isUnlocked': !locked},
    if (n == 1) {'language': 'ja'},
  ],
};

class _FakeCatalog extends CatalogService {
  final detailLangs = <String?>[];
  final rated = <int>[];
  final savedLanguages = <String>[];

  @override
  Future<PublicSeriesDetailDto> getSeriesDetail(String seriesId, {String? lang}) async {
    detailLangs.add(lang);
    return PublicSeriesDetailDto.fromJson({
      'id': seriesId,
      'title': 'Tiệm Sửa Ký Ức',
      'studioName': 'Lam Thu',
      'synopsis': 'Ở góc phố cũ cuối hẻm đèn lồng, tiệm sửa đồng hồ của Kiên thực chất nhận vá lại ký ức.',
      'genre': 'Siêu nhiên',
      'format': 'Webtoon',
      'readingDirection': 'TopToBottom',
      'viewCount': 1200000,
      'ratingAverage': 4.8,
      'ratingCount': 12430,
      'originalLanguage': 'vi',
      'chapters': [
        _ch(1, locked: false, unlocked: true),
        _ch(2, locked: true, unlocked: true),
        _ch(3, locked: true, unlocked: false, at: DateTime.utc(2026, 12, 17)),
      ],
    });
  }

  @override
  Future<({double average, int count})> rateSeries(String seriesId, int stars, {String? lang}) async {
    rated.add(stars);
    return (average: 4.7, count: 12431);
  }

  @override
  Future<void> updatePreferredReadingLanguage(String languageCode) async => savedLanguages.add(languageCode);
}

class _Authed extends AuthNotifier {
  @override
  AuthState build() => const AuthState(
    role: MobileAuthRole.reader,
    user: AuthUser(id: 'u1', email: 'r@panelforge.com', fullName: 'Reader', isActive: true, role: 'User'),
  );
}

Future<_FakeCatalog> _pump(WidgetTester tester, {bool signedIn = true}) async {
  tester.view.physicalSize = const Size(1170, 2532 * 2);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final catalog = _FakeCatalog();
  final router = GoRouter(
    initialLocation: '/series/s1',
    routes: [
      GoRoute(path: '/', builder: (_, _) => const Text('home')),
      GoRoute(
        path: '/series/:id',
        builder: (_, s) => SeriesDetailPage(seriesId: s.pathParameters['id']!, now: _now),
      ),
      GoRoute(
        path: '/reader/:id',
        builder: (_, s) => Text('reader ${s.uri.queryParameters['chapterId']} ${s.uri.queryParameters['lang']}'),
      ),
      GoRoute(path: '/login', builder: (_, _) => const Text('login')),
    ],
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        catalogServiceProvider.overrideWithValue(catalog),
        if (signedIn) authStateProvider.overrideWith(_Authed.new),
      ],
      child: MaterialApp.router(theme: PfTheme.light, routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
  return catalog;
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await PreferencesService.init();
  });

  test('seriesEditions lists published editions, original first, with paid start and price', () {
    final dto = PublicSeriesDetailDto.fromJson({
      'id': 's',
      'title': 't',
      'chapters': [_ch(1, locked: false, unlocked: true), _ch(3, locked: true, unlocked: false)],
    });
    final chapters = SeriesItem.fromPublicDetailDto(dto).chapters;
    final eds = seriesEditions(chapters, originalLanguage: 'vi');
    expect(eds.map((e) => e.language), ['vi', 'en', 'ja']);
    expect(eds[0].description, 'Bản gốc · Trả phí từ tập 3 · 5.000đ/tập');
    expect(eds[1].description, 'Trả phí từ tập 3 · 6.000đ/tập');
    expect(eds[2].description, 'Miễn phí');
  });

  testWidgets('header, library tiles, CTA and episode states follow the API', (tester) async {
    await _pump(tester);

    expect(find.text('Tiệm Sửa Ký Ức'), findsOneWidget);
    expect(find.text('Lam Thu'), findsOneWidget);
    expect(find.text('Đang ra'), findsOneWidget);
    for (final info in ['Siêu nhiên', 'Webtoon', '17/12/2026']) {
      expect(find.text(info), findsWidgets);
    }
    expect(find.text('4,8 (12.430)'), findsOneWidget);
    expect(find.text('1,2 Tr lượt xem'), findsOneWidget);
    expect(find.text('Đọc từ tập 1'), findsOneWidget);
    expect(find.text('3 tập'), findsOneWidget);

    final ep3 = find.byKey(const ValueKey('episode-ch-3'));
    expect(find.descendant(of: ep3, matching: find.text('Tập 3 - Tên 3')), findsOneWidget);
    expect(find.descendant(of: ep3, matching: find.text('5.000đ')), findsOneWidget);
    expect(find.descendant(of: ep3, matching: find.text('UP')), findsOneWidget);
    expect(
      find.descendant(of: find.byKey(const ValueKey('episode-ch-2')), matching: find.text('Đã mua')),
      findsOneWidget,
    );
    final ep1 = find.byKey(const ValueKey('episode-ch-1'));
    expect(find.descendant(of: ep1, matching: find.text('Đã mua')), findsNothing);
    expect(find.descendant(of: ep1, matching: find.textContaining('đ')), findsNothing);
    expect(find.descendant(of: ep1, matching: find.text('Miễn phí')), findsOneWidget);
    // Mới nhất trước.
    expect(tester.getTopLeft(ep3).dy, lessThan(tester.getTopLeft(ep1).dy));
    await tester.tap(find.text('Mới nhất'));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(ep1).dy, lessThan(tester.getTopLeft(ep3).dy));

    await tester.tap(find.byKey(const ValueKey('library-Theo dõi')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('library-Đọc sau')));
    await tester.pumpAndSettle();
    expect(PreferencesService.isFollowing('s1'), isTrue);
    expect(PreferencesService.isBookmarked('s1'), isTrue);
    expect(PreferencesService.isFavorite('s1'), isFalse);
  });

  testWidgets('continue CTA resumes the last read episode', (tester) async {
    await PreferencesService.saveReadingProgress(
      ReadingHistoryEntry(
        seriesId: 's1',
        seriesTitle: 'Tiệm Sửa Ký Ức',
        chapterId: 'ch-2',
        chapterNumber: 2,
        lastPageNumber: 7,
        totalPages: 20,
        readAt: DateTime(2026, 12, 17),
        language: 'vi',
      ),
    );
    await _pump(tester);
    expect(find.text('Đọc tiếp tập 2'), findsOneWidget);
    expect(find.textContaining('Đang đọc · trang 7'), findsOneWidget);

    await tester.tap(find.text('Đọc tiếp tập 2'));
    await tester.pumpAndSettle();
    expect(find.text('reader ch-2 vi'), findsOneWidget);
  });

  testWidgets('language sheet switches edition, saves it to the account and reloads', (tester) async {
    final catalog = await _pump(tester);
    expect(find.text('Đọc bằng [VI] Tiếng Việt'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('series-language')));
    await tester.pumpAndSettle();
    expect(find.text('Ngôn ngữ đọc'), findsOneWidget);
    expect(find.text('Bản gốc · Trả phí từ tập 2 · 5.000đ/tập'), findsOneWidget);
    expect(find.text('Trả phí từ tập 2 · 6.000đ/tập'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('edition-en')));
    await tester.pumpAndSettle();
    expect(PreferencesService.getContentLanguage(), 'en');
    expect(catalog.savedLanguages, ['en']);
    expect(catalog.detailLangs.last, 'en');
    expect(find.text('Đọc bằng [EN] English'), findsOneWidget);
    // Bản EN: tập 3 giá 6.000đ, tập 2 chưa mua ở EN.
    expect(
      find.descendant(of: find.byKey(const ValueKey('episode-ch-3')), matching: find.text('6.000đ')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: find.byKey(const ValueKey('episode-ch-2')), matching: find.text('6.000đ')),
      findsOneWidget,
    );
  });

  testWidgets('rating stars send the score and update the header average', (tester) async {
    final catalog = await _pump(tester);
    await tester.tap(
      find.descendant(of: find.byKey(const ValueKey('series-rating')), matching: find.bySemanticsLabel('4 sao')),
    );
    await tester.pumpAndSettle();
    expect(catalog.rated, [4]);
    expect(find.text('4,7 (12.431)'), findsOneWidget);
  });

  testWidgets('guest language change is not sent to the account', (tester) async {
    final catalog = await _pump(tester, signedIn: false);
    await tester.tap(find.byKey(const ValueKey('series-language')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('edition-ja')));
    await tester.pumpAndSettle();
    expect(catalog.savedLanguages, isEmpty);
    expect(PreferencesService.getContentLanguage(), 'ja');
  });
}

/// Cho test chụp màn hình.
CatalogService m4CatalogForShots() => _FakeCatalog();
