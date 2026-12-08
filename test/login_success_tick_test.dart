import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:panelforge/providers/api_providers.dart';
import 'package:panelforge/screens/auth/login_page.dart';
import 'package:panelforge/services/preferences_service.dart';

const _reader = AuthState(
  role: MobileAuthRole.reader,
  user: AuthUser(id: 'u1', email: 'reader@example.com', fullName: 'Reader', isActive: true),
);

Widget _app() {
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (context, _) => Scaffold(
          body: Center(
            child: ElevatedButton(onPressed: () => context.push('/login'), child: const Text('open login')),
          ),
        ),
      ),
      GoRoute(path: '/login', builder: (_, state) => LoginPage(redirect: state.uri.queryParameters['redirect'])),
    ],
  );
  return ProviderScope(child: MaterialApp.router(routerConfig: router));
}

ProviderContainer _container(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await PreferencesService.init();
  });

  testWidgets('login page closes after a successful login even if already signed in', (tester) async {
    await tester.pumpWidget(_app());
    // Đã đăng nhập từ trước (vd. đăng nhập Google lần hai): authStateProvider không đổi giá trị.
    _container(tester).read(authStateProvider.notifier).updateState(_reader);
    await tester.tap(find.text('open login'));
    await tester.pumpAndSettle();
    expect(find.byType(LoginPage), findsOneWidget);

    _container(tester).read(authStateProvider.notifier).updateState(_reader);
    await tester.pumpAndSettle();

    expect(find.byType(LoginPage), findsNothing);
    expect(find.text('open login'), findsOneWidget);
  });

  testWidgets('each successful login bumps the login success tick', (tester) async {
    await tester.pumpWidget(_app());
    final container = _container(tester);
    expect(container.read(loginSuccessTickProvider), 0);
    container.read(authStateProvider.notifier).updateState(_reader);
    container.read(authStateProvider.notifier).updateState(_reader);
    expect(container.read(loginSuccessTickProvider), 2);
    container.read(authStateProvider.notifier).updateState(AuthState.unauthenticated());
    expect(container.read(loginSuccessTickProvider), 2);
  });
}
