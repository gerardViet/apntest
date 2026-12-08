import 'package:apntest/capture_diagnostics.dart';
import 'package:apntest/journal_export.dart';
import 'package:apntest/probe.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('diagnostics can be disabled completely', () {
    final journal = CaptureDiagnostics(() => 1, enabled: false);
    expect(journal.newAttempt(), isNull);
    journal.record('touch_down', null);
    expect(journal.snapshot(), isEmpty);
  });

  test('research events retain timing and correlation, not photo names', () {
    var now = 9;
    final journal = CaptureDiagnostics(() => now++, enabled: true);
    final first = journal.newAttempt();
    final second = journal.newAttempt();
    expect(first, isNot(second));
    journal.record('touch_down', first);
    final alias = journal.photoAlias('P7654321.DNG');
    journal.record(
      'capture_photo_matched',
      first,
      transaction: 17,
      fields: {'photo_alias': alias},
    );
    journal.record('touch_down', second);
    final rows = journal.snapshot();
    expect(rows.map((row) => row['elapsed_us']), [9, 10, 11]);
    expect(rows.map((row) => row['attempt']), [first, first, second]);
    expect(rows[1]['transaction'], 17);
    expect(journal.photoAlias('P7654321.DNG'), alias);
    expect(journal.photoAlias('P7654322.DNG'), isNot(alias));
    expect(encodeJournal(rows), isNot(contains('P7654321.DNG')));
    expect(journalSummary(rows[1]).keys, ['app', 'elapsed_us', 'event']);
  });

  test(
    'blocked touch and callback preserve eligibility and never write BLE',
    () {
      final probe = Probe(diagnosticsEnabled: true);
      addTearDown(probe.dispose);
      probe.setForeground(false);
      expect(probe.canCaptureFromLive, isFalse);
      final attempt = probe.observeCaptureTouch(false);
      probe.finishCaptureTouch(attempt!, 'disabled');

      // A rendered callback can be stale by the time the probe evaluates it.
      probe.captureFromLive(const Duration(seconds: 30), renderedEnabled: true);
      final rows = probe.captureDiagnostics.snapshot();
      expect(rows.map((row) => row['event']), [
        'touch_down',
        'touch_without_activation',
        'button_activation',
        'request_rejected',
      ]);
      expect(rows.first['blocked_by'], [
        'gatt_not_ready',
        'background',
        'not_streaming',
      ]);
      expect(rows.last['blocked_by'], rows.first['blocked_by']);
      expect(rows.last['attempt'], isNot(attempt));
      expect(probe.jsonLines, isNot(contains(attempt)));
      expect(probe.jsonLines, isNot(contains('write_request')));
    },
  );

  test('pointer geometry and trajectory stay out of the shareable summary', () {
    final probe = Probe(diagnosticsEnabled: true);
    addTearDown(probe.dispose);
    final attempt = probe.observeCaptureTouch(false)!;
    probe.recordCaptureTouchDetail(attempt, 'touch_pointer_result', {
      'local_x': 21.5,
      'trajectory': [
        [0, 0, 0],
        [1000, 4, -7],
      ],
      'button_top': 134.0,
      'scroll_delta': 12.0,
    });
    final detail = probe.captureDiagnostics.snapshot().last;
    expect(detail['attempt'], attempt);
    expect(detail['local_x'], 21.5);
    expect(detail['trajectory'], [
      [0, 0, 0],
      [1000, 4, -7],
    ]);
    expect(journalSummary(detail).keys, ['app', 'elapsed_us', 'event']);
    expect(probe.jsonLines, isNot(contains('touch_pointer_result')));
  });

  test('research trace is bounded and reports eviction', () {
    final journal = CaptureDiagnostics(() => 1, enabled: true);
    final attempt = journal.newAttempt();
    for (var i = 0; i <= CaptureDiagnostics.capacity; i++) {
      journal.record('touch_down', attempt);
    }
    final rows = journal.snapshot();
    expect(rows.length, CaptureDiagnostics.capacity + 1);
    expect(rows.first, {'event': 'events_evicted', 'count': 1});
  });
}
