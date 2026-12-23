import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:panelforge/navigation/app_router.dart';
import 'package:panelforge/providers/api_providers.dart';
import 'package:panelforge/screens/auth/login_page.dart';
import 'package:panelforge/screens/explore/series_detail_page.dart';
import 'package:panelforge/services/preferences_service.dart';

const _reader = AuthState(
  role: MobileAuthRole.reader,
  user: AuthUser(id: 'u1', email: 'reader@example.com', fullName: 'Reader', isActive: true),
);

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

Future<(ProviderContainer, GoRouter)> _pumpApp(WidgetTester tester) async {
  late ProviderContainer container;
  await tester.pumpWidget(
    ProviderScope(
      child: Consumer(
        builder: (context, ref, _) {
          container = ProviderScope.containerOf(context);
          return MaterialApp.router(routerConfig: ref.watch(appRouterProvider));
        },
      ),
    ),
  );
  return (container, container.read(appRouterProvider));
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await PreferencesService.init();
  });

  testWidgets('real router: login opened from Profile closes after sign-in', (tester) async {
    late ProviderContainer container;
    await tester.pumpWidget(
      ProviderScope(
        child: Consumer(
          builder: (context, ref, _) {
            container = ProviderScope.containerOf(context);
            return MaterialApp.router(routerConfig: ref.watch(appRouterProvider));
          },
        ),
      ),
    );
    final router = container.read(appRouterProvider);
    router.go('/profile');
    await tester.pump(const Duration(milliseconds: 500));
    router.push('/login');
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(find.byType(LoginPage), findsOneWidget);

    container.read(authStateProvider.notifier).updateState(_reader);
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }

    expect(find.byType(LoginPage, skipOffstage: false), findsNothing);
    expect(router.routerDelegate.currentConfiguration.uri.toString(), '/profile');
  });

  testWidgets('real router: login with redirect opens the target page after sign-in', (tester) async {
    final (container, router) = await _pumpApp(tester);
    router.go('/');
    await _settle(tester);
    router.push('/login?redirect=${Uri.encodeComponent('/genres')}');
    await _settle(tester);
    expect(find.byType(LoginPage), findsOneWidget);

    container.read(authStateProvider.notifier).updateState(_reader);
    await _settle(tester);

    expect(find.byType(LoginPage, skipOffstage: false), findsNothing);
    expect(router.routerDelegate.currentConfiguration.last.matchedLocation, '/genres');
  });

  testWidgets('real router: opening another /series/:id rebuilds the detail page for that series', (tester) async {
    final (_, router) = await _pumpApp(tester);
    router.go('/series/a');
    await _settle(tester);
    final first = tester.state(find.byType(SeriesDetailPage));
    expect((first.widget as SeriesDetailPage).seriesId, 'a');

    router.go('/series/b');
    await _settle(tester);
    final second = tester.state(find.byType(SeriesDetailPage));
    expect((second.widget as SeriesDetailPage).seriesId, 'b');
    expect(identical(first, second), isFalse, reason: 'state of series a must not be reused for series b');
  });
}
