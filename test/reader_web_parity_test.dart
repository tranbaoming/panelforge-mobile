import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:panelforge/models/api_dtos.dart';
import 'package:panelforge/models/comic_model.dart';
import 'package:panelforge/navigation/app_router.dart';
import 'package:panelforge/navigation/read_guard.dart';
import 'package:panelforge/providers/api_providers.dart';
import 'package:panelforge/screens/explore/ranking_page.dart';
import 'package:panelforge/screens/explore/updates_by_day_page.dart';
import 'package:panelforge/screens/reader/comic_reader_page.dart';
import 'package:panelforge/services/catalog_service.dart';
import 'package:panelforge/services/preferences_service.dart';
import 'package:panelforge/services/read_heartbeat_tracker.dart';
import 'package:panelforge/widgets/reading_mode_switcher.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Bộ 2 chương, mỗi chương 3 trang, miễn phí.
class _FakeCatalog extends CatalogService {
  _FakeCatalog({this.tallManga = false, this.paidSecondChapter = false});

  /// Bộ manga RTL có ảnh trang thật (ảnh dọc) — dùng cho test tràn khung.
  final bool tallManga;
  final bool paidSecondChapter;

  final readRequests = <String>[];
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
      {'language': 'vi', 'priceVnd': paidSecondChapter && n == 2 ? 5000 : 0, 'isUnlocked': !paidSecondChapter || n != 2},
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
    final n = chapterId == 'ch-2' ? 2 : 1;
    return PublicChapterReadDto.fromJson({
      ..._chapter(n),
      'id': chapterId,
      'seriesId': 's1',
      'seriesTitle': 'Bộ test',
      'language': lang ?? 'vi',
      'readingDirection': tallManga ? 'RightToLeft' : 'LeftToRight',
      'pages': [
        for (var p = 1; p <= 3; p++) {'id': 'p$p', 'pageNumber': p, 'isLocked': false, if (tallManga) 'imageUrl': '/img/p$p'},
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
  bool useDefaultMode = false,
}) async {
  if (!useDefaultMode) {
    await PreferencesService.saveReaderSeriesSettings('s1', const ReaderSeriesSettings(readingMode: 'ltr'));
  }
  final catalog = _FakeCatalog(paidSecondChapter: paidSecondChapter);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [catalogServiceProvider.overrideWithValue(catalog)],
      child: const MaterialApp(home: ComicReaderPage(seriesId: 's1', chapterId: 'ch-1')),
    ),
  );
  await tester.pumpAndSettle();
  return catalog;
}

