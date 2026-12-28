# CLAUDE.md – PanelForge Mobile (`panelforge-mobile`)

Flutter 3.44+ & Dart 3.12+ · Riverpod (`flutter_riverpod`) · GoRouter (`go_router`) · Dio (`dio`) · CachedNetworkImage · Offline Bookmarks & Audio/Sketch Annotations.

## Central Knowledge Base & Spec (Tất cả tài liệu đọc tại Hub)

> 🚨 **QUY TẮC CỐT LÕI:** Tất cả tài liệu đặc tả, nghiệp vụ, hiểu biết hệ thống, kiến trúc và kế hoạch triển khai **ĐƯỢC ĐỌC TẬP TRUNG TẠI `../panelforge-hub/docs/`**, KHÔNG đọc tại các repo riêng lẻ.

- **Master Spec V2.6:** `../panelforge-hub/docs/V2.6/PANELFORGE_MASTER_SPECIFICATION_V2_6.md` (quyết định Q1–Q14, BR-xx, 5 vai trò, 5 luồng CF1–CF5). Trích dẫn mã BR-xx / Module trong commit.
- **Kế hoạch triển khai (Plans):** `../panelforge-hub/docs/note/PANELFORGE_V2_6_IMPLEMENTATION_PLAN.md` và `../panelforge-hub/docs/note/plans/07_READER_PLAN.md`. Không tạo hay lưu file plan trong repo này.
- **Thuật ngữ & State Machines:** `../panelforge-hub/docs/standards/` (Ubiquitous Language, State Machine standards).
- **Team Workboard:** `../panelforge-hub/docs/tracking/TEAM_WORKBOARD.md`. Cập nhật trạng thái tác vụ cho cả nhóm xem.
## Quick Commands

```bash
flutter pub get
flutter analyze
flutter test
flutter run
```

Release cho Google Play (gói AAB):

```bash
flutter build appbundle --release --dart-define=API_BASE_URL=https://<máy chủ production>
```

- Cần `android/key.properties` + upload keystore (mẫu: `android/key.properties.example`, cả hai đã .gitignore). Thiếu key hoặc thiếu `API_BASE_URL` https → Gradle chặn `bundleRelease`.
- Bản release chỉ gọi HTTPS; HTTP (cleartext) chỉ bật ở manifest `src/debug` / `src/profile` cho máy chủ dev.
- Tăng `version: x.y.z+N` trong `pubspec.yaml` (N = versionCode) mỗi lần upload, và giữ `AppInfo.version` khớp.

Backend API Base URL:
- Bản build có `--dart-define=API_BASE_URL=...` → dùng địa chỉ đó (bắt buộc cho release).
- Không có (dev): Android Emulator `http://10.0.2.2:5044`; iOS / Desktop / Web `http://localhost:5044`.
- Base URL is chosen automatically by `services/api_config.dart` (no in-app server config screen).
- Đăng nhập Google: lỗi đổi token / backend thì báo lỗi, không tạo phiên chỉ có trên máy.
- Catalog đầy đủ được lưu sau mỗi lần tải thành công; mất mạng (lỗi kết nối / 5xx) thì Trang chủ dùng bản đã lưu kèm dải "Không có kết nối".
- Deep link: `panelforge://app/series/<id>` (Android intent-filter + iOS CFBundleURLTypes) → GoRouter mở `/series/<id>`.
- Link mời người duyệt (F-22): `panelforge://app/review/invite/<token>` (Android) hoặc URL web `/review/invite/<token>` → `PreviewChapterPage`, không cần đăng nhập. Gọi `/api/preview/*` qua `PreviewService` (Dio riêng, không Authorization/cookie, ảnh chỉ giữ trong bộ nhớ).

## Project Structure & Navigation Map

Giao diện theo bản redesign "Mobile redesign" (M1–M18, TASK-40). Bottom nav 5 tab: **Truyện** `/` · **Thư viện** `/library` · **Ví** `/wallet` · **Thông báo** `/notifications` (số chưa đọc = `bellBadgeCountProvider`) · **Hồ sơ** `/profile`.
Màn push (trên root navigator): `/search`, `/genres`, `/ranking`, `/schedule`, `/series/:id`, `/reader/:id`, `/wallet/history`, `/wallet/purchased`,
`/notifications/settings`, `/settings`, `/settings/devices`, `/downloads`, `/legal/:id`, `/login`, `/review/invite/:token`; `/debug/components` (chỉ debug) là gallery design system.

