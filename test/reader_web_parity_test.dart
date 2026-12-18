import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:panelforge/models/api_dtos.dart';
import 'package:panelforge/models/comic_model.dart';
import 'package:panelforge/navigation/app_router.dart';
import 'package:panelforge/navigation/read_guard.dart';
import 'package:panelforge/providers/api_providers.dart';
import 'package:panelforge/models/ranking_models.dart';
import 'package:panelforge/providers/catalog_providers.dart';
import 'package:panelforge/screens/reader/comic_reader_page.dart';
import 'package:panelforge/services/api_client.dart';
import 'package:panelforge/services/catalog_service.dart';
import 'package:panelforge/services/preferences_service.dart';
import 'package:panelforge/services/read_heartbeat_tracker.dart';
import 'package:panelforge/widgets/adaptive_webtoon_view.dart';
import 'package:panelforge/widgets/interactive_scrubber.dart';
import 'package:panelforge/widgets/vertical_page_slider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Bộ 2 chương, mỗi chương 3 trang, miễn phí.
class _FakeCatalog extends CatalogService {
  _FakeCatalog({
    this.tallManga = false,
    this.paidSecondChapter = false,
    this.hasPaidPreview = false,
    this.editionError,
  });

  /// Bộ manga RTL có ảnh trang thật (ảnh dọc) — dùng cho test tràn khung.
  final bool tallManga;
  final bool paidSecondChapter;
  final bool hasPaidPreview;
  final String? editionError;

  final readRequests = <String>[];
  final readEditions = <(String, String?)>[];
  final recordedViews = <String>[];

  Map<String, dynamic> _chapter(int n) => {
    'id': 'ch-$n',
    'chapterNumber': n,
    'title': 'Chương $n',
    'publishedAt': '2026-11-01T00:00:00Z',
    'isLocked': paidSecondChapter && n == 2,
    'isUnlocked': !paidSecondChapter || n != 2,
    'priceVnd': paidSecondChapter && n == 2 ? 5000 : 0,
    'languages': [
      {
        'language': 'vi',
        'priceVnd': paidSecondChapter && n == 2 ? 5000 : 0,
        'isUnlocked': !paidSecondChapter || n != 2,
      },
      if (!paidSecondChapter) {'language': 'ja'},
    ],
  };

  @override
  Future<PublicSeriesDetailDto> getSeriesDetail(String seriesId, {String? lang}) async =>
      PublicSeriesDetailDto.fromJson({
        'id': seriesId,
        'title': 'Bộ test',
        'studioName': 'Studio',
        'synopsis': '',
        'genre': 'Action',
        'format': tallManga ? 'Manga' : 'Comic',
        'readingDirection': tallManga ? 'RightToLeft' : 'LeftToRight',
        'chapters': [_chapter(1), _chapter(2)],
      });

  @override
  Future<PublicChapterReadDto> readChapter(String chapterId, {String? lang}) async {
    readRequests.add(chapterId);
    readEditions.add((chapterId, lang));
    if (chapterId == 'ch-1' && lang == 'ja' && editionError != null) {
      throw ApiException('Không tìm thấy ấn bản.', statusCode: 404, data: {'code': editionError});
    }
    final n = chapterId == 'ch-2' ? 2 : 1;
    return PublicChapterReadDto.fromJson({
      ..._chapter(n),
      'id': chapterId,
      'seriesId': 's1',
      'seriesTitle': 'Bộ test',
      'language': lang ?? 'vi',
      'readingDirection': tallManga ? 'RightToLeft' : 'LeftToRight',
      'pages': [
        for (var p = 1; p <= 3; p++)
          {
            'id': 'p$p',
            'pageNumber': p,
            'isLocked': false,
            if (hasPaidPreview && n == 2 && p == 1) 'isPreview': true,
            if (tallManga || (hasPaidPreview && n == 2)) 'imageUrl': '/img/p$p',
          },
      ],
    });
  }

