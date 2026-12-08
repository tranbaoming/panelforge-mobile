import 'package:flutter/services.dart';

/// Bản native (Android / iOS / Desktop): ẩn thanh trạng thái & điều hướng hệ thống (immersive).
bool _immersive = false;

bool platformIsFullscreen() => _immersive;

Future<void> platformToggleFullscreen() async {
  _immersive = !_immersive;
  await SystemChrome.setEnabledSystemUIMode(_immersive ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge);
}

Future<void> platformExitFullscreen() async {
  if (!_immersive) return;
  _immersive = false;
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
}