```
lib/
├── main.dart                          # MaterialApp.router: PfTheme.light / PfTheme.dark theo appThemeModeProvider, cỡ chữ, AppGateOverlay
├── design/                            # Design system (import một file: design/pf_ui.dart)
│   ├── pf_tokens.dart                 # PfColors (context.pf: surface, surfaceContainer, onSurface*, outline*, stage*; successFg/Bg, warningFg/Bg, errorFg/Bg theo chế độ), PfSpace, PfRadius, PfStroke, PfShadow.hard, PfText, PfMotion
│   ├── pf_theme.dart                  # PfTheme.light / .dark (Be Vietnam Pro; Bangers cho tiêu đề trang và tên truyện nổi bật)
│   ├── pf_format.dart                 # PfFormat: vnd, date, dayMonth, time, episode, ago, dayHeading
│   ├── pf_gallery_page.dart           # /debug/components
│   └── components/                    # pf_bars (PfRootTopBar, PfPushedTopBar, PfNavItem), pf_buttons (PfPrimaryButton, PfOutlineButton, PfLinkButton),
│                                      # pf_controls (PfChipBar, PfUnderlineTabs, PfSettingsRow), pf_covers (PfCover, PfSeriesRow, PfCoverGrid),
│                                      # pf_comic (PfFeaturePanel, PfRays, PfLogoMark, PfCellGrid, PfInfoCell),
│                                      # pf_surfaces (PfCard, PfSectionCard, PfDividedCard (có title), PfStatusStrip, PfTone), pf_feedback (PfMessageCard, PfOfflineBanner, PfSkeleton,
│                                      # PfCoverGridSkeleton, PfListSkeleton, showPfToast / pfToastSnackBar, showPfSheet)
├── navigation/
│   ├── app_router.dart                # GoRouter (StatefulShellRoute 5 tab) + redirect /reader khi chưa đăng nhập (safeLoginRedirect)
│   ├── scaffold_with_nav_bar.dart     # Bottom nav 5 tab, PfOfflineBanner khi mất mạng, bật autoDownloadProvider
│   ├── read_guard.dart                # ensureLoggedInForReading / openReaderGuarded / readerPath
│   └── back_navigation.dart
├── models/                            # api_dtos, auth_models, comic_model, comic_package_models, notification_model (AppNotification, NotificationPrefs),
│                                      # ranking_models, wallet_models (WalletOrder, PurchasedEpisode)
├── providers/
│   ├── api_providers.dart             # ApiClient, Auth, theme mode, text scale, loginSuccessTick
│   ├── catalog_providers.dart         # catalogSeriesProvider + CatalogSections, rankingFromCatalog
│   ├── connectivity_provider.dart     # trạng thái mạng, isOnUnmeteredNetwork (Wi-Fi only)
│   ├── library_sync_provider.dart     # Đồng bộ Đọc sau / Theo dõi / Yêu thích / Lịch sử với /api/users/me/library
│   └── notification_providers.dart    # notificationsProvider, followUpdatesProvider, noticeFeedProvider (30 ngày), notificationPrefsProvider, bellBadgeCountProvider
├── services/                          # api_client/api_config, auth_service, catalog_service, cbz_package_service, monetization_service (ví, đơn nạp, tập đã mua),
│                                      # notification_service, library_sync_service, preferences_service, push_permission_service (kênh native
│                                      # com.panelforge/notifications), auto_download_service, google_play_billing_service, preview_service, screen_security_service, ...
├── screens/
│   ├── explore/explore_page.dart      # M1 Trang chủ (tab Truyện)
│   ├── explore/genres_ranking_page.dart # M2 Thể loại & Bảng xếp hạng (/genres, /ranking)
│   ├── explore/search_page.dart       # M3 Tìm kiếm
│   ├── explore/series_detail_page.dart # M4 Chi tiết truyện (ấn bản, danh sách tập, mua/tải)
│   ├── explore/schedule_page.dart     # M17 Lịch ra tập
│   ├── explore/series_grid_page.dart  # Xem tất cả dạng lưới
│   ├── reader/comic_reader_page.dart  # M5 Trình đọc cuộn dọc (AdaptiveWebtoonView), thanh trên/dưới, sheet độ sáng & đọc ban đêm
│   ├── library/library_page.dart      # M7 Thư viện: Đang đọc / Theo dõi / Đọc sau / Yêu thích / Đã mua / Đã tải
│   ├── shop/shop_page.dart            # M8 Ví (nạp VietQR, giao dịch gần đây); M6 mở khóa tập ở widgets/unlock_chapter_bottom_sheet.dart
│   ├── wallet/wallet_history_page.dart # M10 Lịch sử nạp (GET /api/wallet/orders)
│   ├── wallet/purchased_page.dart     # M11 Truyện đã mua (GET /api/wallet/purchases)
│   ├── notifications/notifications_page.dart          # M12 Thông báo (Tập mới / Giao dịch / Hệ thống)
│   ├── notifications/notification_settings_page.dart  # M18 Cài đặt thông báo
│   ├── profile/profile_page.dart      # M13 Hồ sơ (tài khoản, 2FA, đọc truyện, ứng dụng)
│   ├── profile/settings_page.dart     # /settings "Cài đặt khác": dữ liệu, trợ giúp, công cụ tài khoản
│   ├── profile/active_devices_page.dart, downloads_page.dart, legal_page.dart
│   ├── auth/login_page.dart           # M14 Đăng nhập: nền trắng, tranh, tab Đăng nhập / Tạo tài khoản; Email → Mật khẩu / Đăng ký → 2FA / kích hoạt / quên mật khẩu
│   └── review/preview_chapter_page.dart # /review/invite/:token — xem thử có watermark (BR-16), góp ý
├── widgets/                           # adaptive_webtoon_view, locked_page_tile, text_region_*, watermark_overlay, security_blur_shield, edition_language_menu,
│                                      # unlock_chapter_bottom_sheet (M6), vietqr_payment_panel, wallet_topup_dialog, wallet_history (biên lai), two_factor_dialogs,
│                                      # read_login_prompt_sheet, offline_download, chapter_rating_bar, logout_dialog, reader_profile_sheet, forge_ui (ComicCard/ComicGrid cũ)
├── core/theme/app_theme.dart          # Bảng màu cũ (AppColors / ForgeColors) đã ánh xạ sang token redesign — chỉ còn cho widget chưa viết lại; màn mới dùng design/
└── theme/app_theme.dart               # Re-export đường dẫn cũ → core/theme
```

