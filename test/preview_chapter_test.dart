import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:panelforge/models/api_dtos.dart';
import 'package:panelforge/navigation/app_router.dart';
import 'package:panelforge/navigation/read_guard.dart';
import 'package:panelforge/providers/api_providers.dart';
import 'package:panelforge/screens/auth/login_page.dart';
import 'package:panelforge/screens/review/preview_chapter_page.dart';
import 'package:panelforge/services/preferences_service.dart';
import 'package:panelforge/services/preview_service.dart';
import 'package:panelforge/widgets/watermark_overlay.dart';

/// PNG 1x1 hợp lệ để Image.memory có dữ liệu thật.
final Uint8List _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
);

Map<String, dynamic> _chapterJson({String watermark = 'XEM THU · reviewer@studio.vn'}) => {
  'chapterId': 'ch-1',
  'seriesTitle': 'Đại Chiến Khung Tranh',
  'chapterNumber': 3,
  'chapterTitle': 'Bão cát',
  'readingDirection': 'LeftToRight',
  'recipientEmail': 'reviewer@studio.vn',
  'watermarkText': watermark,
  'expiresAt': DateTime.now().add(const Duration(days: 2)).toIso8601String(),
  'chapterVersion': 2,
  'pages': [
    {
      'pageId': 'page-1',
      'pageNumber': 1,
      'assetReferenceId': 'a1',
      'versionNumber': 1,
      'imageUrl': '/api/preview/images?token=img-1',
      'panels': [
        {'panelId': 'panel-1', 'panelNumber': 1, 'boundingBox': '{"x":0.1,"y":0.1,"w":0.8,"h":0.3}'},
        {'panelId': 'panel-2', 'panelNumber': 2, 'boundingBox': '{"x":0.1,"y":0.5,"w":0.8,"h":0.3}'},
      ],
    },
    {
      'pageId': 'page-2',
      'pageNumber': 2,
      'assetReferenceId': 'a2',
      'versionNumber': 1,
      'imageUrl': '/api/preview/images?token=img-2',
      'panels': [],
    },
  ],
};

class FakePreviewApi implements PreviewApi {
  /// Mỗi lần gọi /open lấy phần tử kế tiếp (phần tử cuối dùng lại mãi).
  final List<Object> openResults;
  final List<Object> feedbackResults;
  final List<String> openTokens = [];
  final List<String> imageUrls = [];
  final List<Map<String, dynamic>> feedbackBodies = [];

  FakePreviewApi({required this.openResults, List<Object>? feedbackResults})
      : feedbackResults = feedbackResults ?? [const {}];

  Object _next(List<Object> list, int i) => list[i < list.length ? i : list.length - 1];

  @override
  Future<PreviewChapterDto> open(String token) async {
    final r = _next(openResults, openTokens.length);
    openTokens.add(token);
    if (r is Exception) throw r;
    return PreviewChapterDto.fromJson(r as Map<String, dynamic>);
  }

  @override
  Future<Uint8List> fetchImage(String imageUrl) async {
    imageUrls.add(imageUrl);
    return _png;
  }

  @override
  Future<PreviewFeedbackDto> submitFeedback(PreviewFeedbackRequest request) async {
    final r = _next(feedbackResults, feedbackBodies.length);
    feedbackBodies.add(request.toJson());
    if (r is Exception) throw r;
    return PreviewFeedbackDto.fromJson({'id': 'fb-1', 'message': request.message, 'status': 'Pending'});
  }
}

const _forbidden = PreviewException(PreviewErrorKind.invalidLink, kPreviewInvalidLinkMessage, statusCode: 403);
const _offline = PreviewException(PreviewErrorKind.network, 'Không kết nối được máy chủ. Kiểm tra mạng rồi thử lại.');

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _pumpPage(WidgetTester tester, FakePreviewApi api, {String token = 'tok-123'}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [previewApiProvider.overrideWithValue(api)],
      child: MaterialApp(home: PreviewChapterPage(token: token)),
    ),
  );
  await _settle(tester);
}

