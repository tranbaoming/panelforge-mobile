import 'package:flutter_test/flutter_test.dart';
import 'package:panelforge/models/api_dtos.dart';

void main() {
  group('ApiReadingDirection.fromJson', () {
    test('readerLayout VerticalScroll keeps the vertical reader regardless of production direction', () {
      expect(
        ApiReadingDirection.fromJson({'readingDirection': 'LeftToRight', 'readerLayout': 'VerticalScroll'}),
        ApiReadingDirection.vertical,
      );
      expect(
        ApiReadingDirection.fromJson({'readingDirection': 'RightToLeft', 'readerLayout': 'VerticalScroll'}),
        ApiReadingDirection.vertical,
      );
    });

    test('Paged layout follows the production direction', () {
      expect(
        ApiReadingDirection.fromJson({'readingDirection': 'RightToLeft', 'readerLayout': 'Paged'}),
        ApiReadingDirection.rightToLeft,
      );
      expect(ApiReadingDirection.fromJson({'readingDirection': 'LeftToRight'}), ApiReadingDirection.leftToRight);
    });

    test('legacy Vertical direction from cache is still vertical', () {
      expect(ApiReadingDirection.fromJson({'readingDirection': 'Vertical'}), ApiReadingDirection.vertical);
    });

    test('chapter read DTO round-trips the vertical layout without a Vertical direction', () {
      final dto = PublicChapterReadDto.fromJson({
        'id': 'ch-1',
        'seriesId': 's-1',
        'seriesTitle': 'S',
        'chapterNumber': 1,
        'readingDirection': 'LeftToRight',
        'readerLayout': 'VerticalScroll',
        'pages': [],
      });
      final json = dto.toJson();

      expect(dto.readingDirection, ApiReadingDirection.vertical);
      expect(json['readingDirection'], 'LeftToRight');
      expect(json['readerLayout'], 'VerticalScroll');
      expect(PublicChapterReadDto.fromJson(json).readingDirection, ApiReadingDirection.vertical);
    });
  });
}