/// Trang hiện tại = trang được lưu vào lịch sử đọc mỗi lần lật.
int _page(WidgetTester tester) => PreferencesService.getReadingHistoryFor('s1')?.lastPageNumber ?? 0;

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
    await PreferencesService.setAutoNextChapter(false);
  });

  testWidgets('online reader scrolls by default and shows the chapter actions after the pages', (tester) async {
    await _openReader(tester, useDefaultMode: true);
    expect(tester.widget<ReadingModeSwitcher>(find.byType(ReadingModeSwitcher)).mode, ReadingMode.webtoon);
    await tester.sendKeyEvent(LogicalKeyboardKey.end);
    await tester.pumpAndSettle();
    expect(_page(tester), 3);
    await tester.drag(find.byType(ReadingModeSwitcher), const Offset(0, -550));
    await tester.pumpAndSettle();
    expect(find.text('Hết chương 1').hitTestable(), findsOneWidget);
    await tester.tap(find.text('Đọc lại'));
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
    final catalog = await _openReader(tester, useDefaultMode: true);
    expect(catalog.readRequests, ['ch-1']);
    expect(tester.widget<ReadingModeSwitcher>(find.byType(ReadingModeSwitcher)).initialPage, 2);
    expect(PreferencesService.getReadingHistoryFor('s1')?.language, 'ja');
  });

  testWidgets('a guest reads a free chapter and must sign in for the paid next chapter', (tester) async {
    final catalog = await _openReader(tester, paidSecondChapter: true);
    expect(find.byType(ReadingModeSwitcher), findsOneWidget);
    expect(catalog.recordedViews, ['ch-1']);
    expect(_page(tester), 1);

    await tester.sendKeyEvent(LogicalKeyboardKey.end);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mở khóa Chương 2'));
    await tester.pumpAndSettle();

    expect(catalog.readRequests, ['ch-1', 'ch-2']);
    expect(find.text('Đăng nhập để mở khóa Chương 2.'), findsOneWidget);
    expect(find.byType(ReadingModeSwitcher), findsNothing);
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
      UncontrolledProviderScope(container: container, child: MaterialApp.router(routerConfig: router)),
    );
    await tester.pumpAndSettle();
    expect(find.byType(ReadingModeSwitcher), findsOneWidget);

    router.go(readerPath('s1', 'ch-2', language: 'vi'));
    await tester.pumpAndSettle();

    expect(catalog.readRequests, ['ch-1', 'ch-2']);
    expect(find.text('Đăng nhập để mở khóa Chương 2.'), findsOneWidget);
    expect(find.byType(ReadingModeSwitcher), findsNothing);
  });

  group('Reader keyboard shortcuts (giống trình đọc bản web)', () {
    testWidgets('→ / ← / End / Home flip pages', (tester) async {
      await _openReader(tester);
      expect(_page(tester), 1);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(_page(tester), 2);

      await tester.sendKeyEvent(LogicalKeyboardKey.end);
      await tester.pumpAndSettle();
      expect(_page(tester), 3);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pumpAndSettle();
      expect(_page(tester), 2);

      await tester.sendKeyEvent(LogicalKeyboardKey.home);
      await tester.pumpAndSettle();
      expect(_page(tester), 1);
    });

    testWidgets('] opens the next chapter, V toggles vertical scroll', (tester) async {
      final catalog = await _openReader(tester);

      await tester.sendKeyEvent(LogicalKeyboardKey.bracketRight);
      await tester.pumpAndSettle();
      expect(catalog.readRequests.last, 'ch-2');

      await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
      await tester.pumpAndSettle();
      expect(tester.widget<ReadingModeSwitcher>(find.byType(ReadingModeSwitcher)).mode, ReadingMode.webtoon);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
      await tester.pumpAndSettle();
      expect(tester.widget<ReadingModeSwitcher>(find.byType(ReadingModeSwitcher)).mode, ReadingMode.ltr);
    });
  });

  group('End-of-chapter card', () {
    testWidgets('last page shows "Hết chương" with a CTA to the next chapter', (tester) async {
      final catalog = await _openReader(tester);
      expect(find.byKey(const ValueKey('end-of-chapter-card')), findsNothing);

      await tester.sendKeyEvent(LogicalKeyboardKey.end);
      await tester.pumpAndSettle();
      expect(find.text('Hết chương 1'), findsOneWidget);
      expect(find.text('Danh sách chương'), findsOneWidget);

      await tester.tap(find.text('Đọc lại'));
      await tester.pumpAndSettle();
      expect(_page(tester), 1);
      expect(find.byKey(const ValueKey('end-of-chapter-card')), findsNothing);

      await tester.sendKeyEvent(LogicalKeyboardKey.end);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('end-card-next')));
      await tester.pumpAndSettle();
      expect(catalog.readRequests.last, 'ch-2');

      await tester.sendKeyEvent(LogicalKeyboardKey.end);
      await tester.pumpAndSettle();
      expect(find.text('Hết chương 2'), findsOneWidget);
      expect(find.textContaining('Bạn đã đọc tới chương mới nhất'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('end-card-follow')));
      await tester.pumpAndSettle();
      expect(PreferencesService.isFollowing('s1'), isTrue);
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

    test('groupByUpdateDay groups by local day, newest first', () {
      final now = DateTime(2026, 12, 8, 15);
      final groups = groupByUpdateDay([
        _series('today', updated: DateTime(2026, 12, 8, 9)),
        _series('yesterday', updated: DateTime(2026, 12, 7, 23)),
        _series('today2', updated: DateTime(2026, 12, 8, 11)),
        _series('never'),
      ], now: now);
      expect(groups.map((g) => g.daysAgo), [0, 1]);
      expect(groups.first.items.map((s) => s.id), ['today2', 'today']);
      expect(updateDayLabel(groups[0]), 'Hôm nay');
      expect(updateDayLabel(groups[1]), 'Hôm qua');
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
      testWidgets('manga RTL có ảnh trang ở cửa sổ $size', (tester) async {
        await PreferencesService.saveReaderSeriesSettings('s1', const ReaderSeriesSettings(readingMode: 'rtl'));
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [catalogServiceProvider.overrideWithValue(_FakeCatalog(tallManga: true))],
            child: const MaterialApp(home: ComicReaderPage(seriesId: 's1', chapterId: 'ch-1')),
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
