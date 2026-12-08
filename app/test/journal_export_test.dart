import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:apntest/journal_export.dart';

void main() {
  test('shareable summary drops raw payloads and private metadata', () {
    final summary = journalSummary({
      'event': 'notification',
      'elapsed_us': 12,
      'length': 4,
      'timestamp': '2000-01-01T00:00:00Z',
      'remote_id': 'synthetic-device',
      'json': {'ip_address': '10.231.0.5'},
      'hex': '74657374',
      'ascii': 'test',
      'message': 'camera.example',
      'error': '/private/example',
      'transaction': 'capture',
    });
    expect(summary, {
      'app': 'APNTest',
      'event': 'notification',
      'elapsed_us': 12,
      'length': 4,
    });
  });

  late Directory directory;
  setUp(() => directory = Directory.systemTemp.createTempSync('pixii-export-'));
  tearDown(() => directory.deleteSync(recursive: true));

  test(
    'deux exports conservent les fichiers et intègrent tous les événements',
    () async {
      final events = <Map<String, Object?>>[
        {
          'message': 'réglages\nISO',
          'raw': [0, 42, 255],
        },
        {
          'message': 'fin',
          'json': {'iso': 320},
        },
      ];
      final first = await exportJournal(directory, events);
      events.add({'message': 'événement suivant'});
      final second = await exportJournal(directory, events);
      expect(first.path, isNot(second.path));
      final initial = await File(first.path).readAsLines();
      expect(initial.map(jsonDecode), events.take(2));
      final latest = await File(second.path).readAsString();
      expect(latest, encodeJournal(events));
      expect(second.events, 3);
      expect(first.events, 2);
      expect(second.bytes, utf8.encode(latest).length);
      expect(await File(second.path).length(), second.bytes);
      expect(directory.listSync(), hasLength(2));
    },
  );

  test(
    'research export has its own filename and preserves correlation',
    () async {
      final rows = <Map<String, Object?>>[
        {'event': 'touch_down', 'attempt': 'session-1', 'elapsed_us': 12},
      ];
      final research = await exportJournal(directory, rows, research: true);
      final public = await exportJournal(
        directory,
        rows.map(journalSummary).toList(),
      );
      expect(research.path, contains('/apntest-capture-research-'));
      expect(public.path, contains('/pixii-ble-'));
      expect(await File(research.path).readAsString(), contains('session-1'));
      expect(
        await File(public.path).readAsString(),
        isNot(contains('session-1')),
      );
    },
  );

  test(
    'signale une écriture impossible et conserve l’export précédent',
    () async {
      final previous = await exportJournal(directory, [
        {'event': 'ancien'},
      ]);
      final notDirectory = File('${directory.path}/fichier')
        ..writeAsStringSync('x');
      await expectLater(
        exportJournal(Directory(notDirectory.path), [
          {'event': 'nouveau'},
        ]),
        throwsA(isA<FileSystemException>()),
      );
      expect(await File(previous.path).readAsLines(), ['{"event":"ancien"}']);
      expect(
        directory.listSync().where((entry) => entry.path.endsWith('.jsonl')),
        hasLength(1),
      );
    },
  );
}
