import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:panelforge/models/comic_model.dart';
import 'package:panelforge/providers/catalog_providers.dart';
import 'package:panelforge/screens/library/library_page.dart';
import 'package:panelforge/services/cbz_package_service.dart';
import 'package:panelforge/services/preferences_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

SeriesItem _series(String id, String title) => SeriesItem(
  id: id,
  title: title,
  author: 'Studio Moon',
  artist: 'Studio Moon',
  format: ComicFormat.webtoon,
  coverGradientStart: '0xFF000000',
  coverGradientEnd: '0xFF000000',
  synopsisQuote: '',
  fullSynopsis: '',
  views: 0,
  readProgressChapter: 0,
  totalChapters: 0,
  genres: const [],
  chapters: const [],
  editorialNote: '',
);

class _FakeCbz extends CbzPackageService {
  final deleted = <String>[];

  @override
  Future<int> getDownloadedPackageSize(String chapterId) async => 2 * 1024 * 1024;

  @override
  Future<void> deleteOfflinePackage(String chapterId) async {
    deleted.add(chapterId);
    await PreferencesService.removeOfflineChapterId(chapterId);
  }
}

/// Dùng cho ảnh chụp cục bộ (test/_shots).
Future<void> m7SeedForShots() => _seed();
Future<void> m7PumpForShots(WidgetTester tester, {ThemeData? theme}) => _pump(tester, theme: theme);

Future<_FakeCbz> _pump(WidgetTester tester, {ThemeData? theme}) async {
  final cbz = _FakeCbz();
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => const LibraryPage()),
      GoRoute(
        path: '/series/:id',
        builder: (_, _) => const Scaffold(body: Text('Series')),
      ),
    ],
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        catalogSeriesProvider.overrideWith(
          (ref) async => [_series('s1', 'Tiệm Sửa Ký Ức'), _series('s2', 'Rồng Giấy')],
        ),
        cbzPackageServiceProvider.overrideWithValue(cbz),
      ],
      child: MaterialApp.router(theme: theme, routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
  return cbz;
}

Future<void> _seed() async {
  {
    SharedPreferences.setMockInitialValues({
      'panelforge_follows': ['s2'],
      'panelforge_favorites': ['s1'],
    });
    await PreferencesService.init();
    await PreferencesService.saveReadingProgress(
      ReadingHistoryEntry(
        seriesId: 's1',
        seriesTitle: 'Tiệm Sửa Ký Ức',
        chapterId: 'c36',
        chapterNumber: 36,
        lastPageNumber: 12,
        totalPages: 24,
        readAt: DateTime(2026, 12, 17),
      ),
    );
    await PreferencesService.addOfflineChapterId('c35');
    await PreferencesService.saveOfflineChapterInfo(
      OfflineChapterInfo(
        chapterId: 'c35',
        seriesId: 's1',
        seriesTitle: 'Tiệm Sửa Ký Ức',
        chapterNumber: 35,
        chapterTitle: '',
        downloadedAt: DateTime(2026, 12, 16),
      ),
    );
  }
}

void main() {
  setUp(_seed);

  testWidgets('M7 shows six tabs and continue-reading progress', (tester) async {
    await _pump(tester);
    for (final t in LibraryTab.values) {
      expect(find.text(t.label), findsOneWidget);
    }
    expect(find.text('Tập 36 · trang 12/24'), findsOneWidget);
    expect(find.text('Đọc tiếp ›'), findsOneWidget);
  });

  testWidgets('edit mode removes a followed series', (tester) async {
    await _pump(tester);
    await tester.tap(find.text('Theo dõi'));
    await tester.pumpAndSettle();
    expect(find.text('Rồng Giấy'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('library-edit')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('library-remove-s2')));
    await tester.pumpAndSettle();
    expect(PreferencesService.getFollows(), isEmpty);
    expect(find.text('Rồng Giấy'), findsNothing);
  });

  testWidgets('downloads tab lists offline files and deletes them in edit mode', (tester) async {
    final cbz = await _pump(tester);
    await tester.tap(find.text('Đã tải'));
    await tester.pumpAndSettle();
    expect(find.textContaining('1 tập · 2'), findsOneWidget);
    expect(find.textContaining('Tập 35'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('library-edit')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('library-remove-download-c35')));
    await tester.pumpAndSettle();
    expect(cbz.deleted, ['c35']);
    expect(find.text('Tải tập về để đọc khi không có mạng.'), findsOneWidget);
  });

  testWidgets('purchased tab asks guests to sign in', (tester) async {
    await _pump(tester);
    await tester.tap(find.text('Đã mua'));
    await tester.pumpAndSettle();
    expect(find.text('Đăng nhập để xem các tập bạn đã mua.'), findsOneWidget);
    expect(find.byKey(const ValueKey('library-edit')), findsNothing);
  });
}
