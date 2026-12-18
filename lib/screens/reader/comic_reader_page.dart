import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:panelforge/services/api_client.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../navigation/back_navigation.dart';
import '../../navigation/read_guard.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../models/api_dtos.dart';
import '../../models/comic_model.dart';
import '../../models/comic_package_models.dart';
import '../../providers/api_providers.dart';
import '../../providers/library_sync_provider.dart';
import '../../providers/notification_providers.dart';
import '../../services/app_info.dart';
import '../../services/preferences_service.dart';
import '../../services/reader_fullscreen_stub.dart'
    if (dart.library.js_interop) '../../services/reader_fullscreen_web.dart';
import '../../services/reader_image_auth.dart';
import '../../services/screen_security_service.dart';
import '../../theme/app_theme.dart';
import '../../design/pf_ui.dart';
import '../../widgets/edition_language_menu.dart';
import '../../widgets/forge_ui.dart' show chapterSubtitle;
import '../../widgets/offline_download.dart';
import '../../widgets/chapter_rating_bar.dart';
import '../../services/read_heartbeat_tracker.dart';
import '../../widgets/adaptive_webtoon_view.dart';
import '../../widgets/security_blur_shield.dart';
import '../../widgets/text_region_detail_sheet.dart';
import '../../widgets/unlock_chapter_bottom_sheet.dart';
import '../../widgets/wallet_topup_dialog.dart';
import '../../widgets/watermark_overlay.dart';

class ComicReaderPage extends ConsumerStatefulWidget {
  final String seriesId;
  final String? chapterId;
  final String? language;

  const ComicReaderPage({super.key, required this.seriesId, this.chapterId, this.language});

  @override
  ConsumerState<ComicReaderPage> createState() => _ComicReaderPageState();
}

class _ComicReaderPageState extends ConsumerState<ComicReaderPage> with WidgetsBindingObserver {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  GlobalKey<AdaptiveWebtoonViewState> _readerViewKey = GlobalKey<AdaptiveWebtoonViewState>();

  SeriesItem? _series;
  ChapterItem? _currentChapter;
  LoadedComicPackage? _loadedPackage;
  String? _selectedLanguage;

  /// Bản ngôn ngữ độc giả muốn đọc (lưu trong Preferences) và bản thực sự đang đọc của chương hiện tại
  /// (rơi về ngôn ngữ gốc của Series, rồi bản đầu tiên đã phát hành, nếu chương chưa phát hành bản đó).
  /// Mua theo từng ngôn ngữ.
  late String _preferredLanguage = widget.language ?? PreferencesService.getContentLanguage();
  late String _activeLanguage = _preferredLanguage;
  String? _originalLanguage;
  List<ChapterLanguageOption> _chapterLanguages = const [];
  bool _isOfflinePackage = false;
  Map<String, String>? _imageHeaders;
  bool _isLoading = true;
  String? _errorMessage;
  late Future<void> Function() _retryLoad;

  /// Backend trả 403/402 cho chương khóa (dữ liệu client cũ hơn server) → hiển thị Paywall thay vì màn lỗi.
  bool _lockedByServer = false;
  bool _followBusy = false;

  ReaderThemeMode _themeMode = ReaderThemeMode.night;
  bool _showHud = true;
  int _currentPage = 1;

  /// Beacon đọc (RDR-03): tỷ lệ đọc hết, thời gian đọc, nền tảng cho Dashboard 360° của Producer.
  /// Tạo ngay trong initState: dispose() luôn gọi finish(), mà ref không dùng được lúc dispose.
  late final ReadHeartbeatTracker _heartbeat;
  late final LibrarySyncNotifier _librarySync;

  bool _isScreenLocked = false;
  bool _isFullscreen = false;
  bool _isPrivacyShieldActive = false;
  StreamSubscription<ScreenSecurityEvent>? _securityEventsSub;

  /// Cài đặt hiển thị riêng của bộ truyện này (nền, độ sáng) — lưu ngay khi độc giả đổi.
  late ReaderSeriesSettings _seriesSettings = PreferencesService.getReaderSeriesSettings(widget.seriesId);
  @override
  void initState() {
    super.initState();
    _heartbeat = ReadHeartbeatTracker(ref.read(catalogServiceProvider).sendReadHeartbeat);
    _librarySync = ref.read(librarySyncProvider.notifier);
    WidgetsBinding.instance.addObserver(this);
    HardwareKeyboard.instance.addHandler(_handleKeyEvent);
    // Cài đặt "Giữ màn hình sáng khi đọc" ở màn Cá nhân.
    ScreenSecurityService.keepScreenAwake(PreferencesService.getKeepScreenOn());
    // Bảo vệ bản quyền cấp Native (Android FLAG_SECURE / iOS capture shield) cho TẤT CẢ các chương.
    ScreenSecurityService.enableNativeProtection();
    _securityEventsSub = ScreenSecurityService.securityEvents.listen((event) {
      if (!mounted) return;
      if (event.type == 'capturedChanged') {
        setState(() => _isPrivacyShieldActive = event.isCaptured);
      } else if (event.type == 'screenshotTaken') {
        setState(() => _isPrivacyShieldActive = true);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('🔒 Bảo mật: Không được phép chụp màn hình nội dung bản quyền PanelForge.'),
            backgroundColor: AppColors.rose,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    });
    final savedTheme = ReaderThemeMode.values.where((t) => t.name == _seriesSettings.theme).firstOrNull;
    if (savedTheme != null) _themeMode = savedTheme;
    _loadData();
  }

  void _updateSeriesSettings(ReaderSeriesSettings next) {
    _seriesSettings = next;
    PreferencesService.saveReaderSeriesSettings(widget.seriesId, next);
  }

  void _setTheme(ReaderThemeMode theme) {
    setState(() => _themeMode = theme);
    _updateSeriesSettings(_seriesSettings.copyWith(theme: theme.name));
  }

  void _setBrightness(double value) {
    setState(() => _seriesSettings = _seriesSettings.copyWith(brightness: value));
    PreferencesService.saveReaderSeriesSettings(widget.seriesId, _seriesSettings);
  }

  void _setNightMode(bool on) {
    setState(() => _seriesSettings = _seriesSettings.copyWith(nightMode: on));
    PreferencesService.saveReaderSeriesSettings(widget.seriesId, _seriesSettings);
  }

  void _setWarmth(double value) {
    setState(() => _seriesSettings = _seriesSettings.copyWith(warmth: value));
    PreferencesService.saveReaderSeriesSettings(widget.seriesId, _seriesSettings);
  }

  bool _keepScreenOn = PreferencesService.getKeepScreenOn();

  void _setKeepScreenOn(bool on) {
    setState(() => _keepScreenOn = on);
    PreferencesService.setKeepScreenOn(on);
    ScreenSecurityService.keepScreenAwake(on);
  }

  /// Chương kế tiếp theo số chương (null nếu đang ở chương mới nhất).
  ChapterItem? _nextChapterOf(SeriesItem series, ChapterItem current) {
    final sorted = [...series.chapters]..sort((a, b) => a.chapterNumber.compareTo(b.chapterNumber));
    final idx = sorted.indexWhere((c) => c.id == current.id);
    return (idx >= 0 && idx < sorted.length - 1) ? sorted[idx + 1] : null;
  }

  String _languageForChapter(ChapterItem chapter) => resolveReaderLanguage(
    published: chapter.languages.map((option) => option.language).toList(),
    preferred: _preferredLanguage,
    original: _originalLanguage,
  );

  @override
  void dispose() {
    _heartbeat.finish();
    _librarySync.flushReadingProgress(widget.seriesId);
    _securityEventsSub?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    HardwareKeyboard.instance.removeHandler(_handleKeyEvent);
    ScreenSecurityService.disableNativeProtection();
    ScreenSecurityService.keepScreenAwake(false);
    ScreenSecurityService.unlockOrientation();
    if (_isFullscreen) platformExitFullscreen();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      _heartbeat.pause();
      _librarySync.flushReadingProgress(widget.seriesId);
    } else if (state == AppLifecycleState.resumed) {
      _heartbeat.resume();
    }
    if (state == AppLifecycleState.inactive || state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      if (mounted && !_isPrivacyShieldActive) {
        setState(() => _isPrivacyShieldActive = true);
      }
    } else if (state == AppLifecycleState.resumed) {
      if (mounted && _isPrivacyShieldActive) {
        setState(() => _isPrivacyShieldActive = false);
      }
    }
  }

