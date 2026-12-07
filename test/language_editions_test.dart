import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:panelforge/models/api_dtos.dart';
import 'package:panelforge/models/comic_model.dart';
import 'package:panelforge/services/preferences_service.dart';
import 'package:panelforge/widgets/edition_language_menu.dart';
import 'package:panelforge/widgets/series_rating_bar.dart';

SeriesItem _series() => const SeriesItem(
  id: 'series-1',
  title: 'Moon Blade',
  author: 'Studio Moon',
  artist: 'Studio Moon',
  format: ComicFormat.manga,
  coverGradientStart: '0xFF000000',
  coverGradientEnd: '0xFF000000',
  synopsisQuote: '',
  fullSynopsis: '',
  views: 0,
  readProgressChapter: 0,
  totalChapters: 1,
  genres: ['Action'],
  chapters: [],
  editorialNote: '',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await PreferencesService.init();
  });

  test('Đọc bản ngôn ngữ + giá theo ngôn ngữ từ API chương và chi tiết bộ truyện', () {
    final read = PublicChapterReadDto.fromJson({
      'id': 'chap-1',
      'seriesId': 'series-1',
      'seriesTitle': 'Moon Blade',
      'readingDirection': 'LeftToRight',
      'chapterNumber': 1,
      'isLocked': true,
      'priceVnd': 15000,
      'isUnlocked': true,
      'language': 'en',
      'languages': [
        {'language': 'vi', 'priceVnd': 10000, 'isUnlocked': false},
        {'language': 'en', 'priceVnd': 15000, 'isUnlocked': true},
      ],
      'pages': const [],
    });
    expect(read.language, 'en');
    expect(read.languages.map((l) => l.language), ['vi', 'en']);
    expect(read.languages.first.isUnlocked, isFalse);
    expect(read.toJson()['languages'], hasLength(2));

    final detail = PublicSeriesDetailDto.fromJson({
      'id': 'series-1',
      'title': 'Moon Blade',
      'genre': 'Action',
      'format': 'Manga',
      'readingDirection': 'LeftToRight',
      'studioName': 'Studio Moon',
      'ratingAverage': 4.5,
      'ratingCount': 2,
      'myRating': 5,
      'chapters': [
        {
          'id': 'chap-1',
          'chapterNumber': 1,
          'isLocked': true,
          'priceVnd': 10000,
          'languages': [
            {'language': 'vi', 'priceVnd': 10000, 'isUnlocked': false},
          ],
        },
      ],
    });
    expect(detail.ratingAverage, 4.5);
    expect(detail.myRating, 5);
    expect(detail.chapters.single.languages.single.priceVnd, 10000);
  });

  test('Yêu cầu mua chương gửi kèm ngôn ngữ; ngôn ngữ đọc lưu trong Preferences (vi/en/ja)', () async {
    expect(const UnlockChapterRequest(chapterId: 'c', language: 'ja').toJson()['language'], 'ja');
    expect(kContentLanguages, ['vi', 'en', 'ja']);

    expect(PreferencesService.getContentLanguage(), 'vi');
    await PreferencesService.setContentLanguage('ja');
    expect(PreferencesService.getContentLanguage(), 'ja');

    // Ngôn ngữ không hỗ trợ (ko) tự rơi về vi
    await PreferencesService.setContentLanguage('ko');
    expect(PreferencesService.getContentLanguage(), 'vi');
  });

  test('Tên và thứ tự ngôn ngữ ấn bản biết tiếng Nhật (TASK-56.4)', () {
    expect(contentLanguageLabel('ja'), '日本語');
    expect(contentLanguageLabel('EN'), 'English');
    expect(contentLanguageLabel('vi'), 'Tiếng Việt');
    expect(contentLanguageLabel('ko'), 'KO');
    expect(orderContentLanguages(['ja', 'ko', 'vi', 'en']), ['vi', 'en', 'ja', 'ko']);
    expect(resolveReaderLanguage(published: ['vi', 'ja'], preferred: 'ja', original: 'vi'), 'ja');
    expect(resolveReaderLanguage(published: ['vi', 'ja'], preferred: 'en', original: 'vi'), 'vi');
  });

  test('Tên và thứ tự ngôn ngữ lấy từ danh mục BE khi đã tải (TASK-56.4)', () {
    final catalog = [
      {'code': 'vi', 'nativeName': 'Tiếng Việt (gốc)', 'isOriginal': true},
      {'code': 'ja', 'nativeName': 'Nihongo'},
      {'code': 'EN', 'nativeName': 'English (US)'},
    ].map(ContentLanguageDto.fromJson).toList();
    rememberContentLanguages(catalog);
    addTearDown(() => rememberContentLanguages(const []));

    expect(catalog.first.isOriginal, isTrue);
    expect(contentLanguageLabel('JA'), 'Nihongo');
    expect(contentLanguageLabel('en'), 'English (US)');
    expect(contentLanguageLabel('ko'), 'KO');
    expect(orderContentLanguages(['en', 'ko', 'ja', 'vi']), ['vi', 'ja', 'en', 'ko']);
  });

  test('Quyền mở khóa lưu riêng theo từng ấn bản ngôn ngữ (mua vi không tự mở en)', () async {
    await PreferencesService.addUnlockedChapterId('chap-10', language: 'vi');
    expect(PreferencesService.isChapterUnlocked('chap-10', language: 'vi'), isTrue);
    expect(PreferencesService.isChapterUnlocked('chap-10', language: 'en'), isFalse);

    await PreferencesService.addUnlockedChapterId('chap-10', language: 'en');
    expect(PreferencesService.isChapterUnlocked('chap-10', language: 'en'), isTrue);
  });

  test('ChapterItem hỗ trợ số chương thập phân (D9a) và giá theo ngôn ngữ', () {
    final dto = PublicChapterSummaryDto.fromJson({
      'id': 'chap-1.5',
      'chapterNumber': 1.5,
      'title': 'Ngoại truyện',
      'isLocked': true,
      'priceVnd': 5000,
      'isUnlocked': false,
      'languages': [
        {'language': 'vi', 'priceVnd': 5000, 'isUnlocked': true},
        {'language': 'en', 'priceVnd': 8000, 'isUnlocked': false},
      ],
    });
    final item = ChapterItem.fromPublicDto(dto);
    expect(item.chapterNumber, 1.5);
    expect(item.numberLabel, '1.5');
    expect(item.priceVndFor('vi'), 5000);
    expect(item.priceVndFor('en'), 8000);
    expect(item.isServerUnlockedFor('vi'), isTrue);
    expect(item.isServerUnlockedFor('en'), isFalse);
  });

  testWidgets('Menu bản ngôn ngữ hiện ổ khóa + giá cho bản chưa mua', (tester) async {
    String? picked;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: EditionLanguageMenu(
            current: 'vi',
            options: const [
              ChapterLanguageOption(language: 'vi'),
              ChapterLanguageOption(language: 'en', priceVnd: 15000, isUnlocked: false),
            ],
            onSelected: (l) => picked = l,
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('edition-language-menu')));
    await tester.pumpAndSettle();
    expect(find.text('English'), findsOneWidget);
    expect(find.byIcon(Icons.lock_rounded), findsOneWidget);

    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    expect(picked, 'en');
  });

  testWidgets('Menu ấn bản hiện bản tiếng Nhật bị khóa kèm giá và chọn được (TASK-56.4)', (tester) async {
    String? picked;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: EditionLanguageMenu(
            current: 'vi',
            options: const [
              ChapterLanguageOption(language: 'vi'),
              ChapterLanguageOption(language: 'en', isUnlocked: true),
              ChapterLanguageOption(language: 'ja', priceVnd: 12000, isUnlocked: false),
            ],
            onSelected: (l) => picked = l,
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('edition-language-menu')));
    await tester.pumpAndSettle();
    expect(find.text('日本語'), findsOneWidget);
    expect(find.byIcon(Icons.lock_rounded), findsOneWidget);
    expect(find.text(formatVnd(12000)), findsOneWidget);

    await tester.tap(find.text('日本語'));
    await tester.pumpAndSettle();
    expect(picked, 'ja');
  });

  testWidgets('Thanh đánh giá hiện điểm trung bình và sao của tôi', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(body: SeriesRatingBar(series: _series(), average: 4.5, count: 2, myRating: 4)),
        ),
      ),
    );

    expect(find.text('4.5'), findsOneWidget);
    expect(find.text('(2 đánh giá)'), findsOneWidget);
    expect(find.byIcon(Icons.star_rounded), findsNWidgets(5)); // 1 biểu tượng điểm + 4 sao đã chọn
    expect(find.byIcon(Icons.star_outline_rounded), findsOneWidget);
  });

  group('resolveReaderLanguage', () {
    test('keeps the preferred language when that edition is published', () {
      expect(resolveReaderLanguage(published: ['ja', 'en'], preferred: 'en', original: 'ja'), 'en');
    });

    test('falls back to the series original language, not vi', () {
      expect(resolveReaderLanguage(published: ['en', 'ja'], preferred: 'vi', original: 'ja'), 'ja');
    });

    test('uses the first published edition when the original is not published', () {
      expect(resolveReaderLanguage(published: ['en'], preferred: 'vi', original: 'ja'), 'en');
    });

    test('keeps the original language when the chapter has no published edition', () {
      expect(resolveReaderLanguage(published: [], preferred: 'en', original: 'ja'), 'ja');
    });

    test('reads originalLanguage from the series detail payload', () {
      final dto = PublicSeriesDetailDto.fromJson({
        'id': 's1',
        'title': 'Moon Blade',
        'genre': 'Action',
        'format': 'Manga',
        'readingDirection': 0,
        'studioName': 'Studio Moon',
        'chapters': <dynamic>[],
        'originalLanguage': 'ja',
      });
      expect(dto.originalLanguage, 'ja');
    });
  });
}
