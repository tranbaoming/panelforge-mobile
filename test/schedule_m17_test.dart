import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:panelforge/design/pf_ui.dart';
import 'package:panelforge/providers/api_providers.dart';
import 'package:panelforge/screens/explore/schedule_page.dart';
import 'package:panelforge/services/api_client.dart';
import 'package:panelforge/services/preferences_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Thứ Tư 16/12/2026 21:00.
final _now = DateTime(2026, 12, 16, 21);

Map<String, dynamic> _series(String id, String title, DateTime published, {int chapters = 10}) => {
  'id': id,
  'title': title,
  'genre': 'Kỳ ảo',
  'format': 'Webtoon',
  'readingDirection': 'TopToBottom',
  'studioName': 'Lam Thu',
  'publishedChapterCount': chapters,
  'latestPublishedAt': published.toUtc().toIso8601String(),
  'createdAt': DateTime(2025).toUtc().toIso8601String(),
  'viewCount': 1,
};

final _catalog = [
  _series('s1', 'Tiệm Sửa Ký Ức', DateTime(2026, 12, 16, 20, 5), chapters: 37),
  _series('s2', 'Đêm Mưa Hạ', DateTime(2026, 12, 16, 12), chapters: 6),
  _series('s3', 'Rồng Giấy', DateTime(2026, 12, 16, 20, 30), chapters: 25),
  _series('s4', 'Kiếm Sĩ Tro', DateTime(2026, 12, 14, 9)),
  // Thứ Tư tuần trước — ngoài 7 ngày, không hiện.
  _series('s5', 'Cũ', DateTime(2026, 12, 9, 10)),
];

class _Client extends ApiClient {
  _Client() : super(customDio: Dio());

  @override
  Future<Response<T>> get<T>(String path, {Map<String, dynamic>? queryParameters, Options? options}) async {
    if (path != '/api/catalog/series') throw ApiException('Offline');
    return Response<T>(
      requestOptions: RequestOptions(path: path),
      statusCode: 200,
      data: {'items': _catalog, 'totalCount': 5, 'pageIndex': 1, 'pageSize': 50, 'totalPages': 1} as T,
    );
  }
}

Future<void> _pump(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [apiClientProvider.overrideWithValue(_Client())],
      child: MaterialApp(
        theme: PfTheme.light,
        home: SchedulePage(now: _now),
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
  });

  test('lastDateOfWeekday walks back within the last 7 days', () {
    expect(lastDateOfWeekday(_now, DateTime.wednesday), DateTime(2026, 12, 16));
    expect(lastDateOfWeekday(_now, DateTime.monday), DateTime(2026, 12, 14));
    expect(lastDateOfWeekday(_now, DateTime.thursday), DateTime(2026, 12, 10));
  });

  testWidgets('opens on today with an hourly timeline of real release times', (tester) async {
    await _pump(tester);

    expect(find.text('12:00 · Đã phát hành'), findsOneWidget);
    expect(find.text('20:00 · Đã phát hành'), findsOneWidget);
    expect(find.text('Tập 37 · 20:05 · Kỳ ảo'), findsOneWidget);
    expect(find.text('Cũ'), findsNothing);
    // 12:00 trước 20:00.
    expect(tester.getTopLeft(find.text('Đêm Mưa Hạ')).dy, lessThan(tester.getTopLeft(find.text('Tiệm Sửa Ký Ức')).dy));

    await tester.tap(find.byKey(const ValueKey('weekday-1')));
    await tester.pump();
    expect(find.text('Kiếm Sĩ Tro'), findsOneWidget);
    expect(find.text('Tiệm Sửa Ký Ức'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('weekday-5')));
    await tester.pump();
    expect(find.text('Không có tập nào ra ngày này'), findsOneWidget);
  });

  testWidgets('Nhắc tôi follows the series and the following-only filter uses it', (tester) async {
    await _pump(tester);

    await tester.tap(find.descendant(of: find.byKey(const ValueKey('remind-s3')), matching: find.text('Nhắc tôi')));
    await tester.pump();
    expect(PreferencesService.isFollowing('s3'), isTrue);
    expect(
      find.descendant(of: find.byKey(const ValueKey('remind-s3')), matching: find.text('Đang theo dõi')),
      findsOneWidget,
    );

    await tester.tap(find.text('Chỉ truyện đang theo dõi'));
    await tester.pump();
    expect(find.text('Rồng Giấy'), findsOneWidget);
    expect(find.text('Tiệm Sửa Ký Ức'), findsNothing);
    expect(find.text('12:00 · Đã phát hành'), findsNothing);

    await tester.tap(
      find.descendant(of: find.byKey(const ValueKey('remind-s3')), matching: find.text('Đang theo dõi')),
    );
    await tester.pump();
    expect(PreferencesService.isFollowing('s3'), isFalse);
    expect(find.text('Không có truyện đang theo dõi ra tập ngày này'), findsOneWidget);
  });
}