  bool _handleKeyEvent(KeyEvent event) {
    if (event is KeyDownEvent && event.logicalKey == LogicalKeyboardKey.printScreen) {
      if (mounted) {
        setState(() => _isPrivacyShieldActive = true);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('🔒 Bảo mật: Không được phép chụp màn hình nội dung bản quyền PanelForge.'),
            backgroundColor: AppColors.rose,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return true;
    }
    if (event is KeyDownEvent || event is KeyRepeatEvent) {
      return _handleReaderShortcut(event);
    }
    return false;
  }

  /// Phím tắt điều hướng khi dùng bàn phím.
  bool _handleReaderShortcut(KeyEvent event) {
    if (!mounted || _isLoading || _series == null || _currentChapter == null) return false;
    // Chỉ khi trình đọc đang ở trên cùng (không có hộp thoại / sheet / mục lục đè lên).
    if (ModalRoute.of(context)?.isCurrent != true) return false;
    if (_scaffoldKey.currentState?.isEndDrawerOpen == true) return false;
    if (_isScreenLocked) return false;

    final key = event.logicalKey;
    final isRepeat = event is KeyRepeatEvent;
    final shift = HardwareKeyboard.instance.isShiftPressed;
    final total = _currentChapter!.pages.length;
    if (isRepeat) return false; // Các phím dưới đây chỉ xử lý một lần mỗi lần nhấn.
    if (key == LogicalKeyboardKey.home) {
      if (total > 0) _readerViewKey.currentState?.jumpToPage(1);
      return true;
    }
    if (key == LogicalKeyboardKey.end) {
      if (total > 0) _readerViewKey.currentState?.jumpToPage(total);
      return true;
    }
    if (key == LogicalKeyboardKey.bracketLeft || key == LogicalKeyboardKey.bracketRight) {
      final target = key == LogicalKeyboardKey.bracketLeft
          ? _prevChapterOf(_series!, _currentChapter!)
          : _nextChapterOf(_series!, _currentChapter!);
      if (target != null) _switchToChapter(target);
      return true;
    }
    if (key == LogicalKeyboardKey.keyF) {
      _toggleFullscreen();
      return true;
    }
    if (key == LogicalKeyboardKey.keyH) {
      _toggleHud();
      return true;
    }
    if (key == LogicalKeyboardKey.slash && shift || key == LogicalKeyboardKey.question) {
      _showShortcutsSheet();
      return true;
    }
    if (key == LogicalKeyboardKey.escape) {
      // Trình duyệt tự thoát toàn màn hình khi nhấn Esc; chỉ rời trình đọc khi không ở toàn màn hình.
      if (_isFullscreen) {
        setState(() => _isFullscreen = false);
        platformExitFullscreen();
      } else {
        context.popOrGo('/series/${widget.seriesId}');
      }
      return true;
    }
    return false;
  }

  bool get _hasHardwareKeyboardPlatform =>
      kIsWeb ||
      defaultTargetPlatform == TargetPlatform.windows ||
      defaultTargetPlatform == TargetPlatform.macOS ||
      defaultTargetPlatform == TargetPlatform.linux;

  /// Chương liền trước theo số chương (null nếu đang ở chương đầu).
  ChapterItem? _prevChapterOf(SeriesItem series, ChapterItem current) {
    final sorted = [...series.chapters]..sort((a, b) => a.chapterNumber.compareTo(b.chapterNumber));
    final idx = sorted.indexWhere((c) => c.id == current.id);
    return idx > 0 ? sorted[idx - 1] : null;
  }

  Future<void> _toggleFullscreen() async {
    await platformToggleFullscreen();
    if (mounted) setState(() => _isFullscreen = !_isFullscreen);
  }

  void _showShortcutsSheet() {
    final rows = <(String, String)>[
      ('Home / End', 'Trang đầu / trang cuối'),
      ('[ / ]', 'Chương trước / sau'),
      ('F', 'Toàn màn hình'),
      ('H', 'Ẩn / hiện thanh công cụ'),
      ('Esc', 'Về trang bộ truyện'),
    ];
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.darkSurface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Phím tắt',
                style: GoogleFonts.plusJakartaSans(fontSize: 16, fontWeight: FontWeight.w800, color: Colors.white),
              ),
              const SizedBox(height: 12),
              for (final (keys, label) in rows)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(
                    children: [
                      Container(
                        constraints: const BoxConstraints(minWidth: 92),
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: Colors.white24),
                        ),
                        child: Text(
                          keys,
                          textAlign: TextAlign.center,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(label, style: GoogleFonts.plusJakartaSans(fontSize: 13, color: Colors.white70)),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _enableScreenLock() {
    setState(() {
      _isScreenLocked = true;
      _showHud = false;
    });
    ScreenSecurityService.lockOrientation(MediaQuery.of(context).orientation);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppColors.darkSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: AppColors.primary, width: 1.2),
        ),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 3),
        content: Row(
          children: [
            const Icon(Icons.lock_rounded, color: AppColors.primary, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Đã khóa màn hình: Chống bấm nhầm & cố định xoay. Nhấn giữ 2s nút khóa góc dưới để mở lại.',
                style: GoogleFonts.plusJakartaSans(fontSize: 12.5, color: Colors.white),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _disableScreenLock() {
    setState(() {
      _isScreenLocked = false;
      _showHud = true;
    });
    ScreenSecurityService.unlockOrientation();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppColors.darkSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: AppColors.mint, width: 1.2),
        ),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
        content: Row(
          children: [
            const Icon(Icons.lock_open_rounded, color: AppColors.mint, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Đã mở khóa thao tác màn hình.',
                style: GoogleFonts.plusJakartaSans(fontSize: 12.5, color: Colors.white),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Cùng quy tắc với SeriesDetailPage: Backend `isLocked`/`isUnlocked` + quyền sở hữu theo ấn bản ngôn ngữ.
  bool _isChapterUnlocked(ChapterItem chapter, [String? lang]) {
    final targetLang = lang ?? _activeLanguage;
    if (!chapter.isLockedFor(targetLang)) return true;
    if (!ref.read(authStateProvider).isAuthenticated) return false;
    return chapter.canReadEdition(targetLang, ref.watch(unlockedChaptersProvider));
  }

  Future<LoadedComicPackage?> _tryLoadOffline(String chapterId) async {
    // Gói đã tải có thể chứa chương trả phí của tài khoản trước.
    if (!ref.read(authStateProvider).isAuthenticated) return null;
    if (!PreferencesService.isChapterDownloaded(chapterId)) return null;
    try {
      final package = await ref.read(cbzPackageServiceProvider).loadOfflinePackage(chapterId);
      if (package == null || package.manifest.pageFiles.isEmpty) return null;
      final manifestSeriesId = package.manifest.seriesId;
      if (manifestSeriesId.isNotEmpty && manifestSeriesId != widget.seriesId) return null;
      return package;
    } catch (e) {
      debugPrint('[ComicReader Offline Load Error] $e');
      return null;
    }
  }

  ApiReadingDirection _offlineDirection(ComicManifest manifest) => switch (manifest.readingDirection.toUpperCase()) {
    'LTR' => ApiReadingDirection.leftToRight,
    'RTL' => ApiReadingDirection.rightToLeft,
    _ => ApiReadingDirection.fromDynamic(manifest.readingDirection),
  };

  SeriesItem _offlineSeries(String chapterId, ComicManifest manifest) {
    final metadata = PreferencesService.getOfflineChapterMeta();
    final downloadedIds = PreferencesService.getOfflineChapterIds();
    final chapters = <ChapterItem>[
      for (final info in metadata.values)
        if (info.seriesId == widget.seriesId && downloadedIds.contains(info.chapterId))
          ChapterItem(
            id: info.chapterId,
            chapterNumber: info.chapterNumber,
            title: info.chapterTitle,
            releaseDate: '',
            pageCount: 0,
            pages: const [],
          ),
    ];
    final title =
        metadata[chapterId]?.seriesTitle ?? PreferencesService.getReadingHistoryFor(widget.seriesId)?.seriesTitle;
    return SeriesItem(
      id: widget.seriesId,
      title: title != null && title.isNotEmpty ? title : 'Truyện đã tải',
      author: '',
      artist: '',
      format: switch (_offlineDirection(manifest)) {
        ApiReadingDirection.vertical => ComicFormat.webtoon,
        ApiReadingDirection.rightToLeft => ComicFormat.manga,
        ApiReadingDirection.leftToRight => ComicFormat.comic,
      },
      coverGradientStart: '',
      coverGradientEnd: '',
      synopsisQuote: '',
      fullSynopsis: '',
      views: 0,
      readProgressChapter: 0,
      totalChapters: chapters.length,
      genres: const [],
      chapters: chapters,
      editorialNote: '',
    );
  }

  Future<void> _loadData({String? chapterId, String? edition, int? page, SeriesItem? seriesHint}) async {
    _heartbeat.finish();
    _retryLoad = () => _loadData(chapterId: chapterId, edition: edition, page: page, seriesHint: seriesHint);
    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _lockedByServer = false;
    });

    try {
      final requestedId = chapterId ?? widget.chapterId;
      final localPackage = requestedId != null && edition == null ? await _tryLoadOffline(requestedId) : null;
      if (!mounted) return;
      final historyRefresh = localPackage == null && chapterId == null
          ? _librarySync.refreshReadingHistory().timeout(const Duration(seconds: 2), onTimeout: () {})
          : null;
      final SeriesItem series;
      if (localPackage != null) {
        series = _series ?? _offlineSeries(requestedId!, localPackage.manifest);
      } else if (seriesHint != null) {
        series = seriesHint;
      } else {
        final detail = await ref
            .read(catalogServiceProvider)
            .getSeriesDetail(widget.seriesId, lang: _preferredLanguage);
        if (!mounted) return;
        series = SeriesItem.fromPublicDetailDto(detail);
        _originalLanguage = detail.originalLanguage;
      }

      if (historyRefresh != null) await historyRefresh;
      if (!mounted) return;
      final history = PreferencesService.getReadingHistoryFor(series.id);
      final ordered = [...series.chapters]..sort((a, b) => a.chapterNumber.compareTo(b.chapterNumber));
      final chId =
          requestedId ??
          (ordered.any((chapter) => chapter.id == history?.chapterId) ? history?.chapterId : null) ??
          ordered.firstOrNull?.id;
      if (chId == null) {
        if (mounted) {
          setState(() {
            _series = series;
            _isLoading = false;
            _errorMessage = 'Tác phẩm chưa có chương nào được phát hành.';
          });
        }
        return;
      }

      final targetChapter = series.chapters.firstWhere(
        (c) => c.id == chId,
        orElse: () =>
            ChapterItem(id: chId, number: 1, title: 'Chương Truyện', releaseDate: '', pageCount: 0, pages: const []),
      );

      final package = localPackage ?? (requestedId == null ? await _tryLoadOffline(chId) : null);
      if (!mounted) return;
      final resumeLanguage =
          chapterId == null &&
              history?.chapterId == chId &&
              (targetChapter.languages.isEmpty || targetChapter.optionFor(history!.language) != null)
          ? history?.language
          : null;
      if (widget.language == null && resumeLanguage != null) _preferredLanguage = resumeLanguage;
      await _loadChapterContent(
        series,
        targetChapter,
        package: ref.read(authStateProvider).isAuthenticated ? package : null,
        edition: edition ?? (chapterId == null ? widget.language ?? resumeLanguage : null),
        page: page,
      );
    } catch (e) {
      debugPrint('[ComicReader API Error] $e');
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Không thể tải nội dung chương truyện. Vui lòng kiểm tra lại kết nối mạng.';
        });
      }
    }
  }

  /// Trang ngoài phần xem trước: mở sheet mở khóa ấn bản (Ví / VietQR);
  /// mua xong tải lại chương để server trả ảnh mọi trang.
  Future<void> _showUnlockChapterSheet(ComicPageData page) async {
    final chapter = _currentChapter;
    if (chapter == null || _isScreenLocked) return;
    final edition = _activeLanguage;
    if (!ref.read(authStateProvider).isAuthenticated) {
      if (!await ensureLoggedInForReading(context, ref, series: _series) || !mounted) return;
      await _loadData(chapterId: chapter.id, edition: edition, page: page.pageNumber, seriesHint: _series);
      if (!mounted || _errorMessage != null || _currentChapter?.id != chapter.id) return;
      if (!_lockedByServer && _currentChapter!.isUnlocked) return;
    }
    await UnlockChapterBottomSheet.show(
      context,
      chapter: _currentChapter!,
      series: _series,
      language: _activeLanguage,
      navigateToReaderOnUnlock: false,
      onUnlocked: _reloadUnlockedPages,
    );
  }

  /// Độc giả đổi bản ngôn ngữ: lưu lựa chọn (thiết bị + tài khoản nếu đã đăng nhập) và tải lại.
  Future<void> _changeEdition(String language) async {
    final chapter = _currentChapter;
    if (chapter == null || _isLoading || language == _preferredLanguage) return;
    setState(() => _preferredLanguage = language);
    unawaited(PreferencesService.setContentLanguage(language));
    if (ref.read(authStateProvider).isAuthenticated) {
      ref.read(catalogServiceProvider).updatePreferredReadingLanguage(language).catchError((Object e) {
        debugPrint('[ReadingLanguage] $e');
      });
    }
    if (language != _activeLanguage) {
      await _loadData(chapterId: chapter.id, edition: language, page: _currentPage, seriesHint: _series);
    }
  }

  Future<void> _reloadUnlockedPages() async {
    final chapter = _currentChapter;
    if (chapter == null || _isLoading) return;
    await _loadData(chapterId: chapter.id, edition: _activeLanguage, page: _currentPage, seriesHint: _series);
  }

  Future<void> _loadChapterContent(
    SeriesItem series,
    ChapterItem targetChapter, {
    LoadedComicPackage? package,
    String? edition,
    int? page,
  }) async {
    var languages = targetChapter.languages;
    // Bản ưu tiên chưa phát hành thì đọc bản gốc của Series, gốc cũng chưa có thì bản đầu tiên đã phát hành.
    var activeLanguage = edition ?? _languageForChapter(targetChapter);
    try {
      final chId = targetChapter.id;
      ChapterItem currentChapter = targetChapter;
      Map<String, String>? imageHeaders;

      if (package != null) {
        // Nạp các trang trực tiếp từ file offline (0 request mạng)
        activeLanguage = 'vi';
        final offlinePages = <ComicPageData>[];
        for (int i = 0; i < package.manifest.pageFiles.length; i++) {
          final filePath = package.getPageFilePath(i);
          offlinePages.add(
            ComicPageData(pageNumber: i + 1, title: 'Trang ${i + 1}', imageUrl: filePath, panels: const []),
          );
        }
        currentChapter = targetChapter.copyWith(pageCount: offlinePages.length, pages: offlinePages);
      } else {
        final catalogService = ref.read(catalogServiceProvider);
        PublicChapterReadDto readDto;
        try {
          readDto = await catalogService.readChapter(chId, lang: activeLanguage);
        } on ApiException catch (e) {
          final original = _originalLanguage ?? 'vi';
          final error = e.data;
          if (e.statusCode != 404 ||
              error is! Map ||
              error['code'] != 'EDITION_NOT_PUBLISHED' ||
              activeLanguage == original) {
            rethrow;
          }
          readDto = await catalogService.readChapter(chId, lang: original);
        }
        if (readDto.languages.isNotEmpty) languages = readDto.languages;
        activeLanguage = readDto.language;
        currentChapter = ChapterItem.fromPublicReadDto(readDto);
        if (!mounted) return;
        if (!readDto.isFree && !ref.read(authStateProvider).isAuthenticated) {
          currentChapter = currentChapter.copyWith(
            isUnlocked: false,
            pages: [
              for (final page in currentChapter.pages)
                if (page.isPreview && page.isUnlocked && page.imageUrl != null)
                  page
                else
                  ComicPageData(
                    pageNumber: page.pageNumber,
                    title: page.title,
                    pageId: page.pageId,
                    isLocked: true,
                    isUnlocked: false,
                  ),
            ],
          );
        }

        // DEC-04: lấy Cookie headers từ CookieJar cho ảnh trang truyện (1 helper tập trung).
        final firstNetworkUrl = currentChapter.pages
            .map((p) => p.imageUrl)
            .whereType<String>()
            .firstWhere((u) => u.startsWith('http://') || u.startsWith('https://'), orElse: () => '');
        if (firstNetworkUrl.isNotEmpty && ref.read(authStateProvider).isAuthenticated) {
          imageHeaders = await ReaderImageAuth.headersForUrl(firstNetworkUrl);
        }
      }
      if (mounted) {
        final history = PreferencesService.getReadingHistoryFor(series.id);
        final sameEdition = history?.chapterId == currentChapter.id && history?.language == activeLanguage;
        final savedPage = page ?? (sameEdition ? history!.lastPageNumber : 1);
        final initialPage = currentChapter.pages.isEmpty ? 1 : savedPage.clamp(1, currentChapter.pages.length);

        setState(() {
          _readerViewKey = GlobalKey<AdaptiveWebtoonViewState>();
          _series = series;
          _currentChapter = currentChapter;
          _loadedPackage = package;
          _imageHeaders = imageHeaders;
          _selectedLanguage = package?.availableLanguages.firstOrNull;
          _isOfflinePackage = package != null;
          _activeLanguage = activeLanguage;
          _chapterLanguages = languages;
          _isLoading = false;
          _currentPage = initialPage;
        });
        final canReadFullChapter = package != null || currentChapter.isFree || currentChapter.isUnlocked;
        if (canReadFullChapter &&
            currentChapter.pages.isNotEmpty &&
            (!sameEdition || initialPage != history?.lastPageNumber)) {
          PreferencesService.saveReadingProgress(
            ReadingHistoryEntry(
              seriesId: series.id,
              seriesTitle: series.title,
              chapterId: currentChapter.id,
              chapterNumber: currentChapter.chapterNumber,
              lastPageNumber: initialPage,
              totalPages: currentChapter.pages.length,
              language: activeLanguage,
              readAt: DateTime.now(),
            ),
          );
        }
        if (package != null || !canReadFullChapter) return;
        // Lượt xem thật trên catalog; lỗi mạng không ảnh hưởng việc đọc.
        ref.read(catalogServiceProvider).recordChapterView(currentChapter.id, lang: _activeLanguage).catchError((
          Object e,
        ) {
          debugPrint('[ChapterView] $e');
        });
        _heartbeat.start(
          chapterId: currentChapter.id,
          totalPages: currentChapter.pages.length,
          language: _activeLanguage,
          pageIndex: initialPage - 1,
        );

        // Tiêu hao lượt xem nếu là tập thuê có giới hạn số lần xem
        if (!currentChapter.isFree && currentChapter.isUnlocked) {
          WidgetsBinding.instance.addPostFrameCallback((_) async {
            if (!mounted) return;
            final consumeResult = await ref.read(walletNotifierProvider.notifier).consumeChapterView(currentChapter.id);
            if (consumeResult.message != null && mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  backgroundColor: AppColors.darkSurface,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                    side: BorderSide(
                      color: consumeResult.remainingViews == 0 ? AppColors.rose : AppColors.primary,
                      width: 1,
                    ),
                  ),
                  behavior: SnackBarBehavior.floating,
                  duration: const Duration(seconds: 3),
                  content: Row(
                    children: [
                      Icon(
                        consumeResult.remainingViews == 0 ? Icons.lock_clock_rounded : Icons.visibility_rounded,
                        color: consumeResult.remainingViews == 0 ? AppColors.rose : AppColors.primary,
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          consumeResult.message!,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }
          });
        }
      }
    } catch (e) {
      debugPrint('[ComicReader Content Load Error] $e');
      if (e is ApiException && (e.statusCode == 403 || e.statusCode == 402)) {
        if (mounted) {
          setState(() {
            _series = series;
            _currentChapter = targetChapter;
            _activeLanguage = activeLanguage;
            _chapterLanguages = languages;
            _lockedByServer = true;
            _isLoading = false;
          });
        }
        return;
      }
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = e is ApiException && e.statusCode == 404
              ? e.message
              : 'Không thể tải nội dung bản vẽ trang truyện. Vui lòng thử lại sau.';
        });
      }
    }
  }

