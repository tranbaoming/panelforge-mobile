import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:panelforge/design/pf_ui.dart';
import 'package:panelforge/models/ranking_models.dart';
import 'package:panelforge/providers/api_providers.dart';
import 'package:panelforge/screens/explore/genres_ranking_page.dart';
import 'package:panelforge/services/api_client.dart';
import 'package:panelforge/services/preferences_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _now = DateTime(2026, 12, 16, 21);

Map<String, dynamic> _series(String id, String title, String genre, {int views = 10, int day = 0, DateTime? created}) =>
    {
      'id': id,
      'title': title,
      'genre': genre,
      'format': 'Webtoon',
      'readingDirection': 'TopToBottom',
      'studioName': 'Lam Thu',
      'publishedChapterCount': 12,
      'latestPublishedAt': DateTime(2026, 11).toUtc().toIso8601String(),
      'createdAt': (created ?? DateTime(2025)).toUtc().toIso8601String(),
      'viewCount': views,
      'viewsLast1Day': day,
      'viewsLast7Days': day,
      'viewsLast30Days': day,
    };

final _catalog = [
  _series('a', 'Kiếm Sĩ Tro', 'Hành động', views: 300, day: 5),
  _series('b', 'Rồng Giấy', 'Kỳ ảo', views: 900, day: 9, created: DateTime(2026, 12, 10)),
  _series('c', 'Tiệm Sửa Ký Ức', 'Kỳ ảo', views: 1200000, day: 0),
];

class _Client extends ApiClient {
  _Client({this.rankingJson}) : super(customDio: Dio());

  /// null → API xếp hạng lỗi (dùng catalog).
  final Map<String, dynamic>? rankingJson;
  final rankingQueries = <Map<String, dynamic>>[];

  @override
  Future<Response<T>> get<T>(String path, {Map<String, dynamic>? queryParameters, Options? options}) async {
    Object? data;
    if (path == '/api/catalog/series') {
      data = {'items': _catalog, 'totalCount': 3, 'pageIndex': 1, 'pageSize': 50, 'totalPages': 1};
    } else if (path == '/api/catalog/rankings' && rankingJson != null) {
      rankingQueries.add(queryParameters ?? const {});
      data = rankingJson;
    } else {
      throw ApiException('Offline');
    }
    return Response<T>(
      requestOptions: RequestOptions(path: path),
      statusCode: 200,
      data: data as T,
    );
  }
}

Map<String, dynamic> _entry(int rank, String id, String title, int reads, Map<String, dynamic> movement) => {
  'entryType': 'series',
  'rank': rank,
  'readCount': reads,
  'metricValue': reads,
  'seriesId': id,
  'seriesTitle': title,
  'seriesCoverUrl': null,
  'studioName': 'Lam Thu',
  'genres': ['Kỳ ảo'],
  'movement': movement,
};

