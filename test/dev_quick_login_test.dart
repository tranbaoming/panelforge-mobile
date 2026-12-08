import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:panelforge/providers/api_providers.dart';
import 'package:panelforge/screens/auth/login_page.dart';
import 'package:panelforge/services/api_client.dart';
import 'package:panelforge/services/dev_accounts.dart';
import 'package:panelforge/services/preferences_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _RecordingAuthService extends AuthService {
  String? email;
  String? password;

  @override
  Future<AuthResponseModel> login({
    required String email,
    required String password,
    String? rememberDeviceToken,
  }) async {
    this.email = email;
    this.password = password;
    throw ApiException('stop', statusCode: 400);
  }
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await PreferencesService.init();
  });

  test('Chỉ bật ở bản debug trỏ máy chủ dev (test chạy debug, không có API_BASE_URL)', () {
    expect(DevAccounts.enabled, isTrue);
    expect(DevAccounts.all.map((a) => a.email), contains('reader@panelforge.com'));
  });

  testWidgets('Bấm tài khoản dev → đăng nhập bằng email seed và mật khẩu seed', (tester) async {
    final fake = _RecordingAuthService();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [authServiceProvider.overrideWithValue(fake)],
        child: const MaterialApp(home: LoginPage()),
      ),
    );
    await tester.pump();

    final chip = find.byKey(const ValueKey('dev-login-moderator'));
    await tester.ensureVisible(chip);
    await tester.tap(chip);
    await tester.pumpAndSettle();

    expect(fake.email, 'moderator@panelforge.com');
    expect(fake.password, DevAccounts.seedPassword);
  });
}
