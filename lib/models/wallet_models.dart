import 'api_dtos.dart';

/// Trạng thái đơn nạp (`GET /api/wallet/orders`).
enum WalletOrderStatus {
  pending('Chờ thanh toán'),
  approved('Thành công'),
  rejected('Bị từ chối'),
  expired('Hết hạn');

  const WalletOrderStatus(this.label);
  final String label;

  static WalletOrderStatus parse(String? raw) => switch (raw?.toLowerCase()) {
    'approved' => approved,
    'rejected' => rejected,
    'expired' => expired,
    _ => pending,
  };
}

/// Một đơn nạp / hoàn tiền vào Ví (M10 "Lịch sử nạp").
class WalletOrder {
  final String orderCode;
  final int amountVnd;
  final WalletOrderStatus status;

  /// VietQR | GooglePlay | Admin.
  final String channel;
  final bool isRefund;
  final DateTime createdAt;
  final DateTime? confirmedAt;
  final DateTime? expiresAt;
  final String? rejectionReason;
  final String? qrCodeUrl;
  final String? bankBin;
  final String? accountNumber;
  final String? accountName;
  final String? transferContent;

  const WalletOrder({
    required this.orderCode,
    required this.amountVnd,
    required this.status,
    required this.channel,
    required this.createdAt,
    this.isRefund = false,
    this.confirmedAt,
    this.expiresAt,
    this.rejectionReason,
    this.qrCodeUrl,
    this.bankBin,
    this.accountNumber,
    this.accountName,
    this.transferContent,
  });

  factory WalletOrder.fromJson(Map<String, dynamic> json) {
    DateTime? date(String key) => json[key] == null ? null : DateTime.tryParse(json[key].toString());
    return WalletOrder(
      orderCode: json['orderCode']?.toString() ?? '',
      amountVnd: (json['amountVnd'] as num?)?.toInt() ?? 0,
      status: WalletOrderStatus.parse(json['status']?.toString()),
      channel: json['channel']?.toString() ?? 'VietQR',
      isRefund: json['type']?.toString().toLowerCase() == 'refund',
      createdAt: date('createdAt') ?? DateTime.fromMillisecondsSinceEpoch(0),
      confirmedAt: date('confirmedAt'),
      expiresAt: date('expiresAt'),
      rejectionReason: json['rejectionReason']?.toString(),
      qrCodeUrl: json['qrCodeUrl']?.toString(),
      bankBin: json['bankBin']?.toString(),
      accountNumber: json['accountNumber']?.toString(),
      accountName: json['accountName']?.toString(),
      transferContent: json['transferContent']?.toString(),
    );
  }

  /// Nhãn kênh hiển thị: VietQR / Google Play / Admin.
  String get channelLabel => switch (channel) {
    'GooglePlay' => 'Google Play',
    'Admin' => 'Admin',
    _ => 'VietQR',
  };

  /// Nhãn trạng thái; đơn hoàn tiền thành công là "Admin hoàn tiền".
  String get statusLabel => isRefund && status == WalletOrderStatus.approved ? 'Admin hoàn tiền' : status.label;

  /// Đơn VietQR đang chờ còn đủ thông tin để mở lại M9.
  bool get canResume => status == WalletOrderStatus.pending && channel == 'VietQR' && qrCodeUrl != null;

  TopupResponse toTopupResponse() => TopupResponse(
    orderId: orderCode,
    coins: amountVnd ~/ 100,
    amountVnd: amountVnd,
    qrCodeUrl: qrCodeUrl,
    accountNumber: accountNumber,
    accountName: accountName,
    transferContent: transferContent,
    createdAt: expiresAt?.subtract(TopupResponse.validFor) ?? createdAt,
  );
}

/// Một tập đã mua theo ấn bản (M11 "Truyện đã mua", `GET /api/wallet/purchases`).
class PurchasedEpisode {
  final String seriesId;
  final String seriesTitle;
  final String? seriesCoverUrl;
  final String chapterId;
  final num chapterNumber;
  final String? chapterTitle;
  final String language;
  final int pricePaidVnd;
  final DateTime unlockedAt;

  const PurchasedEpisode({
    required this.seriesId,
    required this.seriesTitle,
    required this.chapterId,
    required this.chapterNumber,
    required this.language,
    required this.pricePaidVnd,
    required this.unlockedAt,
    this.seriesCoverUrl,
    this.chapterTitle,
  });

  factory PurchasedEpisode.fromJson(Map<String, dynamic> json) => PurchasedEpisode(
    seriesId: json['seriesId']?.toString() ?? '',
    seriesTitle: json['seriesTitle']?.toString() ?? '',
    seriesCoverUrl: json['seriesCoverUrl']?.toString(),
    chapterId: json['chapterId']?.toString() ?? '',
    chapterNumber: (json['chapterNumber'] as num?) ?? 0,
    chapterTitle: json['chapterTitle']?.toString(),
    language: (json['language']?.toString() ?? 'vi').toLowerCase(),
    pricePaidVnd: (json['pricePaidVnd'] as num?)?.toInt() ?? 0,
    unlockedAt: DateTime.tryParse(json['unlockedAt']?.toString() ?? '') ?? DateTime.fromMillisecondsSinceEpoch(0),
  );
}