Future<_Client> _pump(WidgetTester tester, Widget page, {Map<String, dynamic>? rankingJson}) async {
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final client = _Client(rankingJson: rankingJson);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [apiClientProvider.overrideWithValue(client)],
      child: MaterialApp(theme: PfTheme.light, home: page),
    ),
  );
  await tester.pump();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  return client;
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await PreferencesService.init();
  });

  testWidgets('genre tab lists series of the chosen genre with count, tags and sort', (tester) async {
    await _pump(tester, GenresRankingPage(initialGenre: 'Kỳ ảo', now: _now));

    expect(find.text('2 truyện'), findsOneWidget);
    expect(find.text('Rồng Giấy'), findsOneWidget);
    expect(find.text('Kiếm Sĩ Tro'), findsNothing);
    expect(find.text('MỚI'), findsOneWidget);
    expect(find.text('1,2 Tr lượt xem · 12 tập'), findsOneWidget);
    // Theo lượt xem: Tiệm Sửa Ký Ức đứng trước.
    expect(tester.getTopLeft(find.text('Tiệm Sửa Ký Ức')).dy, lessThan(tester.getTopLeft(find.text('Rồng Giấy')).dy));

    await tester.tap(find.text('Theo lượt xem'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tên A–Z'));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('Rồng Giấy')).dy, lessThan(tester.getTopLeft(find.text('Tiệm Sửa Ký Ức')).dy));

    await tester.tap(find.text('Hành động'));
    await tester.pump();
    expect(find.text('Kiếm Sĩ Tro'), findsOneWidget);
    expect(find.text('1 truyện'), findsOneWidget);
  });

  testWidgets('ranking tab shows API ranks with movement and asks for the chosen period', (tester) async {
    final client = await _pump(
      tester,
      const GenresRankingPage(initialMode: GenresRankingMode.ranking),
      rankingJson: {
        'items': [
          _entry(1, 'c', 'Tiệm Sửa Ký Ức', 1200, {'state': 'UP', 'previousRank': 3, 'delta': 2}),
          _entry(2, 'b', 'Rồng Giấy', 840, {'state': 'DOWN', 'previousRank': 1, 'delta': -1}),
          _entry(3, 'a', 'Kiếm Sĩ Tro', 20, {'state': 'NEW'}),
        ],
        'movementAvailable': true,
      },
    );

    expect(client.rankingQueries.single['period'], 'day');
    expect(find.text('▲ 2'), findsOneWidget);
    expect(find.text('▼ 1'), findsOneWidget);
    expect(find.text('MỚI'), findsOneWidget);
    expect(find.text('1,2 N lượt đọc'), findsOneWidget);

    await tester.tap(find.text('Tháng'));
    await tester.pump();
    await tester.pump();
    expect(client.rankingQueries.last['period'], 'month');
  });

  testWidgets('ranking falls back to catalog views without movement when the API fails', (tester) async {
    await _pump(tester, const GenresRankingPage(initialMode: GenresRankingMode.ranking));

    // Ngày: Rồng Giấy (9) > Kiếm Sĩ Tro (5); Tiệm Sửa Ký Ức không có lượt đọc hôm nay.
    expect(find.text('Rồng Giấy'), findsOneWidget);
    expect(find.text('Tiệm Sửa Ký Ức'), findsNothing);
    expect(find.textContaining('▲'), findsNothing);
    expect(tester.getTopLeft(find.text('Rồng Giấy')).dy, lessThan(tester.getTopLeft(find.text('Kiếm Sĩ Tro')).dy));
  });

  testWidgets('mode switcher swaps between genres and ranking', (tester) async {
    await _pump(tester, const GenresRankingPage());
    expect(find.text('Theo lượt xem'), findsOneWidget);
    await tester.tap(find.descendant(of: find.byType(PfSegmented), matching: find.text('Xếp hạng')));
    await tester.pump();
    await tester.pump();
    expect(find.text('Ngày'), findsOneWidget);
    expect(find.text('Theo lượt xem'), findsNothing);
  });

  test('movement JSON maps to states', () {
    expect(RankingMovement.fromJson({'state': 'UNCHANGED', 'delta': 0}).state, MovementState.unchanged);
    expect(RankingMovement.fromJson(null).state, MovementState.unavailable);
  });
}

/// Cho test chụp màn hình.
ApiClient m2ClientForShots() => _Client(
  rankingJson: {
    'items': [
      _entry(1, 'c', 'Tiệm Sửa Ký Ức', 1200, {'state': 'UP', 'delta': 2}),
      _entry(2, 'b', 'Rồng Giấy', 840, {'state': 'DOWN', 'delta': -1}),
      _entry(3, 'a', 'Kiếm Sĩ Tro', 20, {'state': 'NEW'}),
      _entry(4, 'd', 'Mèo Đêm', 12, {'state': 'UNCHANGED', 'delta': 0}),
    ],
    'movementAvailable': true,
  },
);
