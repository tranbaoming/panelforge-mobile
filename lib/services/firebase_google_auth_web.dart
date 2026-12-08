import 'dart:js_interop';

/// Bản Web: gọi `window.pfFirebaseGoogleSignIn()` trong `web/firebase_google_auth.js`
/// (Firebase Auth signInWithPopup — cùng cách đăng nhập với panelforge-fe).
@JS('pfFirebaseGoogleSignIn')
external JSPromise<JSString?> _pfFirebaseGoogleSignIn();

@JS('pfFirebaseSignOut')
external JSPromise<JSAny?> _pfFirebaseSignOut();

/// Trả về Firebase ID token, hoặc null nếu người dùng đóng popup.
Future<String?> firebaseGoogleSignInWeb() async {
  final token = await _pfFirebaseGoogleSignIn().toDart;
  return token?.toDart;
}

/// Đăng xuất phiên Firebase trên trình duyệt.
Future<void> firebaseSignOutWeb() async {
  try {
    await _pfFirebaseSignOut().toDart;
  } catch (_) {}
}
