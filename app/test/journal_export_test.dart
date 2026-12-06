import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rangefinderlab/journal_export.dart';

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
      'app': 'RangeFinderLab',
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
