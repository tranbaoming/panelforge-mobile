import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:panelforge/design/pf_ui.dart';
import 'package:panelforge/providers/api_providers.dart';
import 'package:panelforge/providers/notification_providers.dart';
import 'package:panelforge/screens/explore/explore_page.dart';
import 'package:panelforge/services/api_client.dart';
import 'package:panelforge/services/preferences_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// "Bây giờ" cố định: thứ Tư 16/12/2026 21:00 (giờ máy).
final _now = DateTime(2026, 12, 16, 21);

class _CatalogClient extends ApiClient {
  _CatalogClient(this.items) : super(customDio: Dio());

  final List<Map<String, dynamic>> items;

  @override
  Future<Response<T>> get<T>(String path, {Map<String, dynamic>? queryParameters, Options? options}) async {
    if (path != '/api/catalog/series') throw ApiException('Offline');
    return Response<T>(
      requestOptions: RequestOptions(path: path),
      statusCode: 200,
      data: {'items': items, 'totalCount': items.length, 'pageIndex': 1, 'pageSize': 50, 'totalPages': 1} as T,
    );
  }
}

Map<String, dynamic> _series(
  String id,
  String title, {
  required DateTime published,
  DateTime? created,
  int chapters = 10,
  int week = 0,
  int day = 0,
  String genre = 'Kỳ ảo',
}) => {
  'id': id,
  'title': title,
  'genre': genre,
  'format': 'Webtoon',
  'readingDirection': 'TopToBottom',
  'studioName': 'Lam Thu',
  'publishedChapterCount': chapters,
  'latestPublishedAt': published.toUtc().toIso8601String(),
  'createdAt': (created ?? DateTime(2025)).toUtc().toIso8601String(),
  'viewCount': week * 10 + 1,
  'viewsLast1Day': day,
  'viewsLast7Days': week,
  'viewsLast30Days': week * 3,
};

final _catalog = [
  // Ra tập hôm nay (thứ Tư) lúc 20:00, đọc nhiều nhất tuần → hero.
  _series('s1', 'Tiệm Sửa Ký Ức', published: DateTime(2026, 12, 16, 20), chapters: 36, week: 900, day: 50),
  // Bộ mới (tạo 10 ngày trước), ra tập hôm qua.
  _series(
    's2',
    'Rồng Giấy',
    published: DateTime(2026, 12, 15, 19, 30),
    created: DateTime(2026, 12, 6),
    chapters: 24,
    week: 500,
    genre: 'Hành động',
  ),
  // Ra tập thứ Hai.
  _series('s3', 'Kiếm Sĩ Tro', published: DateTime(2026, 12, 14, 21), chapters: 82, week: 100, genre: 'Hành động'),
];

