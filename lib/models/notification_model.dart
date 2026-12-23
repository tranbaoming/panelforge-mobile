/// Thông báo trong ứng dụng (UC-14) — khớp `NotificationDto` của `GET /api/notifications`.
class AppNotification {
  final String id;
  final String type;
  final String title;
  final String message;
  final String? chapterId;
  final String? seriesId;
  final DateTime? readAt;
  final DateTime createdAt;

  /// Thông báo Ví của độc giả: mã đơn và số tiền (TASK-43).
  final String? orderCode;
  final int? amountVnd;

  /// Thông báo Tập mới: ngôn ngữ ấn bản đã lên.
  final String? language;

  const AppNotification({
    required this.id,
    required this.type,
    required this.title,
    required this.message,
    this.chapterId,
    this.seriesId,
    this.readAt,
    required this.createdAt,
    this.orderCode,
    this.amountVnd,
    this.language,
  });

  /// Loại thông báo cho độc giả mà máy chủ gửi (TASK-43).
  static const newEpisodeType = 'NewEpisode';
  static const walletTypes = {'WalletTopupApproved', 'WalletTopupRejected', 'WalletTopupExpired', 'WalletRefunded'};

  bool get isNewEpisode => type == newEpisodeType;
  bool get isWallet => walletTypes.contains(type);

  bool get isRead => readAt != null;

  AppNotification markedRead(DateTime at) => AppNotification(
    id: id,
    type: type,
    title: title,
    message: message,
    chapterId: chapterId,
    seriesId: seriesId,
    readAt: readAt ?? at,
    createdAt: createdAt,
    orderCode: orderCode,
    amountVnd: amountVnd,
    language: language,
  );

  factory AppNotification.fromJson(Map<String, dynamic> json) => AppNotification(
    id: json['id']?.toString() ?? '',
    // Server dùng JsonStringEnumConverter nên type là chuỗi; vẫn nhận số cho chắc.
    type: json['type']?.toString() ?? '',
    title: json['title']?.toString() ?? '',
    message: json['message']?.toString() ?? '',
    chapterId: json['chapterId']?.toString(),
    seriesId: json['seriesId']?.toString(),
    readAt: DateTime.tryParse(json['readAt']?.toString() ?? '')?.toLocal(),
    createdAt: DateTime.tryParse(json['createdAt']?.toString() ?? '')?.toLocal() ?? DateTime.now(),
    orderCode: json['orderCode']?.toString(),
    amountVnd: (json['amountVnd'] as num?)?.toInt(),
    language: json['language']?.toString(),
  );
}

/// Một trang thông báo kèm tổng số chưa đọc (`NotificationListDto`).
class NotificationPage {
  final List<AppNotification> items;
  final int totalCount;
  final int unreadCount;

  const NotificationPage({required this.items, required this.totalCount, required this.unreadCount});

  static const empty = NotificationPage(items: [], totalCount: 0, unreadCount: 0);

  factory NotificationPage.fromJson(Map<String, dynamic> json) => NotificationPage(
    items: [
      for (final item in (json['items'] as List? ?? const []))
        if (item is Map<String, dynamic>) AppNotification.fromJson(item),
    ],
    totalCount: (json['totalCount'] as num?)?.toInt() ?? 0,
    unreadCount: (json['unreadCount'] as num?)?.toInt() ?? 0,
  );
}

/// Tùy chọn thông báo của độc giả (M18). Lưu trên máy và đồng bộ `GET/PUT /api/users/me/notification-preferences`
/// (TASK-43); "Nhắc lịch ra tập" chỉ có trên máy.
class NotificationPrefs {
  /// Tập mới của truyện đang theo dõi ("Nhắc tôi" ở M17 = theo dõi).
  final bool newEpisodes;
  final bool scheduleReminders;
  final bool walletTransactions;
  final bool system;
  final bool quietHours;

  /// Phút trong ngày (0–1439).
  final int quietStartMinute;
  final int quietEndMinute;

  /// Bộ truyện đã tắt thông báo riêng.
  final Set<String> mutedSeriesIds;

  const NotificationPrefs({
    this.newEpisodes = true,
    this.scheduleReminders = true,
    this.walletTransactions = true,
    this.system = true,
    this.quietHours = false,
    this.quietStartMinute = 22 * 60,
    this.quietEndMinute = 7 * 60,
    this.mutedSeriesIds = const {},
  });

