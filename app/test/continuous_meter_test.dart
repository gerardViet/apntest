import 'package:flutter_test/flutter_test.dart';
import 'package:rangefinderlab/continuous_meter.dart';

void main() {
  testWidgets(
    'envoie immédiatement puis périodiquement et ignore un créneau occupé',
    (tester) async {
      final clock = tester.binding.clock;
      final start = clock.now();
      late final ContinuousMeter meter;
      final sent = <int>[];
      final events = <String>[];
      var busy = false;
      meter = ContinuousMeter(
        now: () => clock.now().difference(start),
        trySend: () {
          if (busy) return false;
          sent.add(clock.now().difference(start).inSeconds);
          meter.wrote();
          return true;
        },
        log: (event, _) => events.add(event),
        changed: () {},
      );
      meter.start(8);
      expect(sent, [0]);
      await tester.pump(const Duration(seconds: 8));
      expect(sent, [0, 8]);
      busy = true;
      await tester.pump(const Duration(seconds: 8));
      expect(events, contains('continuous_skipped'));
      busy = false;
      await tester.pump(const Duration(seconds: 8));
      expect(sent, [0, 8, 24]);
      expect(meter.writes, 3);
      meter.stop('manual');
      await tester.pump(const Duration(seconds: 60));
      expect(sent, [0, 8, 24]);
    },
  );

  testWidgets('arrête à 60 s sans écrire au dernier créneau', (tester) async {
    final clock = tester.binding.clock;
    final start = clock.now();
    final sent = <int>[];
    final reasons = <Object?>[];
    final meter = ContinuousMeter(
      now: () => clock.now().difference(start),
      trySend: () {
        sent.add(clock.now().difference(start).inSeconds);
        return true;
      },
      log: (event, fields) {
        if (event == 'continuous_stop') reasons.add(fields['reason']);
      },
      changed: () {},
    );
    meter.start(12);
    await tester.pump(const Duration(seconds: 60));
    expect(sent, [0, 12, 24, 36, 48]);
    expect(reasons, ['time_limit']);
    expect(meter.running, isFalse);
    expect(meter.remaining, Duration.zero);
  });

  testWidgets(
    'déconnexion, erreur et arrière-plan arrêtent sans reprise automatique',
    (tester) async {
      final clock = tester.binding.clock;
      final start = clock.now();
      var writes = 0;
      final reasons = <Object?>[];
      final meter = ContinuousMeter(
        now: () => clock.now().difference(start),
        trySend: () {
          writes++;
          return true;
        },
        log: (event, fields) {
          if (event == 'continuous_stop') reasons.add(fields['reason']);
        },
        changed: () {},
      );
      meter.start(6);
      meter.linkLost();
      await tester.pump(const Duration(seconds: 8));
      meter.start(6);
      meter.transmissionFailed();
      await tester.pump(const Duration(seconds: 8));
      meter.start(6);
      meter.setForeground(false);
      meter.start(6);
      await tester.pump(const Duration(seconds: 8));
      meter.setForeground(true);
      await tester.pump(const Duration(seconds: 8));
      expect(writes, 3);
      expect(reasons, ['disconnected', 'transmission_error', 'background']);
    },
  );

  testWidgets(
    'compte seulement les mesures de l’expérience et repère les lacunes',
    (tester) async {
      final clock = tester.binding.clock;
      final start = clock.now();
      final events = <String>[];
      final meter = ContinuousMeter(
        now: () => clock.now().difference(start),
        trySend: () => true,
        log: (event, _) => events.add(event),
        changed: () {},
      );
      meter.live();
      meter.start(8);
      expect(meter.liveFrames, 0);
      await tester.pump(const Duration(seconds: 2));
      expect(events, contains('continuous_measurement_gap'));
      meter.live();
      expect(events, contains('continuous_measurement_resumed'));
      meter.stop('disposed');
      meter.live();
      expect(meter.liveFrames, 1);
      expect(measurementFreshness(null), MeasurementFreshness.none);
      expect(
        measurementFreshness(const Duration(milliseconds: 1999)),
        MeasurementFreshness.recent,
      );
      expect(
        measurementFreshness(const Duration(seconds: 2)),
        MeasurementFreshness.stale,
      );
    },
  );

  testWidgets(
    'la pause photo conserve le délai et saute les échéances passées',
    (tester) async {
      final clock = tester.binding.clock;
      final start = clock.now();
      final sent = <int>[];
      final meter = ContinuousMeter(
        now: () => clock.now().difference(start),
        trySend: () {
          sent.add(clock.now().difference(start).inSeconds);
          return true;
        },
        log: (_, _) {},
        changed: () {},
      );
      meter.start(8);
      await tester.pump(const Duration(seconds: 8));
      meter.stop('capture_pause');
      await tester.pump(const Duration(seconds: 20));
      expect(meter.resumeAfterCapture(), isTrue);
      expect(sent, [0, 8]);
      expect(meter.remaining.inSeconds, 32);
      await tester.pump(const Duration(seconds: 32));
      expect(sent, [0, 8, 32, 40, 48, 56]);
      expect(meter.running, isFalse);
      expect(meter.resumeAfterCapture(), isFalse);
    },
  );
}