Future<void> _pumpHome(WidgetTester tester, {List<ReaderNotice>? notices}) async {
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final client = _CatalogClient(_catalog);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        apiClientProvider.overrideWithValue(client),
        monetizationServiceProvider.overrideWithValue(MonetizationService(client: client)),
        if (notices != null) noticeFeedProvider.overrideWithValue(notices),
      ],
      child: MaterialApp(
        theme: PfTheme.light,
        home: ExplorePage(now: _now),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await PreferencesService.init();
    // Đã xem popup truyện mới → không che màn hình.
    await PreferencesService.setPromoSeenSeriesId('s2');
  });

  testWidgets('bell counts every unread notice, like the Thông báo tab', (tester) async {
    ReaderNotice notice(String id, NoticeCategory category, {bool unread = true}) =>
        ReaderNotice(id: id, category: category, message: id, at: _now, unread: unread);
    await _pumpHome(
      tester,
      notices: [
        notice('ep', NoticeCategory.newEpisode),
        notice('wallet', NoticeCategory.transaction),
        notice('read', NoticeCategory.transaction, unread: false),
      ],
    );

    expect(tester.widget<PfCountBadge>(find.byType(PfCountBadge)).label, '2');
  });

  testWidgets('hero shows the most-read series of the week and no continue card without history', (tester) async {
    await _pumpHome(tester);

    final hero = find.byType(PageView);
    expect(find.descendant(of: hero, matching: find.text('Tiệm Sửa Ký Ức')), findsOneWidget);
    expect(find.descendant(of: hero, matching: find.text('Kỳ ảo · Lam Thu')), findsOneWidget);
    expect(find.text('Đọc ngay'), findsWidgets);
    expect(find.text('ĐỌC TIẾP'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('continue card shows the last read episode and page', (tester) async {
    await PreferencesService.saveReadingProgress(
      ReadingHistoryEntry(
        seriesId: 's1',
        seriesTitle: 'Tiệm Sửa Ký Ức',
        chapterId: 'c36',
        chapterNumber: 36,
        lastPageNumber: 12,
        totalPages: 24,
        readAt: _now,
      ),
    );
    await _pumpHome(tester);

    expect(find.text('ĐỌC TIẾP'), findsOneWidget);
    expect(find.text('Tập 36 · trang 12/24'), findsOneWidget);
    expect(find.byTooltip('Đọc tiếp Tập 36'), findsOneWidget);
  });

  testWidgets('Mới cập nhật filters by day and tags new / updated series', (tester) async {
    await _pumpHome(tester);

    final discover = find.byKey(const ValueKey('home-discover'));
    // Tất cả: mỗi ngày phát hành một khung.
    expect(find.descendant(of: discover, matching: find.textContaining('tháng 12 năm 2026')), findsNWidgets(3));
    await tester.tap(find.text('Hôm nay'));
    await tester.pump(const Duration(milliseconds: 300));
    // Hôm nay: chỉ Tiệm Sửa Ký Ức, gắn UP.
    expect(find.descendant(of: discover, matching: find.text('Tiệm Sửa Ký Ức')), findsOneWidget);
    expect(find.descendant(of: discover, matching: find.text('Rồng Giấy')), findsNothing);
    expect(find.descendant(of: discover, matching: find.text('UP')), findsOneWidget);

    await tester.tap(find.text('Hôm qua'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.descendant(of: discover, matching: find.text('Rồng Giấy')), findsOneWidget);
    expect(find.descendant(of: discover, matching: find.text('MỚI')), findsOneWidget);

    await tester.tap(find.text('Xếp hạng'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.descendant(of: discover, matching: find.text('#1')), findsOneWidget);
    expect(find.text('Xem bảng xếp hạng ›'), findsOneWidget);
  });

  testWidgets('genres and schedule cards use the catalog', (tester) async {
    await _pumpHome(tester);
    await tester.drag(find.byType(ListView).first, const Offset(0, -900));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Thể loại'), findsOneWidget);
    expect(find.widgetWithText(PfChip, 'Hành động'), findsOneWidget);

    // Lịch ra tập mở sẵn thứ hôm nay (T4) → Tiệm Sửa Ký Ức lúc 20:00.
    final schedule = find.ancestor(of: find.text('Lịch ra tập'), matching: find.byType(PfCard)).first;
    expect(find.descendant(of: schedule, matching: find.text('Tập 36 · 20:00')), findsOneWidget);

    await tester.ensureVisible(find.descendant(of: schedule, matching: find.text('T2')));
    await tester.pump();
    await tester.tap(find.descendant(of: schedule, matching: find.text('T2')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.descendant(of: schedule, matching: find.text('Tập 82 · 21:00')), findsOneWidget);

    await tester.tap(find.descendant(of: schedule, matching: find.text('T6')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.descendant(of: schedule, matching: find.textContaining('Không có tập nào')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('home renders in dark mode without layout errors', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final client = _CatalogClient(_catalog);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          apiClientProvider.overrideWithValue(client),
          monetizationServiceProvider.overrideWithValue(MonetizationService(client: client)),
        ],
        child: MaterialApp(
          theme: PfTheme.dark,
          home: ExplorePage(now: _now),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.drag(find.byType(ListView).first, const Offset(0, -1500));
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
  });
}

/// Dùng lại dữ liệu mẫu cho test chụp màn hình.
ApiClient catalogClientForShots() => _CatalogClient(_catalog);
