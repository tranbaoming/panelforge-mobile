/// Bảng xếp hạng công khai `GET /api/catalog/rankings` (TASK-35, docs/api/catalog-ranking-api.md của BE).
library;

/// Kỳ xếp hạng: Ngày / Tuần / Tháng theo lịch giờ Việt Nam.
enum RankingPeriod {
  day('Ngày', 'day'),
  week('Tuần', 'week'),
  month('Tháng', 'month');

  const RankingPeriod(this.label, this.apiValue);
  final String label;
  final String apiValue;
}

/// Biến động hạng so với kỳ trước.
enum MovementState { up, down, unchanged, isNew, unavailable }

class RankingMovement {
  const RankingMovement(this.state, {this.delta});

  final MovementState state;

  /// previousRank − currentRank: dương = lên hạng.
  final int? delta;

  static const unavailable = RankingMovement(MovementState.unavailable);

  factory RankingMovement.fromJson(Map<String, dynamic>? json) {
    if (json == null) return unavailable;
    final state = switch ((json['state'] as String? ?? '').toUpperCase()) {
      'UP' => MovementState.up,
      'DOWN' => MovementState.down,
      'UNCHANGED' => MovementState.unchanged,
      'NEW' => MovementState.isNew,
      _ => MovementState.unavailable,
    };
    return RankingMovement(state, delta: (json['delta'] as num?)?.toInt());
  }
}

class RankingEntry {
  const RankingEntry({
    required this.rank,
    required this.seriesId,
    required this.seriesTitle,
    required this.readCount,
    this.coverUrl,
    this.studioName = '',
    this.genres = const [],
    this.movement = RankingMovement.unavailable,
  });

  final int rank;
  final String seriesId;
  final String seriesTitle;
  final int readCount;
  final String? coverUrl;
  final String studioName;
  final List<String> genres;
  final RankingMovement movement;

  factory RankingEntry.fromJson(Map<String, dynamic> json) => RankingEntry(
    rank: (json['rank'] as num?)?.toInt() ?? 0,
    seriesId: json['seriesId']?.toString() ?? '',
    seriesTitle: json['seriesTitle'] as String? ?? '',
    readCount: (json['readCount'] as num?)?.toInt() ?? 0,
    coverUrl: json['seriesCoverUrl'] as String?,
    studioName: json['studioName'] as String? ?? '',
    genres: [for (final g in (json['genres'] as List? ?? const [])) g.toString()],
    movement: RankingMovement.fromJson(json['movement'] as Map<String, dynamic>?),
  );
}

class RankingResult {
  const RankingResult(this.items, {this.movementAvailable = false, this.fromCatalog = false});

  final List<RankingEntry> items;
  final bool movementAvailable;

  /// true khi API xếp hạng không trả lời và danh sách được tính từ catalog (không có biến động hạng).
  final bool fromCatalog;

  factory RankingResult.fromJson(Map<String, dynamic> json) => RankingResult([
    for (final e in (json['items'] as List? ?? const [])) RankingEntry.fromJson(e as Map<String, dynamic>),
  ], movementAvailable: json['movementAvailable'] == true);
}
