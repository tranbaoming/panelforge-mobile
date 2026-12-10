import 'dart:async';
import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/api_dtos.dart';
import '../models/auth_models.dart';
import '../models/comic_package_models.dart';
import '../services/api_client.dart';
import '../services/auth_service.dart';
import '../services/catalog_service.dart';
import '../services/cbz_package_service.dart';
import '../services/preferences_service.dart';

export '../models/auth_models.dart';
export '../services/auth_service.dart';

export '../services/cbz_package_service.dart'
    show
        DownloadStatus,
        CbzPackageService,
        cbzPackageServiceProvider,
        downloadProgressProvider,
        downloadStatusProvider,
        chapterDownloadProgressProvider,
        chapterDownloadStatusProvider,
        downloadedChaptersProvider;

export '../services/monetization_service.dart'
    show
        MonetizationService,
        monetizationServiceProvider,
        walletNotifierProvider,
        unlockedChaptersProvider,
        chapterEntitlementsProvider;

final apiClientProvider = Provider<ApiClient>((ref) {
  return ApiClient();
});

final catalogServiceProvider = Provider<CatalogService>((ref) {
  return CatalogService(client: ref.watch(apiClientProvider));
});

/// Danh mục ngôn ngữ từ BE (TASK-56.4). Màn nào hiện tên ngôn ngữ thì watch để vẽ lại khi tải xong.
final contentLanguagesProvider = FutureProvider<List<ContentLanguageDto>>((ref) async {
  final catalog = await ref.watch(catalogServiceProvider).getContentLanguages();
  rememberContentLanguages(catalog);
  return catalog;
});

class ServerConnectedNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  @override
  set state(bool value) => super.state = value;
  void setConnected(bool value) => state = value;
}

/// Provider kiểm tra trạng thái kết nối máy chủ thực tế (true khi kết nối thành công)
final isServerConnectedProvider = NotifierProvider<ServerConnectedNotifier, bool>(ServerConnectedNotifier.new);

/// Chế độ Sáng / Tối của ứng dụng, lưu trong PreferencesService.
class AppThemeModeNotifier extends Notifier<ThemeMode> {
  @override
  ThemeMode build() => switch (PreferencesService.getAppThemeMode()) {
    'light' => ThemeMode.light,
    'system' => ThemeMode.system,
    _ => ThemeMode.dark,
  };

  Future<void> setMode(ThemeMode mode) async {
    state = mode;
    await PreferencesService.setAppThemeMode(mode.name);
  }
}

/// Hệ số cỡ chữ của app (Cài đặt → Cỡ chữ).
final textScaleProvider = NotifierProvider<TextScaleNotifier, double>(TextScaleNotifier.new);

class TextScaleNotifier extends Notifier<double> {
  @override
  double build() => PreferencesService.getTextScale();

  Future<void> set(double value) async {
    state = value;
    await PreferencesService.setTextScale(value);
  }
}

final appThemeModeProvider = NotifierProvider<AppThemeModeNotifier, ThemeMode>(AppThemeModeNotifier.new);

/// Provider tải danh sách Series phát hành từ backend
final publicCatalogProvider = FutureProvider.family<PagedCatalogResult, ({String? search, String? genre})>((
  ref,
  filter,
) async {
  final catalogService = ref.watch(catalogServiceProvider);
  return await catalogService.getSeries(search: filter.search, genre: filter.genre);
}, retry: (_, _) => null);

/// Provider tải chi tiết Series và danh sách chương
final publicSeriesDetailProvider = FutureProvider.family<PublicSeriesDetailDto, String>((ref, seriesId) async {
  final catalogService = ref.watch(catalogServiceProvider);
  return await catalogService.getSeriesDetail(seriesId);
}, retry: (_, _) => null);

/// Provider tải nội dung chương truyện để đọc
final publicChapterReadProvider = FutureProvider.family<PublicChapterReadDto, String>((ref, chapterId) async {
  final catalogService = ref.watch(catalogServiceProvider);
  return await catalogService.readChapter(chapterId);
}, retry: (_, _) => null);

/// Provider nạp gói Comic Package (CBZ / Online / Fallback) cho Reader
final loadedComicPackageProvider =
    FutureProvider.family<LoadedComicPackage, ({String chapterId, String? manifestUrl, String? cbzUrl})>((
      ref,
      args,
    ) async {
      final cbzService = ref.watch(cbzPackageServiceProvider);
      return await cbzService.loadPackage(
        chapterId: args.chapterId,
        manifestUrl: args.manifestUrl,
        cbzUrl: args.cbzUrl,
      );
    }, retry: (_, _) => null);

