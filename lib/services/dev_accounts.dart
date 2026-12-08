import 'package:flutter/foundation.dart';

import 'api_config.dart';

/// Tài khoản dev có sẵn trong seed DB của Backend (PanelForge_FA26SE251 `docs/database/setup-database.md`),
/// dùng chung với bản web. Chỉ hiện nút đăng nhập nhanh ở bản debug trỏ vào máy chủ dev (localhost / emulator),
/// không bao giờ có trong bản release.
class DevAccount {
  final String email;
  final String label;
  final String note;

  const DevAccount(this.email, this.label, this.note);
}

class DevAccounts {
  /// Mật khẩu chung của tài khoản seed dev (chỉ có trên DB local).
  static const String seedPassword = 'Bnt123#';

  static const List<DevAccount> all = [
    DevAccount('reader@panelforge.com', 'Reader', 'Độc giả, Ví có sẵn tiền'),
    DevAccount('moderator@panelforge.com', 'Moderator', 'Ví 0đ, chưa mua chương'),
    DevAccount('producer@panelforge.com', 'Producer', 'Chủ Studio, duyệt thanh toán'),
    DevAccount('admin@panelforge.com', 'Admin', 'Quản trị hệ thống'),
    DevAccount('artist@panelforge.com', 'Artist', 'Thành viên Studio'),
    DevAccount('writer@panelforge.com', 'Writer', 'Thành viên Studio'),
    DevAccount('editor@panelforge.com', 'Editor', 'Thành viên Studio'),
    DevAccount('letterer@panelforge.com', 'Letterer', 'Thành viên Studio'),
  ];

  /// Bản debug + không truyền `API_BASE_URL` (máy chủ dev).
  static bool get enabled => kDebugMode && ApiConfig.usesDevServer;
}