  @override
  Future<void> recordChapterView(String chapterId, {String? lang}) async => recordedViews.add(chapterId);

  @override
  Future<void> sendReadHeartbeat(String chapterId, ReadHeartbeat beat) async {}

  @override
  Future<List<ContentLanguageDto>> getContentLanguages() async => [];

  @override
  Future<({double average, int count, int? mine})> getChapterRating(String chapterId) async =>
      (average: 0.0, count: 0, mine: null);
}

Future<_FakeCatalog> _openReader(
  WidgetTester tester, {
  bool paidSecondChapter = false,
  bool hasPaidPreview = false,
}) async {
  final catalog = _FakeCatalog(paidSecondChapter: paidSecondChapter, hasPaidPreview: hasPaidPreview);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [catalogServiceProvider.overrideWithValue(catalog)],
      child: const MaterialApp(
        home: ComicReaderPage(seriesId: 's1', chapterId: 'ch-1'),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return catalog;
}

/// Trang hiện tại lấy từ tiến độ đọc đã lưu.
int _page(WidgetTester tester) => PreferencesService.getReadingHistoryFor('s1')?.lastPageNumber ?? 0;

Future<void> _scrollPastLastPage(WidgetTester tester) async {
  await tester.sendKeyEvent(LogicalKeyboardKey.end);
  await tester.pumpAndSettle();
  await tester.drag(find.byType(AdaptiveWebtoonView), const Offset(0, -550));
  await tester.pumpAndSettle();
}

SeriesItem _series(String id, {int day = 0, int week = 0, int month = 0, DateTime? updated}) => SeriesItem(
  id: id,
  title: id,
  author: 'Studio',
  artist: '',
  format: ComicFormat.comic,
  coverGradientStart: '',
  coverGradientEnd: '',
  synopsisQuote: '',
  fullSynopsis: '',
  views: 0,
  viewsLast1Day: day,
  viewsLast7Days: week,
  viewsLast30Days: month,
  readProgressChapter: 0,
  totalChapters: 1,
  genres: const [],
  chapters: const [],
  editorialNote: '',
  latestPublishedAt: updated,
);

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await PreferencesService.init();
  });

  testWidgets('reader only scrolls, even with older flip and auto-next preferences', (tester) async {
    await PreferencesService.saveReaderSeriesSettings('s1', const ReaderSeriesSettings(readingMode: 'rtl'));
    await PreferencesService.setAutoNextChapter(true);
    await _openReader(tester);
    expect(find.byType(AdaptiveWebtoonView), findsOneWidget);
    expect(find.byType(InteractiveScrubber), findsNothing);
    expect(find.byType(VerticalPageScrubber), findsNothing);
    // Thanh dưới M5 chỉ có thanh tiến độ trang, không có bộ lật trang.
    expect(find.byType(Slider), findsOneWidget);
    expect(find.byKey(const ValueKey('reader-page-slider')), findsOneWidget);
    expect(find.text('Hết tập 1').hitTestable(), findsNothing);

    await tester.drag(find.byType(AdaptiveWebtoonView), const Offset(0, -450));
    await tester.pumpAndSettle();
    expect(_page(tester), greaterThan(1));
    await _scrollPastLastPage(tester);
    expect(_page(tester), 3);
    await tester.pump(const Duration(seconds: 4));
    expect(find.text('Hết tập 1').hitTestable(), findsOneWidget);
    expect(find.byTooltip('1 sao').hitTestable(), findsOneWidget);
    await tester.fling(find.byType(AdaptiveWebtoonView), const Offset(0, 6000), 4000);
    await tester.pumpAndSettle();
    expect(_page(tester), 1);
  });

  testWidgets('resume uses the saved edition and opens its saved page', (tester) async {
    await PreferencesService.saveReadingProgress(
      ReadingHistoryEntry(
        seriesId: 's1',
        seriesTitle: 'Bộ test',
        chapterId: 'ch-1',
        chapterNumber: 1,
        lastPageNumber: 2,
        totalPages: 3,
        language: 'ja',
        readAt: DateTime(2026, 12, 11),
      ),
    );
    final catalog = await _openReader(tester);
    expect(catalog.readRequests, ['ch-1']);
    expect(tester.widget<AdaptiveWebtoonView>(find.byType(AdaptiveWebtoonView)).initialPage, 2);
    expect(PreferencesService.getReadingHistoryFor('s1')?.language, 'ja');
  });

  testWidgets('a guest reads a free chapter and must sign in for the paid next chapter', (tester) async {
    final catalog = await _openReader(tester, paidSecondChapter: true);
    expect(find.byType(AdaptiveWebtoonView), findsOneWidget);
    expect(catalog.recordedViews, ['ch-1']);
    expect(_page(tester), 1);

    await _scrollPastLastPage(tester);
    expect(find.textContaining('Mở khóa tập 2'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('end-card-next')));
    await tester.pumpAndSettle();

    expect(catalog.readRequests, ['ch-1', 'ch-2']);
    expect(find.text('Đăng nhập để mở khóa Chương 2.'), findsOneWidget);
    expect(find.byType(AdaptiveWebtoonView), findsNothing);
    expect(catalog.recordedViews, ['ch-1']);
    expect(PreferencesService.getReadingHistoryFor('s1')?.chapterId, 'ch-1');
  });

  testWidgets('changing the Reader URL opens the new chapter and rechecks its access', (tester) async {
    final catalog = _FakeCatalog(paidSecondChapter: true);
    final container = ProviderContainer(overrides: [catalogServiceProvider.overrideWithValue(catalog)]);
    addTearDown(container.dispose);
    final router = container.read(appRouterProvider);
    router.go(readerPath('s1', 'ch-1'));
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(AdaptiveWebtoonView), findsOneWidget);

    router.go(readerPath('s1', 'ch-2', language: 'vi'));
    await tester.pumpAndSettle();

    expect(catalog.readRequests, ['ch-1', 'ch-2']);
    expect(find.text('Đăng nhập để mở khóa Chương 2.'), findsOneWidget);
    expect(find.byType(AdaptiveWebtoonView), findsNothing);
  });

  testWidgets('the visible reader route is reported while its series remains on the stack', (tester) async {
    final catalog = _FakeCatalog();
    final container = ProviderContainer(overrides: [catalogServiceProvider.overrideWithValue(catalog)]);
    addTearDown(container.dispose);
    final router = container.read(appRouterProvider);
    final seriesLocation = Uri.parse('/series/s1');
    final firstLocation = Uri.parse(readerPath('s1', 'ch-1', language: 'ja'));
    final nextLocation = Uri.parse(readerPath('s1', 'ch-2', language: 'ja'));
    router.go(seriesLocation.toString());
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(routerConfig: container.read(appRouterConfigProvider)),
      ),
    );
    await tester.pumpAndSettle();

    router.push<void>(firstLocation.toString());
    await tester.pumpAndSettle();
    final config = container.read(appRouterConfigProvider);
    final parser = config.routeInformationParser!;
    expect(parser.restoreRouteInformation(router.routerDelegate.currentConfiguration)?.uri, firstLocation);

    final readerContext = tester.element(find.byType(ComicReaderPage));
    Router.neglect(readerContext, () => readerContext.replace(nextLocation.toString()));
    await tester.pumpAndSettle();
    expect(parser.restoreRouteInformation(router.routerDelegate.currentConfiguration)?.uri, nextLocation);
    expect(catalog.readEditions.last, ('ch-2', 'ja'));

    router.pop();
    await tester.pumpAndSettle();
    expect(find.byType(ComicReaderPage), findsNothing);
    expect(parser.restoreRouteInformation(router.routerDelegate.currentConfiguration)?.uri, seriesLocation);
  });

  testWidgets('a guest scrolls through the public preview without saving paid reading progress', (tester) async {
    final catalog = await _openReader(tester, paidSecondChapter: true, hasPaidPreview: true);
    await _scrollPastLastPage(tester);
    await tester.tap(find.byKey(const ValueKey('end-card-next')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    final reader = tester.widget<AdaptiveWebtoonView>(find.byType(AdaptiveWebtoonView));
    expect(reader.chapter.pages.first.imageUrl, isNotNull);
    expect(reader.chapter.pages.skip(1).every((page) => page.isPaywalled && page.imageUrl == null), isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.end);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byKey(const ValueKey('end-of-chapter-card')), findsNothing);
    expect(catalog.recordedViews, ['ch-1']);
    expect(PreferencesService.getReadingHistoryFor('s1')?.chapterId, 'ch-1');
  });

  for (final code in ['EDITION_NOT_PUBLISHED', 'CHAPTER_NOT_FOUND']) {
    testWidgets('Reader handles $code without losing the preferred edition', (tester) async {
      final catalog = _FakeCatalog(editionError: code);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [catalogServiceProvider.overrideWithValue(catalog)],
          child: const MaterialApp(
            home: ComicReaderPage(seriesId: 's1', chapterId: 'ch-1', language: 'ja'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      if (code == 'EDITION_NOT_PUBLISHED') {
        expect(catalog.readEditions, [('ch-1', 'ja'), ('ch-1', 'vi')]);
        expect(find.text('Đang đọc bản Tiếng Việt'), findsOneWidget);
        await _scrollPastLastPage(tester);
        await tester.tap(find.byKey(const ValueKey('end-card-next')));
        await tester.pumpAndSettle();
        expect(catalog.readEditions.last, ('ch-2', 'ja'));
      } else {
        expect(catalog.readEditions, [('ch-1', 'ja')]);
        expect(find.text('Không tìm thấy ấn bản.'), findsOneWidget);
      }
    });
  }

  testWidgets('Home and End navigate within the same scrolling reader', (tester) async {
    await _openReader(tester);
    expect(_page(tester), 1);
    await tester.sendKeyEvent(LogicalKeyboardKey.end);
    await tester.pumpAndSettle();
    expect(_page(tester), 3);
    await tester.sendKeyEvent(LogicalKeyboardKey.home);
    await tester.pumpAndSettle();
    expect(_page(tester), 1);
  });

  group('M5 bars and brightness sheet', () {
    testWidgets('bottom bar shows page progress and opens the brightness sheet, which saves its choices', (
      tester,
    ) async {
      await _openReader(tester);
      expect(find.text('1 / 3'), findsOneWidget);
      expect(find.text('Danh sách'), findsOneWidget);
      expect(find.text('Chế độ đọc'), findsOneWidget);
      expect(find.text('Tải về'), findsOneWidget);
      expect(find.byKey(const ValueKey('reader-prev-episode')), findsOneWidget);
      expect(find.text('Tập 2 ›'), findsOneWidget);

      await tester.tap(find.text('Độ sáng'));
      await tester.pumpAndSettle();
      expect(find.text('Độ sáng & Đọc ban đêm'), findsOneWidget);
      expect(find.byKey(const ValueKey('reader-warm-overlay')), findsNothing);

      await tester.tap(find.byKey(const ValueKey('reader-night-mode')));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Xám đậm'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('reader-keep-awake')));
      await tester.pumpAndSettle();

      final saved = PreferencesService.getReaderSeriesSettings('s1');
      expect(saved.nightMode, isTrue);
      expect(saved.theme, ReaderThemeMode.dim.name);
      expect(PreferencesService.getKeepScreenOn(), isTrue);
      expect(find.byKey(const ValueKey('reader-warm-overlay')), findsOneWidget);
    });
  });

  group('End-of-chapter card', () {
    testWidgets('last page shows "Hết chương" with a CTA to the next chapter', (tester) async {
      final catalog = await _openReader(tester);
      expect(find.byKey(const ValueKey('end-of-chapter-card')).hitTestable(), findsNothing);

      await _scrollPastLastPage(tester);
      expect(find.text('Hết tập 1'), findsOneWidget);
      expect(find.text('Về danh sách tập'), findsOneWidget);
      expect(find.text('Chia sẻ'), findsOneWidget);

      await tester.fling(find.byType(AdaptiveWebtoonView), const Offset(0, 6000), 4000);
      await tester.pumpAndSettle();
      expect(_page(tester), 1);
      expect(find.byKey(const ValueKey('end-of-chapter-card')).hitTestable(), findsNothing);

      await _scrollPastLastPage(tester);
      await tester.tap(find.byKey(const ValueKey('end-card-next')));
      await tester.pumpAndSettle();
      expect(catalog.readRequests.last, 'ch-2');

      await _scrollPastLastPage(tester);
      expect(find.text('Hết tập 2'), findsOneWidget);
      expect(find.textContaining('Bạn đã đọc tới tập mới nhất'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('end-card-follow')));
      await tester.pumpAndSettle();
      expect(find.text('Tiếp Theo'), findsOneWidget);
      expect(PreferencesService.isFollowing('s1'), isFalse);
    });
  });

  group('Catalog parity helpers', () {
    test('rankByViews orders by period views, ties by latest update', () {
      final a = _series('a', day: 5, week: 10, month: 10, updated: DateTime(2026, 12, 1));
      final b = _series('b', day: 1, week: 30, month: 30, updated: DateTime(2026, 12, 2));
      final c = _series('c', day: 5, week: 2, month: 50, updated: DateTime(2026, 12, 3));
      expect(rankByViews([a, b, c], RankingPeriod.day).map((s) => s.id), ['c', 'a', 'b']);
      expect(rankByViews([a, b, c], RankingPeriod.week).map((s) => s.id), ['b', 'a', 'c']);
      expect(rankByViews([a, b, c], RankingPeriod.month).map((s) => s.id), ['c', 'b', 'a']);
    });
  });

  test('ApiReadingDirection parses LeftToRight as ltr (not rtl)', () {
    expect(ApiReadingDirection.fromDynamic('LeftToRight'), ApiReadingDirection.leftToRight);
    expect(ApiReadingDirection.fromDynamic('RightToLeft'), ApiReadingDirection.rightToLeft);
    expect(ApiReadingDirection.fromDynamic('Vertical'), ApiReadingDirection.vertical);
    expect(ApiReadingDirection.fromDynamic(1), ApiReadingDirection.leftToRight);
    expect(ApiReadingDirection.fromDynamic('LTR'), ApiReadingDirection.leftToRight);
  });

  group('Reader layout không tràn khung (RenderFlex overflow)', () {
    for (final size in const [Size(390, 844), Size(800, 400), Size(400, 300)]) {
      testWidgets('truyện cuộn dọc có ảnh ở cửa sổ $size', (tester) async {
        await PreferencesService.saveReaderSeriesSettings('s1', const ReaderSeriesSettings(readingMode: 'rtl'));
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [catalogServiceProvider.overrideWithValue(_FakeCatalog(tallManga: true))],
            child: const MaterialApp(
              home: ComicReaderPage(seriesId: 's1', chapterId: 'ch-1'),
            ),
          ),
        );
        // Ảnh mạng không bao giờ "settle" trong test → pump cố định.
        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 200));
        }
        // Lỗi overflow được báo qua FlutterError → test tự fail nếu còn tràn.
        expect(tester.takeException(), isNull);
      });
    }
  });
}

/// Catalog giả cho ảnh chụp M5 cục bộ (test/_shots).
CatalogService m5CatalogForShots() => _FakeCatalog();