Future<void> _sendFeedback(WidgetTester tester, {String message = 'Khung này thiếu bóng đổ', String? name}) async {
  if (name != null) {
    await tester.enterText(find.byKey(const Key('preview-reviewer-name')), name);
  }
  await tester.enterText(find.byKey(const Key('preview-feedback-message')), message);
  await tester.ensureVisible(find.byKey(const Key('preview-feedback-submit')));
  await tester.tap(find.byKey(const Key('preview-feedback-submit')));
  await _settle(tester);
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await PreferencesService.init();
  });

  group('PreviewChapterPage (F-22)', () {
    testWidgets('link hợp lệ → tên chương, trang và watermark từ API', (tester) async {
      final api = FakePreviewApi(openResults: [_chapterJson()]);
      await _pumpPage(tester, api);

      expect(api.openTokens, ['tok-123']);
      expect(find.text('Đại Chiến Khung Tranh'), findsOneWidget);
      expect(find.text('Chương 3: Bão cát'), findsOneWidget);
      expect(find.byKey(const Key('preview-page-image-page-1')), findsOneWidget);
      expect(api.imageUrls, contains('/api/preview/images?token=img-1'));

      final watermark = tester.widget<WatermarkOverlay>(find.byKey(const Key('preview-watermark-page-1')));
      expect(watermark.text, 'XEM THU · reviewer@studio.vn');
      // Không có công tắc tắt watermark.
      expect(find.byType(Switch), findsNothing);
      expect(find.byKey(const Key('preview-error-invalid')), findsNothing);
    });

    testWidgets('watermarkText trống → dùng chữ mặc định', (tester) async {
      final api = FakePreviewApi(openResults: [_chapterJson(watermark: '  ')]);
      await _pumpPage(tester, api);

      final watermark = tester.widget<WatermarkOverlay>(find.byKey(const Key('preview-watermark-page-1')));
      expect(watermark.text, kPreviewWatermarkFallback);
      expect(kPreviewWatermarkFallback, 'PANELFORGE CONFIDENTIAL PREVIEW');
    });

    testWidgets('403 → màn link không hợp lệ, không tải ảnh nào', (tester) async {
      final api = FakePreviewApi(openResults: [_forbidden]);
      await _pumpPage(tester, api);

      expect(find.byKey(const Key('preview-error-invalid')), findsOneWidget);
      expect(find.text('Link xem thử không hợp lệ, đã hết hạn hoặc đã bị thu hồi'), findsOneWidget);
      expect(find.byType(Image), findsNothing);
      expect(find.byType(WatermarkOverlay), findsNothing);
      expect(api.imageUrls, isEmpty);
      expect(find.byKey(const Key('preview-retry')), findsNothing);
      expect(find.byKey(const Key('preview-loading')), findsNothing);
    });

    testWidgets('mất mạng → thông báo + Thử lại, bấm Thử lại thì mở được', (tester) async {
      final api = FakePreviewApi(openResults: [_offline, _chapterJson()]);
      await _pumpPage(tester, api);

      expect(find.byKey(const Key('preview-error-network')), findsOneWidget);
      expect(find.byKey(const Key('preview-loading')), findsNothing);
      expect(api.imageUrls, isEmpty);

      await tester.tap(find.byKey(const Key('preview-retry')));
      await _settle(tester);

      expect(api.openTokens.length, 2);
      expect(find.byKey(const Key('preview-error-network')), findsNothing);
      expect(find.byKey(const Key('preview-page-image-page-1')), findsOneWidget);
    });

    testWidgets('góp ý cho khung đã chọn → body có pageId + panelId + reviewerName', (tester) async {
      final api = FakePreviewApi(openResults: [_chapterJson()]);
      await _pumpPage(tester, api);

      await tester.tap(find.byKey(const Key('preview-panel-panel-2')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('preview-feedback-button')));
      await _settle(tester);

      expect(find.text('Khung đã chọn (Trang 1 · Khung 2)'), findsOneWidget);
      await _sendFeedback(tester, name: 'Linh');

      expect(api.feedbackBodies, [
        {
          'token': 'tok-123',
          'message': 'Khung này thiếu bóng đổ',
          'pageId': 'page-1',
          'panelId': 'panel-2',
          'reviewerName': 'Linh',
        },
      ]);
      expect(find.text('Đã gửi góp ý'), findsOneWidget);
    });

    testWidgets('góp ý Trang này → chỉ pageId; Cả chương → không pageId/panelId', (tester) async {
      final api = FakePreviewApi(openResults: [_chapterJson()]);
      await _pumpPage(tester, api);

      await tester.tap(find.byKey(const Key('preview-feedback-button')));
      await _settle(tester);
      // Chưa chọn khung → phạm vi mặc định là Trang này, chip Khung bị khoá.
      expect(tester.widget<ChoiceChip>(find.byKey(const Key('preview-scope-page'))).selected, isTrue);
      expect(tester.widget<ChoiceChip>(find.byKey(const Key('preview-scope-panel'))).onSelected, isNull);
      await _sendFeedback(tester, message: 'Trang 1 hơi tối');

      await tester.tap(find.byKey(const Key('preview-feedback-button')));
      await _settle(tester);
      await tester.tap(find.byKey(const Key('preview-scope-chapter')));
      await tester.pump();
      await _sendFeedback(tester, message: 'Nhịp truyện tốt');

      expect(api.feedbackBodies, [
        {'token': 'tok-123', 'message': 'Trang 1 hơi tối', 'pageId': 'page-1'},
        {'token': 'tok-123', 'message': 'Nhịp truyện tốt'},
      ]);
    });

    testWidgets('nội dung góp ý bắt buộc', (tester) async {
      final api = FakePreviewApi(openResults: [_chapterJson()]);
      await _pumpPage(tester, api);

      await tester.tap(find.byKey(const Key('preview-feedback-button')));
      await _settle(tester);
      await _sendFeedback(tester, message: '   ');

      expect(api.feedbackBodies, isEmpty);
      expect(find.text('Nhập nội dung góp ý'), findsOneWidget);
    });

    testWidgets('gửi góp ý bị 403 (link vừa thu hồi) → màn lỗi, không còn ảnh', (tester) async {
      final api = FakePreviewApi(openResults: [_chapterJson()], feedbackResults: [_forbidden]);
      await _pumpPage(tester, api);

      await tester.tap(find.byKey(const Key('preview-feedback-button')));
      await _settle(tester);
      await _sendFeedback(tester);

      expect(find.byKey(const Key('preview-error-invalid')), findsOneWidget);
      expect(find.text('Link xem thử không hợp lệ, đã hết hạn hoặc đã bị thu hồi'), findsOneWidget);
      expect(find.byType(Image), findsNothing);
      expect(find.text('Đã gửi góp ý'), findsNothing);
    });
  });

  group('Route /review/invite/:token', () {
    testWidgets('mở được khi chưa đăng nhập, không bị đẩy sang /login', (tester) async {
      final api = FakePreviewApi(openResults: [_chapterJson()]);
      late ProviderContainer container;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [previewApiProvider.overrideWithValue(api)],
          child: Consumer(
            builder: (context, ref, _) {
              container = ProviderScope.containerOf(context);
              return MaterialApp.router(routerConfig: ref.watch(appRouterProvider));
            },
          ),
        ),
      );
      expect(canReadChapters(container.read(authStateProvider)), isFalse);

      final router = container.read(appRouterProvider);
      router.go('/review/invite/abc-XYZ_09');
      await _settle(tester);

      expect(find.byType(PreviewChapterPage), findsOneWidget);
      expect(find.byType(LoginPage), findsNothing);
      expect(router.routerDelegate.currentConfiguration.uri.toString(), '/review/invite/abc-XYZ_09');
      expect(api.openTokens, ['abc-XYZ_09']);
    });

    test('webPreviewInitialLocation chỉ áp dụng cho Flutter web', () {
      // Test chạy trên VM (không phải web) → luôn null, router giữ '/'.
      expect(webPreviewInitialLocation(Uri.parse('http://localhost:8080/review/invite/abc')), isNull);
    });
  });

  group('PreviewService', () {
    test('mapPreviewError: 403 → invalidLink, mất mạng → network, 400 → lỗi máy chủ', () {
      final req = RequestOptions(path: '/api/preview/open');
      DioException withStatus(int code, [dynamic data]) => DioException(
            requestOptions: req,
            response: Response(requestOptions: req, statusCode: code, data: data),
            type: DioExceptionType.badResponse,
          );

      expect(mapPreviewError(withStatus(403)).kind, PreviewErrorKind.invalidLink);
      expect(mapPreviewError(withStatus(403)).message, kPreviewInvalidLinkMessage);
      expect(
        mapPreviewError(DioException(requestOptions: req, type: DioExceptionType.connectionError)).kind,
        PreviewErrorKind.network,
      );
      expect(mapPreviewError(withStatus(503)).kind, PreviewErrorKind.network);
      final bad = mapPreviewError(withStatus(400, {'error': 'Nội dung quá dài'}));
      expect(bad.kind, PreviewErrorKind.other);
      expect(bad.message, 'Nội dung quá dài');
    });

    test('PreviewService gửi request không kèm Authorization', () async {
      final seen = <RequestOptions>[];
      final dio = Dio()
        ..interceptors.add(InterceptorsWrapper(onRequest: (o, h) {
          seen.add(o);
          h.resolve(Response(requestOptions: o, statusCode: o.path.endsWith('/feedback') ? 201 : 200, data: o.path.endsWith('/open') ? _chapterJson() : {'id': 'fb'}));
        }));
      final service = PreviewService(dio: dio);
      await service.open(' tok ');
      await service.submitFeedback(const PreviewFeedbackRequest(token: 'tok', message: 'ok', pageId: 'p1'));

      expect(seen.map((o) => o.path), [endsWith('/api/preview/open'), endsWith('/api/preview/feedback')]);
      expect(seen.first.data, {'token': 'tok'});
      expect(seen.last.data, {'token': 'tok', 'message': 'ok', 'pageId': 'p1'});
      for (final o in seen) {
        expect(o.headers.keys.map((k) => k.toLowerCase()), isNot(contains('authorization')));
      }
    });
  });
}
