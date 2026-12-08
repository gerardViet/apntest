import 'dart:convert';
import 'dart:io';

import 'app_identity.dart';

class JournalExport {
  const JournalExport({
    required this.path,
    required this.events,
    required this.bytes,
  });

  final String path;
  final int events;
  final int bytes;
}

String encodeJournal(Iterable<Map<String, Object?>> events) =>
    events.map((event) => '${jsonEncode(event)}\n').join();

// Keep free text, absolute timestamps and raw or decoded payloads local.
Map<String, Object?> journalSummary(Map<String, Object?> event) => {
  'app': appDisplayName,
  for (final field in ['elapsed_us', 'length'])
    if (event[field] is int) field: event[field],
  for (final field in [
    'event',
    'direction',
    'characteristic_uuid',
    'observation_phase',
  ])
    if (event[field] case final String value) field: value,
};

Future<JournalExport> exportJournal(
  Directory directory,
  List<Map<String, Object?>> events, {
  bool research = false,
}) async {
  final content = encodeJournal(events);
  final bytes = utf8.encode(content);
  final eventCount = events.length;
  final staging = await directory.createTemp('.pixii-export-');
  try {
    final pending = File('${staging.path}/journal');
    await pending.writeAsBytes(bytes, flush: true);
    if (await pending.length() != bytes.length) {
      throw const FileSystemException('Taille du journal exporté incorrecte');
    }
    var writtenEvents = 0;
    final expected = const LineSplitter().convert(content);
    await for (final line
        in pending
            .openRead()
            .transform(utf8.decoder)
            .transform(const LineSplitter())) {
      if (writtenEvents >= eventCount || line != expected[writtenEvents]) {
        throw const FileSystemException('Contenu du journal exporté incorrect');
      }
      writtenEvents++;
    }
    if (writtenEvents != eventCount) {
      throw const FileSystemException('Nombre d’événements exportés incorrect');
    }
    // The unique staging directory also distinguishes simultaneous exports
    // that happen to use the same timestamp.
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final token = staging.uri.pathSegments
        .where((part) => part.isNotEmpty)
        .last
        .substring('.pixii-export-'.length);
    final prefix = research ? 'apntest-capture-research' : 'pixii-ble';
    final path = '${directory.path}/$prefix-$stamp-$token.jsonl';
    if (await File(path).exists()) {
      throw FileSystemException('Le chemin d’export existe déjà', path);
    }
    await pending.rename(path);
    return JournalExport(path: path, events: eventCount, bytes: bytes.length);
  } finally {
    // The staging directory contains only this operation's temporary file.
    await staging.delete(recursive: true);
  }
}
