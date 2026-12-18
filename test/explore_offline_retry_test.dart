import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:panelforge/providers/api_providers.dart';
import 'package:panelforge/providers/catalog_providers.dart';
import 'package:panelforge/screens/explore/explore_page.dart';
import 'package:panelforge/screens/foryou/for_you_page.dart';
import 'package:panelforge/services/api_client.dart';
import 'package:panelforge/services/preferences_service.dart';
import 'package:panelforge/theme/app_theme.dart';
import 'package:panelforge/widgets/motion.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeApiClient extends ApiClient {
  int catalogGetCalls = 0;
  bool shouldFail = true;
  Completer<void>? nextCatalogGate;
  Map<String, dynamic> successBody;

  _FakeApiClient({required this.successBody}) : super(customDio: Dio());

  @override
  Future<Response<T>> get<T>(
    String path, {
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) async {
    if (path != '/api/catalog/series') {
      throw ApiException('Offline');
    }
    catalogGetCalls++;
    final gate = nextCatalogGate;
    if (gate != null) {
      nextCatalogGate = null;
      await gate.future;
    }
    if (shouldFail) {
      throw ApiException('Không thể kết nối đến máy chủ');
    }
    return Response<T>(
      requestOptions: RequestOptions(path: path),
      statusCode: 200,
      data: successBody as T,
    );
  }
}

