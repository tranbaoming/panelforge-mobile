import '../models/notification_model.dart';
import 'api_client.dart';

/// Thông báo của chính người dùng — `NotificationsController` (`/api/notifications`, cần đăng nhập).
class NotificationService {
  final ApiClient _client;

  NotificationService(this._client);

  /// `GET /api/notifications?pageIndex=&pageSize=` (server giới hạn pageSize ≤ 50).
  Future<NotificationPage> getMine({int pageIndex = 1, int pageSize = 30}) async {
    final response = await _client.get(
      '/api/notifications',
      queryParameters: {'pageIndex': pageIndex, 'pageSize': pageSize},
    );
    final data = response.data;
    if (data is! Map<String, dynamic>) {
      throw ApiException('Máy chủ phản hồi không hợp lệ.', statusCode: response.statusCode);
    }
    return NotificationPage.fromJson(data);
  }

  /// `POST /api/notifications/{id}/read`.
  Future<void> markRead(String id) => _client.post('/api/notifications/$id/read');

  /// `POST /api/notifications/read-all`.
  Future<void> markAllRead() => _client.post('/api/notifications/read-all');

  static const _prefsPath = '/api/users/me/notification-preferences';

  /// `GET /api/users/me/notification-preferences` (TASK-43); null khi máy chủ cũ chưa có API (404).
  Future<Map<String, dynamic>?> getPreferences() async {
    try {
      final data = (await _client.get(_prefsPath)).data;
      return data is Map<String, dynamic> ? data : null;
    } on ApiException catch (e) {
      if (e.statusCode == 404) return null;
      rethrow;
    }
  }

  /// `PUT /api/users/me/notification-preferences`; máy chủ cũ (404) thì bỏ qua.
  Future<void> putPreferences(Map<String, dynamic> body) async {
    try {
      await _client.put(_prefsPath, data: body);
    } on ApiException catch (e) {
      if (e.statusCode != 404) rethrow;
    }
  }

  /// Múi giờ IANA cho giờ yên lặng: giờ Việt Nam khi máy ở UTC+7, không thì Etc/GMT theo độ lệch giờ chẵn
  /// (Flutter không cho tên múi giờ IANA của máy); lệch lẻ phút thì để máy chủ dùng mặc định.
  static String deviceTimeZone([DateTime? now]) {
    final offset = (now ?? DateTime.now()).timeZoneOffset;
    if (offset == const Duration(hours: 7)) return 'Asia/Ho_Chi_Minh';
    if (offset.inMinutes % 60 != 0) return 'Asia/Ho_Chi_Minh';
    final h = offset.inHours;
    if (h == 0) return 'UTC';
    // Ký hiệu Etc/GMT ngược dấu: UTC+9 = Etc/GMT-9.
    return h > 0 ? 'Etc/GMT-$h' : 'Etc/GMT+${-h}';
  }
}