  void _toggleHud() {
    if (_isScreenLocked) return;
    setState(() {
      _showHud = !_showHud;
    });
  }

  Future<void> _onSelectChapter(ChapterItem chapter) async {
    Navigator.of(context).pop(); // Close drawer
    await _switchToChapter(chapter);
  }

  Future<void> _downloadCurrent(SeriesItem series, ChapterItem chapter) =>
      downloadChapterForOffline(context, ref, series: series, chapter: chapter, language: _activeLanguage);

  /// Sheet "Độ sáng & Đọc ban đêm" (M5): độ sáng, lớp ấm, nền giữa trang, giữ màn hình sáng.
  void _showBrightnessSheet() {
    showPfSheet<void>(
      context,
      title: 'Độ sáng & Đọc ban đêm',
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, updateSheet) {
          final c = sheetContext.pf;
          void apply(VoidCallback change) => updateSheet(change);
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.brightness_low_rounded, size: 20, color: c.onSurfaceMeta),
                  Expanded(
                    child: Slider(
                      key: const ValueKey('reader-brightness'),
                      value: _seriesSettings.brightness,
                      min: ReaderSeriesSettings.minBrightness,
                      max: 1,
                      activeColor: PfColors.accent,
                      semanticFormatterCallback: (value) => 'Độ sáng ${(value * 100).round()}%',
                      onChanged: (value) => apply(() => _setBrightness(value)),
                    ),
                  ),
                  Icon(Icons.brightness_high_rounded, size: 22, color: c.onSurface),
                ],
              ),
              const SizedBox(height: PfSpace.md),
              Container(
                padding: const EdgeInsets.all(PfSpace.md),
                decoration: BoxDecoration(color: c.surfaceContainerLow, borderRadius: PfRadius.tileAll),
                child: Column(
                  children: [
                    PfSettingsRow.toggle(
                      key: const ValueKey('reader-night-mode'),
                      title: 'Chế độ đọc ban đêm',
                      value: _seriesSettings.nightMode,
                      onChanged: (on) => apply(() => _setNightMode(on)),
                    ),
                    Row(
                      children: [
                        Text(
                          'Ấm ${(_seriesSettings.warmth * 100).round()}%',
                          style: PfText.labelMd.copyWith(color: c.onSurfaceMeta, fontFeatures: PfText.tabular),
                        ),
                        Expanded(
                          child: Slider(
                            key: const ValueKey('reader-warmth'),
                            value: _seriesSettings.warmth,
                            activeColor: PfColors.star,
                            semanticFormatterCallback: (value) => 'Độ ấm ${(value * 100).round()}%',
                            onChanged: _seriesSettings.nightMode ? (value) => apply(() => _setWarmth(value)) : null,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: PfSpace.md),
              Row(
                children: [
                  Expanded(
                    child: Text('Nền giữa các trang', style: PfText.bodySm.copyWith(color: c.onSurface)),
                  ),
                  for (final (theme, label) in const [
                    (ReaderThemeMode.night, 'Đen'),
                    (ReaderThemeMode.dim, 'Xám đậm'),
                    (ReaderThemeMode.light, 'Trắng'),
                  ])
                    Padding(
                      padding: const EdgeInsets.only(left: PfSpace.sm),
                      child: Semantics(
                        button: true,
                        selected: _themeMode == theme,
                        label: label,
                        child: InkResponse(
                          key: ValueKey('reader-bg-${theme.name}'),
                          onTap: () => apply(() => _setTheme(theme)),
                          child: Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: Color(theme.bgColor),
                              border: Border.all(
                                color: _themeMode == theme ? PfColors.accent : c.outlineStrong,
                                width: _themeMode == theme ? 2 : 1,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: PfSpace.sm),
              PfSettingsRow.toggle(
                key: const ValueKey('reader-keep-awake'),
                title: 'Giữ màn hình sáng',
                value: _keepScreenOn,
                onChanged: (on) => apply(() => _setKeepScreenOn(on)),
              ),
            ],
          );
        },
      ),
    );
  }

  /// Sheet "Chế độ đọc": màu nền trang, lớp chữ dịch của gói CBZ, toàn màn hình, phím tắt, khóa thao tác.
  void _showReadingSettings() {
    showPfSheet<void>(
      context,
      title: 'Chế độ đọc',
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, updateSheet) {
          final c = sheetContext.pf;
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Màu nền trang', style: PfText.labelMd.copyWith(color: c.onSurfaceMeta)),
              const SizedBox(height: PfSpace.sm),
              Wrap(
                spacing: PfSpace.sm,
                runSpacing: PfSpace.sm,
                children: [
                  for (final theme in ReaderThemeMode.values)
                    PfChip(
                      label: theme.label,
                      selected: theme == _themeMode,
                      onTap: () => updateSheet(() => _setTheme(theme)),
                    ),
                ],
              ),
              if (_loadedPackage case final package? when package.availableLanguages.isNotEmpty)
                PfSettingsRow(
                  title: 'Lớp chữ dịch',
                  trailing: DropdownButton<String>(
                    value: _selectedLanguage,
                    underline: const SizedBox.shrink(),
                    items: [
                      for (final language in package.availableLanguages)
                        DropdownMenuItem(value: language, child: Text(language.toUpperCase())),
                    ],
                    onChanged: (language) => updateSheet(() => setState(() => _selectedLanguage = language)),
                  ),
                ),
              const SizedBox(height: PfSpace.sm),
              PfSettingsRow(
                key: const ValueKey('reader-fullscreen-button'),
                leading: Icon(_isFullscreen ? Icons.fullscreen_exit_rounded : Icons.fullscreen_rounded),
                title: _isFullscreen ? 'Thoát toàn màn hình' : 'Toàn màn hình',
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _toggleFullscreen();
                },
              ),
              if (_hasHardwareKeyboardPlatform)
                PfSettingsRow(
                  key: const ValueKey('reader-shortcuts-button'),
                  leading: const Icon(Icons.keyboard_rounded),
                  title: 'Phím tắt',
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _showShortcutsSheet();
                  },
                ),
              PfSettingsRow(
                leading: const Icon(Icons.lock_outline_rounded),
                title: 'Khóa thao tác màn hình',
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _enableScreenLock();
                },
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(unlockedChaptersProvider, (previous, latest) {
      final chapter = _currentChapter;
      if (chapter == null || !_lockedByServer && !chapter.pages.any((page) => page.isPaywalled)) return;
      final key = ChapterEntitlement.editionKey(chapter.id, _activeLanguage);
      if (latest.contains(key) && previous?.contains(key) != true) unawaited(_reloadUnlockedPages());
    });
    ref.listen(authStateProvider.select((auth) => auth.isAuthenticated), (previous, signedIn) {
      if (previous == true && !signedIn) {
        _loadData(chapterId: _currentChapter?.id, edition: _activeLanguage, page: _currentPage);
      }
    });
    ref.watch(contentLanguagesProvider);
    if (_isLoading) {
      return Scaffold(
        backgroundColor: AppColors.darkBg,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 20),
            onPressed: () => context.popOrGo('/series/${widget.seriesId}'),
          ),
        ),
        body: const Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(color: AppColors.primary),
              SizedBox(height: 16),
              Text(
                'Đang chuẩn bị trang truyện & gói Comic Package...',
                style: TextStyle(color: Colors.white70, fontSize: 13),
              ),
            ],
          ),
        ),
      );
    }

    if (_errorMessage != null || _series == null || _currentChapter == null) {
      return Scaffold(
        backgroundColor: AppColors.darkBg,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 20),
            onPressed: () => context.popOrGo('/series/${widget.seriesId}'),
          ),
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.menu_book_rounded, color: Colors.grey, size: 54),
                const SizedBox(height: 16),
                Text(
                  _errorMessage ?? 'Không thể mở chương truyện này.',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.plusJakartaSans(color: Colors.white70, fontSize: 14),
                ),
                const SizedBox(height: 20),
                ElevatedButton.icon(
                  onPressed: _retryLoad,
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Thử lại'),
                  style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary, foregroundColor: Colors.white),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final series = _series!;
    final currentChapter = _currentChapter!;
    final chapterTitle = currentChapter.title;
    final episodeSubtitle = chapterSubtitle(chapterTitle);
    final episodeHeading = episodeSubtitle.isEmpty
        ? PfFormat.episode(currentChapter.chapterNumber)
        : '${PfFormat.episode(currentChapter.chapterNumber)} - $episodeSubtitle';

    // Chương trả phí chưa mua: đọc trang xem trước, trang khác hiện ô khóa (mở khóa cả chương).
    // Chỉ hiện paywall toàn màn hình khi server từ chối hẳn hoặc chương không có trang nào xem được.
    final canReadFullChapter = _isOfflinePackage || currentChapter.isFree || currentChapter.isUnlocked;
    final hasViewablePage = currentChapter.pages.any((p) => !p.isPaywalled && p.imageUrl != null);
    if (_lockedByServer || (!canReadFullChapter && !hasViewablePage)) {
      return _buildPaywallView(series, currentChapter);
    }

    final safeArea = MediaQuery.paddingOf(context);
    final toolbarHeight = MediaQuery.textScalerOf(context).scale(16) > 20 ? 76.0 : 56.0;
    final chapterEnd = currentChapter.pages.isNotEmpty && canReadFullChapter
        ? _buildEndOfChapterCard(series, currentChapter)
        : null;

    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: Color(_themeMode.bgColor),
      endDrawer: _buildTableOfContentsDrawer(series, currentChapter),
      body: Stack(
        children: [
          Positioned.fill(
            child: NotificationListener<UserScrollNotification>(
              onNotification: (notification) {
                if (notification.depth != 0 || notification.direction == ScrollDirection.idle || _isScreenLocked) {
                  return false;
                }
                final showHud = notification.direction == ScrollDirection.forward;
                if (_showHud != showHud) setState(() => _showHud = showHud);
                return false;
              },
              child: AdaptiveWebtoonView(
                key: _readerViewKey,
                chapter: currentChapter,
                themeMode: _themeMode,
                initialPage: _currentPage,
                package: _loadedPackage,
                selectedLanguage: _selectedLanguage,
                tileSpacing: _loadedPackage?.manifest.webtoonTileSpacing ?? 0,
                scrollPadding: EdgeInsets.only(
                  top: safeArea.top + toolbarHeight,
                  // Chừa chỗ cho thanh dưới để thẻ cuối tập không bị che.
                  bottom: safeArea.bottom + _ReaderBottomBar.height + PfSpace.lg,
                  left: safeArea.left,
                  right: safeArea.right,
                ),
                chapterEnd: chapterEnd,
                onRegionTap: (region) {
                  if (_isScreenLocked) return;
                  TextRegionDetailSheet.show(
                    context,
                    region: region,
                    activeLanguage: _selectedLanguage ?? _activeLanguage,
                    package: _loadedPackage,
                  );
                },
                onPageChanged: (newPage) {
                  setState(() => _currentPage = newPage);
                  if (!canReadFullChapter) return;
                  _heartbeat.onPage(newPage - 1);
                  PreferencesService.saveReadingProgress(
                    ReadingHistoryEntry(
                      seriesId: series.id,
                      seriesTitle: series.title,
                      chapterId: currentChapter.id,
                      chapterNumber: currentChapter.chapterNumber,
                      lastPageNumber: newPage,
                      totalPages: currentChapter.pages.length,
                      language: _activeLanguage,
                      readAt: DateTime.now(),
                    ),
                  );
                },
                onTapScreen: _toggleHud,
                onUnlockPage: _isOfflinePackage ? null : _showUnlockChapterSheet,
                imageHttpHeaders: _imageHeaders,
              ),
            ),
          ),

          // Độ sáng trong app: phủ lớp tối lên trang, không chặn thao tác.
          if (_seriesSettings.brightness < 1.0)
            Positioned.fill(
              child: IgnorePointer(
                child: ColoredBox(
                  key: const ValueKey('reader-dim-overlay'),
                  color: Colors.black.withValues(alpha: (1 - _seriesSettings.brightness) * 0.85),
                ),
              ),
            ),

          // Đọc ban đêm: lớp ánh sáng ấm (M5 · sheet Độ sáng), không chặn thao tác.
          if (_seriesSettings.nightMode && _seriesSettings.warmth > 0)
            Positioned.fill(
              child: IgnorePointer(
                child: ColoredBox(
                  key: const ValueKey('reader-warm-overlay'),
                  color: PfColors.star.withValues(alpha: _seriesSettings.warmth * 0.3),
                ),
              ),
            ),

          // Thanh trên (M5): quay lại, tên truyện + tập, chọn ấn bản ngôn ngữ.
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: IgnorePointer(
              ignoring: !_showHud,
              child: AnimatedSlide(
                duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : PfMotion.sheetExit,
                curve: Curves.easeOut,
                offset: _showHud ? Offset.zero : const Offset(0, -1.05),
                child: _ReaderTopBar(
                  seriesTitle: series.title,
                  episodeLine: _isOfflinePackage ? '$episodeHeading · Ngoại tuyến' : episodeHeading,
                  fallbackNote: !_isOfflinePackage && _activeLanguage != _preferredLanguage
                      ? 'Đang đọc bản ${contentLanguageLabel(_activeLanguage)}'
                      : null,
                  onBack: () => context.popOrGo('/series/${widget.seriesId}'),
                  edition: _chapterLanguages.length > 1 && !_isOfflinePackage ? _editionMenu() : null,
                  minHeight: toolbarHeight,
                ),
              ),
            ),
          ),

          // Thanh dưới (M5): ‹ Tập trước · tiến độ trang · Tập sau ›, Danh sách / Chế độ đọc / Độ sáng / Tải về.
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: IgnorePointer(
              ignoring: !_showHud,
              child: AnimatedSlide(
                duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : PfMotion.sheetExit,
                curve: Curves.easeOut,
                offset: _showHud ? Offset.zero : const Offset(0, 1.05),
                child: _ReaderBottomBar(
                  page: _currentPage,
                  pageCount: currentChapter.pages.length,
                  prev: _prevChapterOf(series, currentChapter),
                  next: _nextChapterOf(series, currentChapter),
                  onPrev: (ch) => _switchToChapter(ch),
                  onNext: (ch) => _switchToChapter(ch),
                  onSeek: (page) => _readerViewKey.currentState?.jumpToPage(page),
                  onList: () => _scaffoldKey.currentState?.openEndDrawer(),
                  onMode: _showReadingSettings,
                  onBrightness: _showBrightnessSheet,
                  onDownload: _isOfflinePackage ? null : () => _downloadCurrent(series, currentChapter),
                  downloaded: _isOfflinePackage || ref.watch(downloadedChaptersProvider).contains(currentChapter.id),
                ),
              ),
            ),
          ),

          // FLOATING LOCK PILL: Hiển thị khi đang khóa màn hình (Giữ 2s hoặc nhấn đúp để mở)
          if (_isScreenLocked)
            Positioned(
              bottom: MediaQuery.of(context).padding.bottom + 24,
              right: 20,
              child: GestureDetector(
                onLongPress: _disableScreenLock,
                onDoubleTap: _disableScreenLock,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  decoration: BoxDecoration(
                    color: AppColors.darkSurface.withValues(alpha: 0.94),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: AppColors.primary, width: 1.5),
                    boxShadow: [
                      BoxShadow(color: Colors.black.withValues(alpha: 0.5), blurRadius: 14, offset: const Offset(0, 4)),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.lock_rounded, color: AppColors.primary, size: 18),
                      const SizedBox(width: 8),
                      Text(
                        '🔒 Đang khóa • Giữ 2s để mở',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

          // Watermark bản quyền nhẹ mang danh tính độc giả trên mọi chương (cả miễn phí lẫn trả phí)
          Positioned.fill(
            child: IgnorePointer(
              child: WatermarkOverlay(
                text: ref.watch(authStateProvider).user?.email ?? 'PanelForge Reader',
                opacity: 0.06,
              ),
            ),
          ),

          // Lớp bảo mật chống chụp màn hình / chuyển tác vụ
          if (_isPrivacyShieldActive)
            Positioned.fill(
              child: SecurityBlurShield(
                title: '🔒 BẢO VỆ BẢN QUYỀN NỘI DUNG',
                message:
                    'Nội dung truyện tranh tạm thời được che mờ khi chuyển tác vụ hoặc kích hoạt công cụ chụp màn hình.',
                onDismiss: () {
                  setState(() => _isPrivacyShieldActive = false);
                },
              ),
            ),
        ],
      ),
    );
  }

  /// Thẻ cuối tập (M5): chấm sao tập theo ấn bản, Theo dõi, Chia sẻ, Tập tiếp theo, Về danh sách tập.
  /// Không bình luận / thích / lời tác giả.
  Widget _buildEndOfChapterCard(SeriesItem series, ChapterItem currentChapter) {
    final next = _nextChapterOf(series, currentChapter);
    final following = PreferencesService.isFollowing(series.id);
    final ink = Color(_themeMode.textColor);
    final nextLang = next == null ? _activeLanguage : _languageForChapter(next);
    final nextLocked =
        next != null &&
        next.isLockedFor(nextLang) &&
        !next.canReadEdition(nextLang, ref.watch(unlockedChaptersProvider));
    final nextLabel = next == null
        ? null
        : nextLocked
        ? 'Mở khóa ${PfFormat.episode(next.chapterNumber).toLowerCase()} · ${PfFormat.vnd(next.priceVndFor(nextLang))}'
        : 'Đọc tiếp ${PfFormat.episode(next.chapterNumber).toLowerCase()}';
    return Material(
      key: const ValueKey('end-of-chapter-card'),
      type: MaterialType.transparency,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(PfSpace.screenMargin, PfSpace.xl, PfSpace.screenMargin, PfSpace.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              header: true,
              child: Text(
                'Hết ${PfFormat.episode(currentChapter.chapterNumber).toLowerCase()}',
                textAlign: TextAlign.center,
                style: PfText.titleMd.copyWith(color: ink.withValues(alpha: 0.74)),
              ),
            ),
            const SizedBox(height: PfSpace.md),
            // Thẻ luôn nền sáng như mockup, kể cả khi nền đọc tối.
            Theme(
              data: PfTheme.light,
              child: Builder(
                builder: (context) {
                  final c = context.pf;
                  return Container(
                    padding: const EdgeInsets.all(PfSpace.lg),
                    decoration: BoxDecoration(
                      color: c.surfaceContainer,
                      borderRadius: BorderRadius.circular(PfRadius.card),
                      boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 24, offset: Offset(0, 8))],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (!_isOfflinePackage) ...[
                          ChapterRatingBar(
                            series: series,
                            chapterId: currentChapter.id,
                            language: _activeLanguage,
                            textColor: c.onSurface,
                          ),
                          const SizedBox(height: PfSpace.lg),
                          Row(
                            children: [
                              Expanded(
                                child: PfOutlineButton(
                                  key: const ValueKey('end-card-follow'),
                                  label: following ? 'Đang theo dõi' : '+ Theo dõi',
                                  onPressed: _followBusy ? null : () => _toggleFollow(series),
                                ),
                              ),
                              const SizedBox(width: PfSpace.sm),
                              Expanded(
                                child: PfOutlineButton(
                                  key: const ValueKey('end-card-share'),
                                  label: 'Chia sẻ',
                                  onPressed: () => _share(series),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: PfSpace.lg),
                        ],
                        if (nextLabel != null)
                          PfPrimaryButton(
                            key: const ValueKey('end-card-next'),
                            label: nextLabel,
                            expand: true,
                            onPressed: () => _switchToChapter(next!),
                          )
                        else
                          Text(
                            'Bạn đã đọc tới tập mới nhất. Theo dõi bộ truyện để nhận thông báo tập mới.',
                            textAlign: TextAlign.center,
                            style: PfText.bodySm.copyWith(color: c.onSurfaceMeta),
                          ),
                        const SizedBox(height: PfSpace.sm),
                        PfOutlineButton(
                          key: const ValueKey('end-card-episodes'),
                          label: 'Về danh sách tập',
                          expand: true,
                          onPressed: () => context.go('/series/${series.id}'),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _share(SeriesItem series) async {
    final link = AppInfo.seriesDeepLink(series.id);
    await Clipboard.setData(ClipboardData(text: 'Đọc "${series.title}" trên PanelForge: $link'));
    if (mounted) showPfToast(context, 'Đã sao chép liên kết để chia sẻ');
  }

  Future<void> _switchToChapter(ChapterItem chapter) async {
    if (kIsWeb && GoRouter.maybeOf(context) != null && chapter.id != _currentChapter?.id) {
      final location = readerPath(widget.seriesId, chapter.id, language: _preferredLanguage);
      Router.neglect(context, () => context.replace(location));
      return;
    }
    _showHud = true;
    await _loadData(chapterId: chapter.id, seriesHint: _isOfflinePackage ? null : _series);
  }

  Widget _editionMenu() =>
      EditionLanguageMenu(current: _activeLanguage, options: _chapterLanguages, onSelected: _changeEdition);

  Future<void> _toggleFollow(SeriesItem series) async {
    setState(() => _followBusy = true);
    try {
      if (!await ensureLoggedInForReading(context, ref, series: series) || !mounted) return;
      await PreferencesService.toggleFollow(series.id);
      if (mounted) ref.read(followUpdatesProvider.notifier).recompute();
    } finally {
      if (mounted) setState(() => _followBusy = false);
    }
  }

  /// Màn hình Paywall khóa chương truyện giao diện Dark Obsidian
  Widget _buildPaywallView(SeriesItem series, ChapterItem currentChapter) {
    if (!ref.watch(authStateProvider).isAuthenticated) {
      return Scaffold(
        key: _scaffoldKey,
        backgroundColor: AppColors.darkBg,
        endDrawer: _buildTableOfContentsDrawer(series, currentChapter),
        appBar: AppBar(
          title: Text(series.title),
          leading: BackButton(onPressed: () => context.popOrGo('/series/${widget.seriesId}')),
          actions: [if (_chapterLanguages.length > 1) _editionMenu()],
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.lock_rounded, color: AppColors.primary, size: 40),
                const SizedBox(height: 16),
                Text('Đăng nhập để mở khóa Chương ${currentChapter.numberLabel}.', textAlign: TextAlign.center),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: () async {
                    if (!await ensureLoggedInForReading(context, ref, series: series) || !mounted) return;
                    await _loadData(chapterId: currentChapter.id, edition: _activeLanguage);
                  },
                  child: const Text('Đăng nhập'),
                ),
                TextButton(
                  onPressed: () => _scaffoldKey.currentState?.openEndDrawer(),
                  child: const Text('Chọn chương khác'),
                ),
              ],
            ),
          ),
        ),
      );
    }
    final wallet = ref.watch(walletNotifierProvider).asData?.value;
    final cachedVnd = PreferencesService.getLocalBalanceVnd();
    final balanceVnd = wallet?.balanceVnd ?? cachedVnd;

    final priceVnd = currentChapter.priceVnd;

    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: AppColors.darkBg,
      endDrawer: _buildTableOfContentsDrawer(series, currentChapter),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 20),
          onPressed: () => context.popOrGo('/series/${widget.seriesId}'),
        ),
        title: Text(
          series.title,
          style: GoogleFonts.newsreader(fontSize: 18, fontWeight: FontWeight.w700, color: Colors.white),
        ),
        actions: [
          if (_chapterLanguages.length > 1) _editionMenu(),
          IconButton(
            icon: const Icon(Icons.menu_book_rounded, color: Colors.white),
            tooltip: 'Mục lục chương',
            onPressed: () {
              _scaffoldKey.currentState?.openEndDrawer();
            },
          ),
        ],
      ),
      body: Stack(
        children: [
          Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Icon khóa
                  Container(
                    width: 88,
                    height: 88,
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                      border: Border.all(color: AppColors.primary.withValues(alpha: 0.5), width: 2),
                    ),
                    child: const Icon(Icons.lock_rounded, size: 44, color: AppColors.primary),
                  ),
                  const SizedBox(height: 20),

                  Text(
                    'Chương Này Đang Bị Khóa',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.newsreader(fontSize: 24, fontWeight: FontWeight.w700, color: Colors.white),
                  ),
                  const SizedBox(height: 8),

                  Text(
                    'Chương "${currentChapter.title}" yêu cầu mở khóa để đọc toàn bộ nội dung bản vẽ chất lượng cao và tính năng dịch thuật.',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.plusJakartaSans(fontSize: 13, height: 1.5, color: AppColors.darkTextSecondary),
                  ),
                  const SizedBox(height: 24),

                  // Thẻ thông tin giá & số dư ví
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.darkSurface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.darkBorder),
                    ),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Giá mở khóa chương:',
                              style: GoogleFonts.plusJakartaSans(fontSize: 13, color: AppColors.darkTextSecondary),
                            ),
                            Row(
                              children: [
                                const Icon(Icons.account_balance_wallet_rounded, size: 15, color: AppColors.primary),
                                const SizedBox(width: 4),
                                Text(
                                  formatVnd(priceVnd),
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.primary,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 8),
                          child: Divider(color: AppColors.darkBorder, height: 1),
                        ),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Số dư ví của bạn:',
                              style: GoogleFonts.plusJakartaSans(fontSize: 13, color: AppColors.darkTextSecondary),
                            ),
                            Text(
                              balanceVnd == null ? 'Đang tải...' : formatVnd(balanceVnd),
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: balanceVnd == null
                                    ? AppColors.darkTextSecondary
                                    : (balanceVnd >= priceVnd ? AppColors.mint : AppColors.rose),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Nút Mở khóa ngay
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: () {
                        UnlockChapterBottomSheet.show(
                          context,
                          chapter: currentChapter,
                          series: series,
                          language: _activeLanguage,
                          navigateToReaderOnUnlock: false,
                          onUnlocked: () {
                            if (!mounted) return;
                            _loadData(chapterId: currentChapter.id, edition: _activeLanguage, seriesHint: series);
                          },
                        );
                      },
                      icon: const Icon(Icons.lock_open_rounded, size: 18),
                      label: Text(
                        'Mở Khóa Ngay (${formatVnd(priceVnd)})',
                        style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w800),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Nút Nạp tiền vào Ví
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () {
                        WalletTopupDialog.show(context, initialTab: 0, seriesId: series.id);
                      },
                      icon: const Icon(Icons.add_circle_outline_rounded, size: 18, color: AppColors.primary),
                      label: Text(
                        'Nạp Tiền Vào Ví',
                        style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700, color: Colors.white),
                      ),
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: AppColors.darkBorder),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Nút xem mục lục
                  TextButton.icon(
                    onPressed: () {
                      _scaffoldKey.currentState?.openEndDrawer();
                    },
                    icon: const Icon(Icons.menu_book_rounded, size: 16, color: AppColors.darkTextSecondary),
                    label: Text(
                      'Chọn chương truyện khác',
                      style: GoogleFonts.plusJakartaSans(fontSize: 13, color: AppColors.darkTextSecondary),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_isPrivacyShieldActive)
            Positioned.fill(
              child: SecurityBlurShield(
                title: '🔒 BẢO VỆ BẢN QUYỀN NỘI DUNG',
                message: 'Nội dung tạm thời được che mờ khi chuyển tác vụ hoặc kích hoạt công cụ chụp màn hình.',
                onDismiss: () {
                  setState(() => _isPrivacyShieldActive = false);
                },
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildTableOfContentsDrawer(SeriesItem series, ChapterItem currentChapter) {
    return Drawer(
      backgroundColor: AppColors.darkSurface,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Drawer Header
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'MỤC LỤC BỘ TRUYỆN',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: AppColors.primary,
                      letterSpacing: 1.2,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    series.title,
                    style: GoogleFonts.newsreader(fontSize: 20, fontWeight: FontWeight.w700, color: Colors.white),
                  ),
                ],
              ),
            ),

            const Divider(color: AppColors.darkBorder, height: 1),

            // Chapters List
            Expanded(
              child: ListView.builder(
                itemCount: series.chapters.length,
                itemBuilder: (context, index) {
                  final ch = series.chapters[index];
                  final isCurrent = ch.id == currentChapter.id;
                  final isUnlocked = _isChapterUnlocked(ch);
                  final isDownloaded = PreferencesService.isChapterDownloaded(ch.id);

                  return Container(
                    decoration: BoxDecoration(
                      border: Border(
                        left: BorderSide(color: isCurrent ? AppColors.primary : Colors.transparent, width: 4),
                      ),
                    ),
                    child: ListTile(
                      tileColor: isCurrent ? AppColors.primary.withValues(alpha: 0.12) : Colors.transparent,
                      title: Text(
                        ch.title,
                        style: GoogleFonts.newsreader(
                          fontSize: 15,
                          fontWeight: isCurrent ? FontWeight.w700 : FontWeight.w500,
                          color: isCurrent ? AppColors.primary : Colors.white,
                        ),
                      ),
                      subtitle: Text(
                        '${ch.pageCount > 0 ? '${ch.pageCount} trang' : 'Đang cập nhật'} • ${ch.releaseDate}',
                        style: GoogleFonts.plusJakartaSans(fontSize: 11, color: AppColors.darkTextSecondary),
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (isDownloaded)
                            const Padding(
                              padding: EdgeInsets.only(right: 6),
                              child: Icon(Icons.check_circle_rounded, color: AppColors.mint, size: 16),
                            ),
                          if (isCurrent)
                            const Icon(Icons.menu_book_rounded, color: AppColors.primary, size: 16)
                          else if (ch.isFree)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: AppColors.mint.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                'FREE',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.mint,
                                ),
                              ),
                            )
                          else if (isUnlocked)
                            const Icon(Icons.lock_open_rounded, color: AppColors.mint, size: 16)
                          else
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: AppColors.primary.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.lock_rounded, size: 11, color: AppColors.primary),
                                  const SizedBox(width: 3),
                                  Text(
                                    formatVnd(ch.priceVnd),
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.primary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                      onTap: () => _onSelectChapter(ch),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Thanh trên trình đọc (M5): nền sân khấu trong suốt 90%.
class _ReaderTopBar extends StatelessWidget {
  const _ReaderTopBar({
    required this.seriesTitle,
    required this.episodeLine,
    required this.onBack,
    required this.minHeight,
    this.fallbackNote,
    this.edition,
  });

  final String seriesTitle;
  final String episodeLine;
  final String? fallbackNote;
  final VoidCallback onBack;
  final Widget? edition;
  final double minHeight;

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    final safe = MediaQuery.paddingOf(context);
    return Container(
      constraints: BoxConstraints(minHeight: safe.top + minHeight),
      padding: EdgeInsets.only(top: safe.top, left: safe.left + PfSpace.sm, right: safe.right + PfSpace.sm),
      decoration: BoxDecoration(
        color: c.stageStart.withValues(alpha: 0.9),
        border: Border(bottom: BorderSide(color: Colors.white.withValues(alpha: 0.08))),
      ),
      child: Row(
        children: [
          PfBackButton(color: PfColors.onStage, onPressed: onBack),
          const SizedBox(width: PfSpace.xs),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: PfSpace.xs),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    seriesTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: PfText.bodySm.copyWith(color: PfColors.onStage),
                  ),
                  Text(
                    episodeLine,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: PfText.labelMd.copyWith(color: PfColors.onStageMeta),
                  ),
                  if (fallbackNote != null)
                    Text(
                      fallbackNote!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: PfText.labelSm.copyWith(color: PfColors.onStage),
                    ),
                ],
              ),
            ),
          ),
          ?edition,
        ],
      ),
    );
  }
}