Map<String, dynamic> _sampleCatalogJson(String title) => {
  'items': [
    {
      'id': 'series-1',
      'title': title,
      'synopsis': 'Tóm tắt truyện kiểm thử',
      'genre': 'Action',
      'format': 'Manga',
      'readingDirection': 'RightToLeft',
      'studioName': 'PanelForge Studio',
      'publishedChapterCount': 3,
      'latestPublishedAt': '2025-05-01T00:00:00Z',
      'createdAt': '2025-01-01T00:00:00Z',
      'baseChapterPriceVnd': 0,
      'hotChapterPriceVnd': 0,
      'isCompleted': false,
      'viewCount': 120,
      'viewsLast1Day': 10,
      'viewsLast7Days': 40,
      'viewsLast30Days': 100,
    },
  ],
  'totalCount': 1,
  'pageIndex': 1,
  'pageSize': 50,
  'totalPages': 1,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await PreferencesService.init();
    ForgeColors.apply(Brightness.light);
  });

  group('TASK-437 (TC-F20-02): Offline catalog error, retry, and cache fallback', () {
    testWidgets('ExplorePage shows offline error immediately without auto-retry spinner, and Thử lại reloads', (
      WidgetTester tester,
    ) async {
      final apiClient = _FakeApiClient(successBody: _sampleCatalogJson('Kiếm Khách Đêm Mưa'));

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            apiClientProvider.overrideWithValue(apiClient),
            monetizationServiceProvider.overrideWithValue(MonetizationService(client: apiClient)),
          ],
          child: MaterialApp(theme: AppTheme.lightTheme, home: const ExplorePage()),
        ),
      );
      // Không dùng pumpAndSettle để không tua qua >30s backoff retry mặc định của Riverpod 3.
      await tester.pump();
      await tester.pump();

      expect(find.text('Không thể kết nối đến máy chủ'), findsOneWidget);
      expect(find.text('Thử lại'), findsOneWidget);
      expect(find.byType(HomeSkeleton), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(apiClient.catalogGetCalls, 1);

      // Xác nhận Riverpod 3 không tự động retry nền sau lỗi.
      await tester.pump(const Duration(seconds: 2));
      expect(apiClient.catalogGetCalls, 1);

      // Bấm "Thử lại" khi server vẫn lỗi → gọi lại API và giữ màn hình lỗi.
      await tester.tap(find.text('Thử lại'));
      await tester.pump();
      await tester.pump();
      expect(apiClient.catalogGetCalls, 2);
      expect(find.text('Không thể kết nối đến máy chủ'), findsOneWidget);

      // Server phục hồi → bấm "Thử lại" tải lại danh sách truyện.
      apiClient.shouldFail = false;
      await tester.tap(find.text('Thử lại'));
      await tester.pump();
      await tester.pump();
      expect(apiClient.catalogGetCalls, 3);
      expect(find.text('Kiếm Khách Đêm Mưa'), findsWidgets);
      expect(find.text('Không thể kết nối đến máy chủ'), findsNothing);
    });

    testWidgets('ExplorePage and ForYouPage prioritize hasError over isLoading when retrying without data', (
      WidgetTester tester,
    ) async {
      for (final page in const <Widget>[ExplorePage(), ForYouPage()]) {
        SharedPreferences.setMockInitialValues({});
        await PreferencesService.init();
        final apiClient = _FakeApiClient(successBody: _sampleCatalogJson('Truyện Khi Phục Hồi'));

        await tester.pumpWidget(
          ProviderScope(
            key: ValueKey(page.runtimeType),
            overrides: [
              apiClientProvider.overrideWithValue(apiClient),
              monetizationServiceProvider.overrideWithValue(MonetizationService(client: apiClient)),
            ],
            child: MaterialApp(theme: AppTheme.lightTheme, home: page),
          ),
        );
        await tester.pump();
        await tester.pump();

        // Đang có lỗi, gọi invalidate(asReload: true) với request kế tiếp đang treo → đồng thời isLoading=true và hasError=true.
        final gate = Completer<void>();
        apiClient.nextCatalogGate = gate;
        apiClient.shouldFail = false;
        final container = ProviderScope.containerOf(tester.element(find.byWidget(page)));
        container.invalidate(catalogSeriesProvider, asReload: true);
        await tester.pump();

        final asyncState = container.read(catalogSeriesProvider);
        expect(asyncState.isLoading, isTrue);
        expect(asyncState.hasError, isTrue);
        expect(asyncState.asData, isNull);
        expect(find.text('Không thể kết nối đến máy chủ'), findsOneWidget);
        expect(find.text('Thử lại'), findsOneWidget);
        expect(find.byType(HomeSkeleton), findsNothing);

        gate.complete();
        await tester.pump();
        await tester.pump();
        expect(find.text('Truyện Khi Phục Hồi'), findsWidgets);
      }
    });

    testWidgets('ExplorePage keeps cached catalog and offline banner when backend is unreachable', (
      WidgetTester tester,
    ) async {
      await PreferencesService.cacheCatalogPage(1, 50, _sampleCatalogJson('Truyện Đã Lưu Offline'));

      final apiClient = _FakeApiClient(successBody: _sampleCatalogJson('Không Dùng'));
      apiClient.shouldFail = true;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            apiClientProvider.overrideWithValue(apiClient),
            monetizationServiceProvider.overrideWithValue(MonetizationService(client: apiClient)),
          ],
          child: MaterialApp(theme: AppTheme.lightTheme, home: const ExplorePage()),
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(apiClient.catalogGetCalls, 1);
      expect(find.text('Truyện Đã Lưu Offline'), findsWidgets);
      expect(find.byKey(const ValueKey('offline-banner')), findsOneWidget);
      expect(find.text('Không thể kết nối đến máy chủ'), findsNothing);
    });

    testWidgets('ForYouPage shows offline error immediately without cache and retries on Thử lại', (
      WidgetTester tester,
    ) async {
      final apiClient = _FakeApiClient(successBody: _sampleCatalogJson('Truyện Dành Cho Bạn'));

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            apiClientProvider.overrideWithValue(apiClient),
            monetizationServiceProvider.overrideWithValue(MonetizationService(client: apiClient)),
          ],
          child: MaterialApp(theme: AppTheme.lightTheme, home: const ForYouPage()),
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(find.text('Không thể kết nối đến máy chủ'), findsOneWidget);
      expect(find.text('Thử lại'), findsOneWidget);
      expect(find.byType(HomeSkeleton), findsNothing);
      expect(apiClient.catalogGetCalls, 1);

      apiClient.shouldFail = false;
      await tester.tap(find.text('Thử lại'));
      await tester.pump();
      await tester.pump();

      expect(apiClient.catalogGetCalls, 2);
      expect(find.text('Truyện Dành Cho Bạn'), findsWidgets);
    });
  });
}
