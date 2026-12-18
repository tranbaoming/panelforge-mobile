import 'package:flutter/material.dart' show DateUtils;

/// Định dạng số / ngày theo cách viết trong mockup (tiếng Việt).
abstract final class PfFormat {
  /// 1.234.567 → "1,2 Tr"; 840.000 → "840 N"; 999 → "999".
  static String compact(int n) {
    if (n >= 1000000000) return '${_oneDecimal(n / 1000000000)} Tỷ';
    if (n >= 1000000) return '${_oneDecimal(n / 1000000)} Tr';
    if (n >= 1000) return '${_oneDecimal(n / 1000)} N';
    return '$n';
  }

  static String _oneDecimal(double v) {
    final s = v >= 100 ? v.toStringAsFixed(0) : v.toStringAsFixed(1);
    return s.endsWith('.0') ? s.substring(0, s.length - 2) : s.replaceAll('.', ',');
  }

  /// 450000 → "450.000đ".
  static String vnd(int amount, {bool signed = false}) {
    final abs = amount.abs().toString();
    final buf = StringBuffer();
    for (var i = 0; i < abs.length; i++) {
      if (i > 0 && (abs.length - i) % 3 == 0) buf.write('.');
      buf.write(abs[i]);
    }
    final sign = amount < 0 ? '−' : (signed && amount > 0 ? '+' : '');
    return '$sign$buf'
        'đ';
  }

  /// 12345 → "12.345".
  static String grouped(int n) => vnd(n).replaceAll('đ', '');

  /// Thứ viết tắt: T2 … T7, CN (DateTime.weekday 1 = thứ Hai).
  static String weekdayShort(int weekday) => weekday == DateTime.sunday ? 'CN' : 'T${weekday + 1}';

  /// "20:05".
  static String time(DateTime t) => '${_two(t.hour)}:${_two(t.minute)}';

  /// "16/12/2026".
  static String date(DateTime t) => '${_two(t.day)}/${_two(t.month)}/${t.year}';

  /// "16/12".
  static String dayMonth(DateTime t) => '${_two(t.day)}/${_two(t.month)}';

  /// Thời gian tương đối kiểu M12: "Vừa xong", "12 phút trước", "1 giờ trước", "Hôm qua", "3 ngày trước", rồi ngày.
  static String ago(DateTime t, {DateTime? now}) {
    final n = now ?? DateTime.now();
    final diff = n.difference(t);
    if (diff.inMinutes < 1) return 'Vừa xong';
    if (diff.inMinutes < 60) return '${diff.inMinutes} phút trước';
    final days = DateUtils.dateOnly(n).difference(DateUtils.dateOnly(t)).inDays;
    if (days == 0) return '${diff.inHours} giờ trước';
    if (days == 1) return 'Hôm qua';
    if (days < 7) return '$days ngày trước';
    return date(t);
  }

  /// Tiêu đề nhóm theo ngày: "HÔM NAY", "HÔM QUA", hoặc dd/MM/yyyy.
  static String dayHeading(DateTime t, {DateTime? now}) {
    final days = DateUtils.dateOnly(now ?? DateTime.now()).difference(DateUtils.dateOnly(t)).inDays;
    if (days == 0) return 'HÔM NAY';
    if (days == 1) return 'HÔM QUA';
    return date(t);
  }

  static String _two(int v) => v.toString().padLeft(2, '0');

  /// "Tập 36" cho số tập có thể lẻ (36.5).
  static String episode(num n) {
    final whole = n == n.truncate();
    return 'Tập ${whole ? n.toInt() : n.toString().replaceAll('.', ',')}';
  }
}