/// Thanh dưới trình đọc (M5).
class _ReaderBottomBar extends StatelessWidget {
  const _ReaderBottomBar({
    required this.page,
    required this.pageCount,
    required this.prev,
    required this.next,
    required this.onPrev,
    required this.onNext,
    required this.onSeek,
    required this.onList,
    required this.onMode,
    required this.onBrightness,
    required this.onDownload,
    required this.downloaded,
  });

  /// Chiều cao phần nội dung (không tính vùng an toàn) — trình đọc chừa đúng chừng này ở đáy.
  static const double height = 112;

  final int page;
  final int pageCount;
  final ChapterItem? prev;
  final ChapterItem? next;
  final ValueChanged<ChapterItem> onPrev;
  final ValueChanged<ChapterItem> onNext;
  final ValueChanged<int> onSeek;
  final VoidCallback onList;
  final VoidCallback onMode;
  final VoidCallback onBrightness;
  final VoidCallback? onDownload;
  final bool downloaded;

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    final safe = MediaQuery.paddingOf(context);
    final linkStyle = PfText.labelMd;
    return Container(
      padding: EdgeInsets.fromLTRB(
        safe.left + PfSpace.sm,
        PfSpace.xs,
        safe.right + PfSpace.sm,
        safe.bottom + PfSpace.xs,
      ),
      decoration: BoxDecoration(
        color: c.stageStart.withValues(alpha: 0.95),
        border: Border(top: BorderSide(color: Colors.white.withValues(alpha: 0.08))),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              TextButton(
                key: const ValueKey('reader-prev-episode'),
                onPressed: prev == null ? null : () => onPrev(prev!),
                style: TextButton.styleFrom(
                  foregroundColor: PfColors.onStageMeta,
                  minimumSize: const Size(0, 44),
                  textStyle: linkStyle,
                ),
                child: Text(prev == null ? '‹' : '‹ ${PfFormat.episode(prev!.chapterNumber)}'),
              ),
              Expanded(
                child: Row(
                  children: [
                    Expanded(
                      child: SliderTheme(
                        data: SliderTheme.of(context).copyWith(
                          trackHeight: 6,
                          activeTrackColor: PfColors.accent,
                          inactiveTrackColor: Colors.white.withValues(alpha: 0.14),
                          thumbColor: PfColors.accent,
                          overlayShape: SliderComponentShape.noOverlay,
                          thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
                        ),
                        child: Slider(
                          key: const ValueKey('reader-page-slider'),
                          value: page.clamp(1, pageCount < 1 ? 1 : pageCount).toDouble(),
                          min: 1,
                          max: pageCount < 2 ? 2 : pageCount.toDouble(),
                          semanticFormatterCallback: (v) => 'Trang ${v.round()} trên $pageCount',
                          onChanged: pageCount < 2 ? null : (v) => onSeek(v.round()),
                        ),
                      ),
                    ),
                    const SizedBox(width: PfSpace.sm),
                    Text(
                      '$page / $pageCount',
                      style: PfText.labelSm.copyWith(color: PfColors.onStage, fontFeatures: PfText.tabular),
                    ),
                  ],
                ),
              ),
              TextButton(
                key: const ValueKey('reader-next-episode'),
                onPressed: next == null ? null : () => onNext(next!),
                style: TextButton.styleFrom(
                  foregroundColor: PfColors.onStage,
                  minimumSize: const Size(0, 44),
                  textStyle: linkStyle,
                ),
                child: Text(next == null ? '›' : '${PfFormat.episode(next!.chapterNumber)} ›'),
              ),
            ],
          ),
          Row(
            children: [
              _BarAction(
                icon: Icons.format_list_bulleted_rounded,
                label: 'Danh sách',
                tooltip: 'Mục lục chương',
                onTap: onList,
              ),
              _BarAction(icon: Icons.view_day_outlined, label: 'Chế độ đọc', onTap: onMode),
              _BarAction(icon: Icons.brightness_6_outlined, label: 'Độ sáng', onTap: onBrightness),
              _BarAction(
                icon: downloaded ? Icons.offline_pin_rounded : Icons.download_rounded,
                label: downloaded ? 'Đã tải' : 'Tải về',
                onTap: downloaded ? null : onDownload,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _BarAction extends StatelessWidget {
  const _BarAction({required this.icon, required this.label, required this.onTap, this.tooltip});

  final IconData icon;
  final String label;
  final String? tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final fg = onTap == null ? PfColors.onStageMeta.withValues(alpha: 0.6) : PfColors.onStageMeta;
    final button = InkWell(
      onTap: onTap,
      borderRadius: PfRadius.tileAll,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 20, color: fg),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: PfText.labelSm.copyWith(color: fg),
            ),
          ],
        ),
      ),
    );
    return Expanded(
      child: tooltip == null ? button : Tooltip(message: tooltip!, child: button),
    );
  }
}