  bool allowsSeries(String seriesId) => newEpisodes && !mutedSeriesIds.contains(seriesId);

  /// Giờ yên lặng có bao trùm thời điểm [at] (kể cả khoảng qua nửa đêm) hay không.
  bool isQuietAt(DateTime at) {
    if (!quietHours) return false;
    final m = at.hour * 60 + at.minute;
    return quietStartMinute <= quietEndMinute
        ? m >= quietStartMinute && m < quietEndMinute
        : m >= quietStartMinute || m < quietEndMinute;
  }

  NotificationPrefs copyWith({
    bool? newEpisodes,
    bool? scheduleReminders,
    bool? walletTransactions,
    bool? system,
    bool? quietHours,
    int? quietStartMinute,
    int? quietEndMinute,
    Set<String>? mutedSeriesIds,
  }) => NotificationPrefs(
    newEpisodes: newEpisodes ?? this.newEpisodes,
    scheduleReminders: scheduleReminders ?? this.scheduleReminders,
    walletTransactions: walletTransactions ?? this.walletTransactions,
    system: system ?? this.system,
    quietHours: quietHours ?? this.quietHours,
    quietStartMinute: quietStartMinute ?? this.quietStartMinute,
    quietEndMinute: quietEndMinute ?? this.quietEndMinute,
    mutedSeriesIds: mutedSeriesIds ?? this.mutedSeriesIds,
  );

  Map<String, dynamic> toJson() => {
    'newEpisodes': newEpisodes,
    'scheduleReminders': scheduleReminders,
    'walletTransactions': walletTransactions,
    'system': system,
    'quietHours': quietHours,
    'quietStartMinute': quietStartMinute,
    'quietEndMinute': quietEndMinute,
    'mutedSeriesIds': mutedSeriesIds.toList(),
  };

  /// Thân `PUT /api/users/me/notification-preferences`. Giờ yên lặng tắt → null.
  Map<String, dynamic> toServerJson({required String timeZone}) => {
    'newEpisodes': newEpisodes,
    'walletTransactions': walletTransactions,
    'system': system,
    'quietHours': quietHours ? {'start': _hhmm(quietStartMinute), 'end': _hhmm(quietEndMinute)} : null,
    'mutedSeriesIds': mutedSeriesIds.toList(),
    'timeZone': timeZone,
  };

  /// Gộp tùy chọn máy chủ vào bản trên máy: máy chủ thắng, giữ phần chỉ có trên máy (nhắc lịch, giờ yên lặng đã chọn).
  NotificationPrefs mergeServer(Map<String, dynamic> json) {
    final quiet = json['quietHours'];
    final start = quiet is Map ? _minute(quiet['start']) : null;
    final end = quiet is Map ? _minute(quiet['end']) : null;
    final muted = json['mutedSeriesIds'];
    return copyWith(
      newEpisodes: json['newEpisodes'] as bool?,
      walletTransactions: json['walletTransactions'] as bool?,
      system: json['system'] as bool?,
      quietHours: start != null && end != null,
      quietStartMinute: start,
      quietEndMinute: end,
      mutedSeriesIds: muted is List ? {for (final id in muted) id.toString()} : null,
    );
  }

  static String _hhmm(int m) => '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';

  static int? _minute(Object? hhmm) {
    final parts = hhmm?.toString().split(':');
    if (parts == null || parts.length != 2) return null;
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    return h == null || m == null || h < 0 || h > 23 || m < 0 || m > 59 ? null : h * 60 + m;
  }

  factory NotificationPrefs.fromJson(Map<String, dynamic> json) {
    const d = NotificationPrefs();
    return NotificationPrefs(
      newEpisodes: json['newEpisodes'] as bool? ?? d.newEpisodes,
      scheduleReminders: json['scheduleReminders'] as bool? ?? d.scheduleReminders,
      walletTransactions: json['walletTransactions'] as bool? ?? d.walletTransactions,
      system: json['system'] as bool? ?? d.system,
      quietHours: json['quietHours'] as bool? ?? d.quietHours,
      quietStartMinute: (json['quietStartMinute'] as num?)?.toInt() ?? d.quietStartMinute,
      quietEndMinute: (json['quietEndMinute'] as num?)?.toInt() ?? d.quietEndMinute,
      mutedSeriesIds: {for (final id in (json['mutedSeriesIds'] as List? ?? const [])) id.toString()},
    );
  }
}
