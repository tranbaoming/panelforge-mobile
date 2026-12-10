import 'package:flutter_test/flutter_test.dart';
import 'package:panelforge/services/read_heartbeat_tracker.dart';

void main() {
  group('ReadHeartbeatTracker (RDR-03)', () {
    late List<(String, ReadHeartbeat)> sent;
    late ReadHeartbeatTracker tracker;

    setUp(() => sent = []);

    var clock = DateTime(2026);
    ReadHeartbeatTracker make() => ReadHeartbeatTracker(
          (id, beat) async => sent.add((id, beat)),
          now: () => clock,
        );

    testWidgets('sends on open, every interval with cumulative dwell, once at the last page and on finish', (tester) async {
      {
        clock = DateTime(2026);
        tracker = make();
        tracker.start(chapterId: 'c1', totalPages: 3, language: 'vi');
        expect(sent, hasLength(1));
        expect(sent.first.$2.toJson()['platform'], 'mobile');

        clock = clock.add(ReadHeartbeatTracker.interval);
        await tester.pump(ReadHeartbeatTracker.interval);
        expect(sent, hasLength(2));
        expect(sent.last.$2.dwellSeconds, 15);
        expect(sent.last.$2.completed, isFalse);

        tracker.onPage(2);
        expect(sent, hasLength(3));
        expect(sent.last.$2.completed, isTrue);
        tracker.onPage(1);
        expect(sent, hasLength(3), reason: 'chỉ báo đọc hết một lần');

        tracker.finish();
        expect(sent, hasLength(4));
        expect(sent.last.$2.pageIndex, 2);
        expect(sent.map((s) => s.$2.sessionId).toSet(), hasLength(1));
      }
    });

    testWidgets('does not count background time and starts a new session per chapter', (tester) async {
      {
        clock = DateTime(2026);
        tracker = make();
        tracker.start(chapterId: 'c1', totalPages: 5);
        clock = clock.add(const Duration(seconds: 10));
        await tester.pump(const Duration(seconds: 10));
        tracker.pause();
        expect(sent.last.$2.dwellSeconds, 10);

        clock = clock.add(const Duration(minutes: 5));
        await tester.pump(const Duration(minutes: 5));
        expect(sent, hasLength(2), reason: 'không gửi khi app chạy nền');
        tracker.resume();
        clock = clock.add(const Duration(seconds: 5));
        await tester.pump(const Duration(seconds: 5));
        tracker.finish();
        expect(sent.last.$2.dwellSeconds, 15);

        final first = sent.last.$2.sessionId;
        tracker.start(chapterId: 'c2', totalPages: 5);
        expect(sent.last.$1, 'c2');
        expect(sent.last.$2.sessionId, isNot(first));
        tracker.finish();
      }
    });
  });
}
