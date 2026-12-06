import 'package:flutter_test/flutter_test.dart';
import 'package:rangefinderlab/shot.dart';

const name = 'P1234567.DNG';

void main() {
  testWidgets(
    'une seule prise en attente, expiration puis réception corrélée',
    (tester) async {
      final events = <String>[];
      final shot = Shot(events.add);
      expect(shot.receive(name, DateTime.utc(2026), Duration.zero), isFalse);
      expect(shot.begin(Duration.zero, const Duration(seconds: 30)), isTrue);
      expect(shot.begin(Duration.zero, const Duration(seconds: 30)), isFalse);
      shot.ack = true;
      expect(shot.waiting, isTrue);
      await tester.pump(const Duration(seconds: 30));
      expect(events.last, 'capture_timeout');
      expect(
        shot.receive(name, DateTime.utc(2026), const Duration(seconds: 31)),
        isFalse,
      );
      shot.begin(const Duration(seconds: 32), const Duration(seconds: 30));
      expect(
        shot.receive(name, DateTime.utc(2026), const Duration(seconds: 34)),
        isTrue,
      );
      expect(shot.delay, const Duration(seconds: 2));
    },
  );
}
