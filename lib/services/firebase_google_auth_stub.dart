/// Bản không phải Web: đăng nhập Google qua Firebase popup chỉ dùng trên Flutter Web
/// (`firebase_google_auth_web.dart`). Android / iOS / Windows dùng luồng riêng trong AuthService.
Future<String?> firebaseGoogleSignInWeb() {
  throw UnsupportedError('Firebase popup chỉ hỗ trợ trên Web.');
}

Future<void> firebaseSignOutWeb() async {}
