/// Hàm chữ dùng chung cho chi tiết truyện, trình đọc và màn Truyện đã tải.
library;

String timeAgo(DateTime? time) {
  if (time == null) return 'Mới';
  final diff = DateTime.now().difference(time);
  if (diff.inMinutes < 1) return 'Vừa Xong';
  if (diff.inMinutes < 60) return '${diff.inMinutes} Phút Trước';
  if (diff.inHours < 24) return '${diff.inHours} Giờ Trước';
  if (diff.inDays < 30) return '${diff.inDays} Ngày Trước';
  return '${time.day.toString().padLeft(2, '0')}/${time.month.toString().padLeft(2, '0')}/${time.year}';
}

/// Tên riêng của chương để làm phụ đề: bỏ tiền tố "Chương N:" mà Backend ghép sẵn ("Chương 2: Huyết Chiến" → "Huyết Chiến").
/// Trả chuỗi rỗng khi chương không có tên riêng.
String chapterSubtitle(String title) {
  final stripped = title.replaceFirst(RegExp(r'^\s*Chương\s*[\d.]+\s*[:\-–.]?\s*', caseSensitive: false), '');
  return stripped.trim();
}
