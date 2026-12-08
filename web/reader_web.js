// Toàn màn hình cho trình đọc trên Flutter Web — giống ReaderChapterView của panelforge-fe (phím F).
// Dart gọi qua lib/services/reader_fullscreen_web.dart.
(function () {
  window.pfIsFullscreen = function () {
    return !!document.fullscreenElement;
  };

  window.pfToggleFullscreen = function () {
    if (!document.fullscreenElement) {
      const el = document.documentElement;
      if (el.requestFullscreen) el.requestFullscreen().catch(function () {});
    } else if (document.exitFullscreen) {
      document.exitFullscreen().catch(function () {});
    }
  };

  window.pfExitFullscreen = function () {
    if (document.fullscreenElement && document.exitFullscreen) {
      document.exitFullscreen().catch(function () {});
    }
  };
})();
