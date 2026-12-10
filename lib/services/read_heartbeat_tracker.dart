import 'dart:async';
import 'dart:math';

/// Một beacon đọc — khớp `ReadHeartbeatRequest` của Backend (POST /api/catalog/chapters/{id}/read-heartbeat).
class ReadHeartbeat {
  final String sessionId;
  final int pageIndex;
  final int dwellSeconds;
  final bool completed;
  final String? languageCode;

  const ReadHeartbeat({
    required this.sessionId,
    required this.pageIndex,
    required this.dwellSeconds,
    required this.completed,
    this.languageCode,
  });

  Map<String, dynamic> toJson() => {
        'sessionId': sessionId,
        'pageIndex': pageIndex,
        'dwellSeconds': dwellSeconds,
        'completed': completed,
        'platform': 'mobile',
        'languageCode': ?languageCode,
      };
}

typedef HeartbeatSender = Future<void> Function(String chapterId, ReadHeartbeat beat);

/// RDR-03 (BR-32): theo dõi một phiên đọc chương trên Mobile và gửi beacon — khi mở, mỗi [interval] lúc app đang
/// mở, ngay khi tới trang cuối, và lần cuối khi app chạy nền / rời chương. Thời gian đọc chỉ đếm lúc app ở
/// foreground và gửi dạng lũy kế, nên beacon trễ hoặc mất không làm sai số liệu. Lỗi mạng bị bỏ qua (số liệu thống kê).
class ReadHeartbeatTracker {
  static const interval = Duration(seconds: 15);

  final HeartbeatSender _send;
  final DateTime Function() _now;

  String? _chapterId;
  String? _language;
  String _sessionId = '';
  int _totalPages = 0;
  int _maxPage = 0;
  bool _completed = false;
  bool _sentCompleted = false;
  Duration _dwell = Duration.zero;
  DateTime? _activeSince;
  Timer? _timer;

  ReadHeartbeatTracker(this._send, {DateTime Function()? now}) : _now = now ?? DateTime.now;

  String get sessionId => _sessionId;

  /// Bắt đầu phiên mới cho chương [chapterId]; phiên cũ (nếu có) được kết thúc trước.
  void start({required String chapterId, required int totalPages, String? language, int pageIndex = 0}) {
    finish();
    _chapterId = chapterId;
    _language = language;
    _sessionId = _newSessionId();
    _totalPages = totalPages;
    _maxPage = 0;
    _completed = false;
    _sentCompleted = false;
    _dwell = Duration.zero;
    _activeSince = _now();
    _timer = Timer.periodic(interval, (_) {
      if (_activeSince != null) _beat();
    });
    onPage(pageIndex, silent: true);
    _beat();
  }

  /// [pageIndex] đếm từ 0.
  void onPage(int pageIndex, {bool silent = false}) {
    if (_chapterId == null || _totalPages <= 0) return;
    _maxPage = max(_maxPage, min(pageIndex, _totalPages - 1));
    if (_maxPage >= _totalPages - 1) _completed = true;
    if (_completed && !_sentCompleted && !silent) {
      _sentCompleted = true;
      _beat();
    }
  }

  /// App chạy nền: dừng đếm thời gian và gửi beacon.
  void pause() {
    if (_chapterId == null || _activeSince == null) return;
    _beat();
    _activeSince = null;
  }

  void resume() {
    if (_chapterId == null || _activeSince != null) return;
    _activeSince = _now();
  }

  /// Rời chương / đóng trình đọc: gửi beacon cuối.
  void finish() {
    _timer?.cancel();
    _timer = null;
    if (_chapterId == null) return;
    _beat();
    _chapterId = null;
    _activeSince = null;
  }

  void _beat() {
    final id = _chapterId;
    if (id == null) return;
    final now = _now();
    if (_activeSince != null) {
      _dwell += now.difference(_activeSince!);
      _activeSince = now;
    }
    if (_completed) _sentCompleted = true;
    _send(
      id,
      ReadHeartbeat(
        sessionId: _sessionId,
        pageIndex: _maxPage,
        dwellSeconds: _dwell.inSeconds,
        completed: _completed,
        languageCode: _language,
      ),
    ).catchError((Object _) {});
  }

  static String _newSessionId() {
    final rnd = Random.secure();
    return List.generate(16, (_) => rnd.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
  }
}
