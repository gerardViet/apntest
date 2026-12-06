import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:rangefinderlab/live_capture.dart';

class Scenario {
  final events = <String>[];
  final stages = <Object?>[];
  final closing = Completer<void>();
  final bleIdle = Completer<void>();
  final evidence = Completer<bool>();
  final photoImage = Completer<bool>();
  bool videoAvailable = true;
  bool reopenFails = false;
  late final flow = LiveCapture(
    now: () => Duration.zero,
    log: (event, fields) {
      if (event == 'live_capture_state') stages.add(fields['stage']);
    },
    suspendMeter: () => events.add('suspend'),
    closeVideo: () {
      events.add('close');
      return closing.future;
    },
    waitIdle: (_) {
      events.add('drain');
      return bleIdle.future;
    },
    take: () {
      events.add('capture');
      return true;
    },
    confirm: (_) => evidence.future,
    reopen: (_) async {
      events.add('reopen');
      if (reopenFails) throw StateError('HTTP échoué');
      return videoAvailable;
    },
    waitImage: (_) => photoImage.future,
    abort: (reason) => events.add('abort:$reason'),
  );
}

void main() {
  test(
    'suspend, ferme, draine, capture une fois et attend la nouvelle image',
    () async {
      final s = Scenario();
      final pending = s.flow.run();
      await s.flow.run();
      expect(s.events, ['suspend', 'close']);
      s.closing.complete();
      await Future<void>.delayed(Duration.zero);
      expect(s.events.last, 'drain');
      s.bleIdle.complete();
      await Future<void>.delayed(Duration.zero);
      expect(s.events.last, 'capture');
      expect(s.flow.photoConfirmed, isFalse);
      s.evidence.complete(true);
      await Future<void>.delayed(Duration.zero);
      expect(s.flow.stage, LiveCaptureStage.firstImage);
      s.photoImage.complete(true);
      await pending;
      expect(s.flow.stage, LiveCaptureStage.finished);
      expect(s.events, ['suspend', 'close', 'drain', 'capture', 'reopen']);
    },
  );

  test(
    'ACK seul ou preuve manquante rend le résultat incertain, sans reprise',
    () async {
      final s = Scenario()
        ..closing.complete()
        ..bleIdle.complete();
      final pending = s.flow.run();
      s.evidence.complete(false);
      await pending;
      expect(s.flow.stage, LiveCaptureStage.failed);
      expect(s.flow.photoConfirmed, isFalse);
      expect(s.events, [
        'suspend',
        'close',
        'drain',
        'capture',
        'abort:capture_sequence_error',
      ]);
    },
  );

  test('une erreur de fermeture empêche l’écriture', () async {
    final s = Scenario();
    final pending = s.flow.run();
    s.closing.completeError(StateError('fermeture'));
    await pending;
    expect(s.flow.stage, LiveCaptureStage.failed);
    expect(s.events, ['suspend', 'close', 'abort:capture_sequence_error']);
  });

  for (final reason in ['background', 'disconnected', 'manual']) {
    test('une notification tardive après $reason ne rouvre rien', () async {
      final s = Scenario()
        ..closing.complete()
        ..bleIdle.complete();
      final pending = s.flow.run();
      await Future<void>.delayed(Duration.zero);
      expect(s.events.last, 'capture');
      s.flow.cancel(reason);
      s.evidence.complete(true);
      await pending;
      expect(s.flow.stage, LiveCaptureStage.cancelled);
      expect(s.events.last, 'abort:$reason');
      expect(s.events, isNot(contains('reopen')));
    });
  }

  test(
    'un échec HTTP après le nom conserve la confirmation photographique',
    () async {
      final s = Scenario()
        ..closing.complete()
        ..bleIdle.complete()
        ..reopenFails = true;
      final pending = s.flow.run();
      s.evidence.complete(true);
      await pending;
      expect(s.flow.stage, LiveCaptureStage.failed);
      expect(s.flow.photoConfirmed, isTrue);
      expect(s.events.last, 'abort:capture_sequence_error');
    },
  );

  test('un budget épuisé termine la prise sans attendre une image', () async {
    final s = Scenario()
      ..closing.complete()
      ..bleIdle.complete()
      ..videoAvailable = false;
    final pending = s.flow.run();
    s.evidence.complete(true);
    await pending;
    expect(s.flow.stage, LiveCaptureStage.finished);
    expect(s.flow.detail, contains('Budget'));
  });
}