Quy ước UI: màn mới chỉ dùng `design/pf_ui.dart` (không `GoogleFonts`, `AppColors`, `ForgeColors`, màu hex trực tiếp); thông báo ngắn dùng `showPfToast`;
tải dữ liệu dùng skeleton (`PfSkeleton` / `PfListSkeleton` / `PfCoverGridSkeleton`), lỗi dùng `PfMessageCard.loadError` (Thử lại). Mọi màn phải đúng ở cả chế độ sáng và tối.

## Architectural & Coding Rules

1. **State Management:**
   - Use `flutter_riverpod` providers (StateNotifierProvider, FutureProvider, or Provider).
   - Never inject business logic into View build methods; delegate to Services/Providers.
2. **Networking & Serialization:**
   - All HTTP requests go through `ApiClient` (`dio`) with standard error catching.
   - Parse JSON using typed factory constructors (`fromJson`) in `models/*.dart`.
3. **Zero-Trust Security & Watermarking:**
   - Pre-release preview canvas MUST display `WatermarkOverlay` containing reviewer identity.
   - Expired or revoked review tokens (403) must immediately show the invalid-link screen of `preview_chapter_page.dart` with no page images.
4. **Lazy Authentication:**
   - Mở app vào thẳng Trang chủ; Khám phá, Tìm kiếm, Chi tiết truyện, DS Chương mở tự do khi chưa đăng nhập.
   - Mọi lối mở chương (đọc / tải CBZ) đi qua `ensureLoggedInForReading` / `openReaderGuarded` (`navigation/read_guard.dart`):
     chưa đăng nhập → sheet `ReadLoginPromptSheet` (ảnh bìa, "Tiếp Theo" / "Để sau") → Tiếp Theo push `/login`
     (M14: Email → Mật khẩu nếu đã có tài khoản / Đăng ký nếu chưa; nút "Tiếp theo" / "Đăng nhập"), đăng nhập xong tự mở tiếp đúng chương.
   - Router chặn `/reader/...` khi chưa đăng nhập → `/login?redirect=<chương>` (chỉ nhận đường dẫn nội bộ, `safeLoginRedirect`).
5. **Offline & Concurrency:**
   - Bookmarks and reading progress persist via `PreferencesService`.
   - Network image loading uses `CachedNetworkImage` with fallback error placeholders.
6. **Pre-commit Verification:**
   - Always run `flutter analyze` and pass with 0 errors before committing changes.

## Git workflow (bắt buộc cho mọi agent — Claude Code & Antigravity)

Bản cho Antigravity nằm ở `.agents/rules/git-workflow.md` (`trigger: always_on`); hai bản phải giống nhau.

- **Nhánh làm việc: `baominh`.** Mọi thay đổi đi vào `baominh`; không commit thẳng lên `main`. `main` chỉ nhận merge từ `baominh`.
- **Một agent:** làm trực tiếp trên `baominh` (`git checkout baominh && git pull --ff-only origin baominh`).
- **Nhiều agent (multi-agent / subagent / session song song):** mỗi agent làm trong **git worktree riêng**, nhánh con từ `baominh`:
  - `git worktree add ../.worktrees/panelforge-mobile-<task> -b baominh-<task> baominh`
  - Mỗi agent chỉ sửa file của task mình; hai agent không sửa cùng file; không sửa working tree chính khi agent khác đang chạy.
- **Xong mỗi task:**
  1. `flutter analyze` (0 issue) + `flutter test` (pass hết).
  2. Commit theo Conventional Commits (`feat(mobile): ...`).
  3. Worktree: `git checkout baominh && git merge --no-ff baominh-<task>` → giải quyết conflict → chạy lại analyze + test.
  4. `git push origin baominh`.
  5. `git checkout main && git pull --ff-only origin main && git merge --no-ff baominh` → analyze + test → `git push origin main` → `git checkout baominh`.
  6. Dọn worktree: `git worktree remove ../.worktrees/panelforge-mobile-<task>` và `git branch -d baominh-<task>`.
- **Cấm:** force-push, rebase lịch sử đã push trên `baominh`/`main`, `--no-verify`, push khi analyze/test còn lỗi.