// ─── Authentication & Session Providers ─────────────────────────────────────
final authServiceProvider = Provider<AuthService>((ref) {
  final client = ref.watch(apiClientProvider);
  return AuthService(client: client);
});

/// Tăng mỗi lần đăng nhập / xác thực thành công (kể cả khi trước đó đã đăng nhập).
/// LoginPage nghe provider này để đóng màn hình ngay cả khi State của nó đã bị dựng lại
/// trong lúc chờ (vd. popup Google trên Web làm cửa sổ mất focus) — lúc đó authStateProvider
/// có thể không đổi giá trị nên `ref.listen(authStateProvider)` không bắn.
class LoginSuccessTick extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state = state + 1;
}

final loginSuccessTickProvider = NotifierProvider<LoginSuccessTick, int>(LoginSuccessTick.new);

class AuthNotifier extends Notifier<AuthState> {
  @override
  AuthState build() {
    AuthService.onAuthStateChanged = (newState) {
      state = newState;
      if (newState.isAuthenticated) ref.read(loginSuccessTickProvider.notifier).bump();
    };
    ApiClient.onSessionExpiredCallback = () {
      unawaited(AuthService.handleSessionExpired());
    };
    ref.onDispose(() {
      AuthService.onAuthStateChanged = null;
      ApiClient.onSessionExpiredCallback = null;
    });

    final cachedUser = PreferencesService.getAuthUser();
    if (cachedUser != null) {
      try {
        final user = AuthUser.fromJson(cachedUser);
        final isRestricted = PreferencesService.getIsRestrictedReader();
        final notice = PreferencesService.getRestrictionNotice();
        return AuthState(
          role: isRestricted ? MobileAuthRole.restrictedReader : MobileAuthRole.reader,
          user: user,
          restrictionNotice: notice,
        );
      } catch (_) {}
    }
    // Mặc định ban đầu khi chưa có phiên Reader hợp lệ: unauthenticated (hiển thị LoginPage)
    return AuthState.unauthenticated();
  }

  void continueAsGuest() {
    state = AuthState.guest();
  }

  void setUnauthenticated() {
    state = AuthState.unauthenticated();
  }

  void updateState(AuthState newState) {
    state = newState;
    if (newState.isAuthenticated) ref.read(loginSuccessTickProvider.notifier).bump();
  }

  /// Làm mới thông tin tài khoản hiện tại từ `GET /api/auth/me` (giữ nguyên role & landingContext).
  Future<AuthUser?> refreshCurrentUser() async {
    if (!state.isAuthenticated) return null;
    try {
      final freshUser = await ref.read(authServiceProvider).getMe();
      await PreferencesService.saveAuthUser(freshUser.toJson());
      state = state.copyWith(user: freshUser);
      return freshUser;
    } catch (_) {
      return state.user;
    }
  }

  Future<TwoFactorSetupModel> enableTwoFactor() {
    return ref.read(authServiceProvider).enableTwoFactor();
  }

  Future<String> confirmTwoFactorSetup(String code) async {
    final res = await ref.read(authServiceProvider).confirmTwoFactorSetup(code);
    if (res.user != null) {
      await PreferencesService.saveAuthUser(res.user!.toJson());
      state = state.copyWith(user: res.user);
    } else if (state.user != null) {
      final updated = state.user!.copyWith(twoFactorEnabled: true);
      await PreferencesService.saveAuthUser(updated.toJson());
      state = state.copyWith(user: updated);
    }
    await refreshCurrentUser();
    return res.message ?? 'Đã bật xác thực 2 bước (2FA) thành công.';
  }

  Future<String> disableTwoFactor(String code, String currentPassword) async {
    final msg = await ref.read(authServiceProvider).disableTwoFactor(code, currentPassword);
    if (state.user != null) {
      final updated = state.user!.copyWith(twoFactorEnabled: false);
      await PreferencesService.saveAuthUser(updated.toJson());
      state = state.copyWith(user: updated);
    }
    await refreshCurrentUser();
    return msg;
  }
}

final authStateProvider = NotifierProvider<AuthNotifier, AuthState>(AuthNotifier.new);
