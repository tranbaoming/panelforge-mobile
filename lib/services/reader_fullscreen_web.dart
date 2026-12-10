import 'dart:js_interop';

/// Bản Web: dùng Fullscreen API của trình duyệt (`web/reader_web.js`).
@JS('pfToggleFullscreen')
external void _pfToggleFullscreen();

@JS('pfExitFullscreen')
external void _pfExitFullscreen();

@JS('pfIsFullscreen')
external bool _pfIsFullscreen();

bool platformIsFullscreen() {
  try {
    return _pfIsFullscreen();
  } catch (_) {
    return false;
  }
}

Future<void> platformToggleFullscreen() async {
  try {
    _pfToggleFullscreen();
  } catch (_) {}
}

Future<void> platformExitFullscreen() async {
  try {
    _pfExitFullscreen();
  } catch (_) {}
}
