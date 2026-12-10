import 'dart:js_interop';

/// Bản Web: gọi `window.pfFirebaseGoogleSignIn()` trong `web/firebase_google_auth.js`
/// (Firebase Auth signInWithPopup — cùng cách đăng nhập với panelforge-fe).
@JS('pfFirebaseGoogleSignIn')
external JSPromise<JSString?> _pfFirebaseGoogleSignIn();

@JS('pfFirebaseSignOut')
external JSPromise<JSAny?> _pfFirebaseSignOut();

/// Trả về Firebase ID token, hoặc null nếu người dùng đóng popup.
Future<String?> firebaseGoogleSignInWeb() async {
  try {
    final token = await _pfFirebaseGoogleSignIn().toDart;
    return token?.toDart;
  } catch (e) {
    // Lỗi JS (`Error: <thông điệp>`) → chỉ giữ thông điệp tiếng Việt để hiện trên màn Đăng nhập.
    throw FirebaseWebAuthException(e.toString().replaceFirst(RegExp(r'^Error:\s*'), ''));
  }
}

class FirebaseWebAuthException implements Exception {
  final String message;
  const FirebaseWebAuthException(this.message);

  @override
  String toString() => message;
}

/// Đăng xuất phiên Firebase trên trình duyệt.
Future<void> firebaseSignOutWeb() async {
  try {
    await _pfFirebaseSignOut().toDart;
  } catch (_) {}
}
