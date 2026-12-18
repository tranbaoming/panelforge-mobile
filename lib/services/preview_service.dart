import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/api_dtos.dart';
import 'api_config.dart';

/// Loại lỗi khi người duyệt bên ngoài mở link xem thử (F-22).
enum PreviewErrorKind {
  /// 403 (hoặc 401/404/410): token sai, hết hạn hoặc đã bị thu hồi.
  invalidLink,

  /// Mất mạng / hết thời gian chờ / máy chủ lỗi 5xx → cho phép "Thử lại".
  network,

  /// Lỗi khác (400 nội dung góp ý không hợp lệ, dữ liệu hỏng...).
  other,
}

class PreviewException implements Exception {
  final PreviewErrorKind kind;
  final String message;
  final int? statusCode;

  const PreviewException(this.kind, this.message, {this.statusCode});

  @override
  String toString() => message;
}

/// API xem thử chương cho người duyệt bên ngoài (`/api/preview/*`, AllowAnonymous).
///
/// Người duyệt không có tài khoản: service này dùng Dio riêng, KHÔNG có AuthInterceptor,
/// cookie hay header Authorization của phiên đăng nhập trong app. Ảnh trang chỉ giữ trong
/// bộ nhớ (không ghi đĩa) vì đây là bản chưa phát hành.
abstract class PreviewApi {
  Future<PreviewChapterDto> open(String token);

  /// Tải ảnh trang từ `imageUrl` của `/open` (`/api/preview/images?token=...`).
  Future<Uint8List> fetchImage(String imageUrl);

  Future<PreviewFeedbackDto> submitFeedback(PreviewFeedbackRequest request);
}

class PreviewService implements PreviewApi {
  PreviewService({Dio? dio})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 15),
              receiveTimeout: const Duration(seconds: 30),
              headers: {'Accept': 'application/json'},
            ),
          );

  final Dio _dio;

  static String get _apiBase => ApiConfig.apiBaseUrl;

  @override
  Future<PreviewChapterDto> open(String token) async {
    try {
      final res = await _dio.post<dynamic>('$_apiBase/preview/open', data: {'token': token.trim()});
      final data = res.data;
      if (data is! Map<String, dynamic>) {
        throw const PreviewException(PreviewErrorKind.other, 'Máy chủ trả dữ liệu xem thử không hợp lệ.');
      }
      return PreviewChapterDto.fromJson(data);
    } on DioException catch (e) {
      throw mapPreviewError(e);
    }
  }

  @override
  Future<Uint8List> fetchImage(String imageUrl) async {
    try {
      final res = await _dio.get<List<int>>(
        ApiConfig.resolveUrl(imageUrl),
        options: Options(responseType: ResponseType.bytes, headers: {'Accept': 'image/*'}),
      );
      return Uint8List.fromList(res.data ?? const []);
    } on DioException catch (e) {
      throw mapPreviewError(e);
    }
  }

  @override
  Future<PreviewFeedbackDto> submitFeedback(PreviewFeedbackRequest request) async {
    try {
      final res = await _dio.post<dynamic>('$_apiBase/preview/feedback', data: request.toJson());
      final data = res.data;
      return PreviewFeedbackDto.fromJson(data is Map<String, dynamic> ? data : const {});
    } on DioException catch (e) {
      throw mapPreviewError(e);
    }
  }
}

/// Chuyển lỗi Dio thành [PreviewException]. Tách riêng để test được.
PreviewException mapPreviewError(DioException e) {
  final status = e.response?.statusCode;
  if (status == 401 || status == 403 || status == 404 || status == 410) {
    return PreviewException(PreviewErrorKind.invalidLink, kPreviewInvalidLinkMessage, statusCode: status);
  }
  if (status == null || status >= 500) {
    return PreviewException(
      PreviewErrorKind.network,
      'Không kết nối được máy chủ. Kiểm tra mạng rồi thử lại.',
      statusCode: status,
    );
  }
  final body = e.response?.data;
  String? serverMessage;
  if (body is Map) {
    serverMessage = (body['error'] ?? body['message'] ?? body['title'])?.toString();
  }
  return PreviewException(
    PreviewErrorKind.other,
    (serverMessage != null && serverMessage.trim().isNotEmpty) ? serverMessage : 'Yêu cầu không thành công ($status).',
    statusCode: status,
  );
}

const String kPreviewInvalidLinkMessage = 'Link xem thử không hợp lệ, đã hết hạn hoặc đã bị thu hồi';

final previewApiProvider = Provider<PreviewApi>((ref) => PreviewService());
