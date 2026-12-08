/// Dựng chuỗi VietQR (chuẩn NAPAS / EMVCo) ngay trên máy từ thông tin đơn thanh toán.
///
/// Backend trả `qrCodeUrl` dạng `https://img.vietqr.io/image/{BIN}-{STK}-{mẫu}.png?amount=&addInfo=`,
/// nhưng địa chỉ đó chuyển hướng (301) sang ảnh **SVG** — `Image`/`CachedNetworkImage` không giải mã được SVG
/// (mã QR hiện ảnh hỏng, không quét được), và trên web bước chuyển hướng còn thiếu CORS.
/// Bản web dùng thẻ `<img>` nên không gặp lỗi này. Ở mobile ta tự vẽ mã bằng `qr_flutter` với cùng dữ liệu.
class VietQrPayload {
  final String bankBin;
  final String accountNumber;
  final int? amountVnd;
  final String? addInfo;

  const VietQrPayload({required this.bankBin, required this.accountNumber, this.amountVnd, this.addInfo});

  /// Đọc BIN ngân hàng, số tài khoản, số tiền, nội dung CK từ `qrCodeUrl` của img.vietqr.io.
  /// [amountVnd] / [addInfo] truyền vào được ưu tiên hơn giá trị trong URL. Trả về null nếu URL không đúng dạng.
  static VietQrPayload? fromImageUrl(String? url, {int? amountVnd, String? addInfo}) {
    if (url == null || url.isEmpty) return null;
    final uri = Uri.tryParse(url);
    if (uri == null || uri.pathSegments.isEmpty) return null;
    // {BIN}-{STK}-{mẫu}.{đuôi}
    final file = uri.pathSegments.last;
    final dot = file.lastIndexOf('.');
    final parts = (dot > 0 ? file.substring(0, dot) : file).split('-');
    if (parts.length < 2) return null;
    final bin = parts[0];
    final account = parts[1];
    if (!RegExp(r'^\d{6}$').hasMatch(bin) || !RegExp(r'^[0-9A-Za-z]{1,19}$').hasMatch(account)) return null;
    final amount = amountVnd ?? int.tryParse(uri.queryParameters['amount'] ?? '');
    final info = addInfo ?? uri.queryParameters['addInfo'];
    return VietQrPayload(bankBin: bin, accountNumber: account, amountVnd: amount, addInfo: info);
  }

  static String _tlv(String id, String value) => '$id${value.length.toString().padLeft(2, '0')}$value';

  /// Chuỗi mã hoá vào QR (quét được bằng ứng dụng ngân hàng VN).
  String encode() {
    final beneficiary = _tlv('00', bankBin) + _tlv('01', accountNumber);
    final merchant = _tlv('00', 'A000000727') + _tlv('01', beneficiary) + _tlv('02', 'QRIBFTTA');
    final hasAmount = amountVnd != null && amountVnd! > 0;
    final info = addInfo?.trim();
    final buffer = StringBuffer()
      ..write(_tlv('00', '01'))
      ..write(_tlv('01', hasAmount ? '12' : '11'))
      ..write(_tlv('38', merchant))
      ..write(_tlv('53', '704'))
      ..write(hasAmount ? _tlv('54', '$amountVnd') : '')
      ..write(_tlv('58', 'VN'))
      ..write(info != null && info.isNotEmpty ? _tlv('62', _tlv('08', info)) : '')
      ..write('6304');
    final body = buffer.toString();
    return '$body${crc16(body)}';
  }

  /// CRC-16/CCITT-FALSE (poly 0x1021, init 0xFFFF) theo EMVCo, 4 ký tự hex in hoa.
  static String crc16(String data) {
    var crc = 0xFFFF;
    for (final byte in data.codeUnits) {
      crc ^= (byte & 0xFF) << 8;
      for (var i = 0; i < 8; i++) {
        crc = (crc & 0x8000) != 0 ? ((crc << 1) ^ 0x1021) & 0xFFFF : (crc << 1) & 0xFFFF;
      }
    }
    return crc.toRadixString(16).toUpperCase().padLeft(4, '0');
  }
}
