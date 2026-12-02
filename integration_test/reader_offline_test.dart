import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:integration_test/integration_test.dart';
import 'package:panelforge/core/theme/bundled_fonts.dart';
import 'package:panelforge/models/comic_package_models.dart';
import 'package:panelforge/providers/api_providers.dart';
import 'package:panelforge/screens/profile/downloads_page.dart';
import 'package:panelforge/screens/reader/comic_reader_page.dart';
import 'package:panelforge/services/preferences_service.dart';
import 'package:panelforge/theme/app_theme.dart';
import 'package:panelforge/widgets/reading_mode_switcher.dart';

class _TestAuth extends AuthNotifier {
  @override
  AuthState build() => const AuthState(
    role: MobileAuthRole.reader,
    user: AuthUser(
      id: 'offline-test-user',
      email: 'offline@example.test',
      fullName: 'Offline Test',
      isActive: true,
    ),
  );
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'renders bundled fonts and a local chapter from Downloads offline',
    (tester) async {
      configureBundledFonts();
      expect(GoogleFonts.config.allowRuntimeFetching, isFalse);
      final theme = AppTheme.lightTheme;
      final downloadHeading = GoogleFonts.plusJakartaSans(
        fontWeight: FontWeight.w800,
      );
      final readerHeading = GoogleFonts.newsreader(fontWeight: FontWeight.w700);
      await GoogleFonts.pendingFonts([
        theme.textTheme,
        downloadHeading,
        readerHeading,
        GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w500),
        GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w900),
        GoogleFonts.plusJakartaSans(
          fontWeight: FontWeight.w700,
          fontStyle: FontStyle.italic,
        ),
        GoogleFonts.newsreader(),
        GoogleFonts.newsreader(
          fontWeight: FontWeight.w600,
          fontStyle: FontStyle.italic,
        ),
        GoogleFonts.newsreader(
          fontWeight: FontWeight.w700,
          fontStyle: FontStyle.italic,
        ),
        GoogleFonts.bebasNeue(),
        GoogleFonts.jetBrainsMono(),
        GoogleFonts.jetBrainsMono(fontWeight: FontWeight.w700),
      ]);
      const securityEvents = MethodChannel(
        'com.panelforge/screen_security_events',
      );
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(securityEvents, (_) async => null);
      addTearDown(
        () => messenger.setMockMethodCallHandler(securityEvents, null),
      );
      const seriesId = 'offline-test-series';
      const chapterId = 'offline-test-chapter';
      const pageName = '001.png';
      await PreferencesService.init();
      final service = CbzPackageService();
      final directory = await service.getChapterOfflineDirectory(chapterId);
      await directory.create(recursive: true);
      addTearDown(() => service.deleteOfflinePackage(chapterId));
      await File('${directory.path}/manifest.json').writeAsString(
        jsonEncode(
          const ComicManifest(
            seriesId: seriesId,
            chapterId: chapterId,
            pageFiles: [pageName],
          ).toJson(),
        ),
      );
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      canvas.drawColor(Colors.deepOrange, BlendMode.src);
      final picture = recorder.endRecording();
      final image = await picture.toImage(240, 360);
      final png = (await image.toByteData(format: ui.ImageByteFormat.png))!;
      await File(
        '${directory.path}/$pageName',
      ).writeAsBytes(png.buffer.asUint8List());
      image.dispose();
      picture.dispose();
      await PreferencesService.addOfflineChapterId(chapterId);
      await PreferencesService.saveOfflineChapterInfo(
        OfflineChapterInfo(
          chapterId: chapterId,
          seriesId: seriesId,
          seriesTitle: 'Bộ truyện kiểm tra ngoại tuyến',
          chapterNumber: 2,
          chapterTitle: 'Chương kiểm tra ngoại tuyến',
          downloadedAt: DateTime.now(),
        ),
      );

      final router = GoRouter(
        initialLocation: '/downloads',
        routes: [
          GoRoute(
            path: '/downloads',
            builder: (context, state) => const DownloadsPage(),
          ),
          GoRoute(
            path: '/reader/:seriesId',
            builder: (context, state) => ComicReaderPage(
              seriesId: state.pathParameters['seriesId']!,
              chapterId: state.uri.queryParameters['chapterId'],
            ),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [authStateProvider.overrideWith(_TestAuth.new)],
          child: MaterialApp.router(routerConfig: router, theme: theme),
        ),
      );
      await GoogleFonts.pendingFonts();
      await tester.pumpAndSettle();
      final downloadsTitle = tester.widget<Text>(find.text('Truyện đã tải'));
      expect(downloadsTitle.style?.fontFamily, downloadHeading.fontFamily);
      await tester.tap(find.byKey(const ValueKey('download-$chapterId')));
      await tester.pumpAndSettle();
      await GoogleFonts.pendingFonts();
      final readerTitle = tester.widget<Text>(
        find.text('Bộ truyện kiểm tra ngoại tuyến'),
      );
      expect(readerTitle.style?.fontFamily, readerHeading.fontFamily);

      final switcher = tester.widget<ReadingModeSwitcher>(
        find.byType(ReadingModeSwitcher),
      );
      expect(switcher.chapter.id, chapterId);
      expect(switcher.chapter.chapterNumber, 2);
      expect(
        switcher.chapter.pages.single.imageUrl,
        '${directory.path}/$pageName',
      );
      final decoded = find.descendant(
        of: find.byType(ReadingModeSwitcher),
        matching: find.byWidgetPredicate(
          (widget) => widget is RawImage && widget.image != null,
        ),
      );
      for (var i = 0; i < 20 && decoded.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(tester.widget<RawImage>(decoded.first).image?.width, 240);
    },
  );
}
