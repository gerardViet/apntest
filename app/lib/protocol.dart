import 'dart:convert';
import 'dart:math';

import 'shot.dart';

enum ProbeCommand {
  ping('Ping', 'ping'),
  status('Status', 'status'),
  sysconfig('Sysconfig', 'sysconfig'),
  settingsSync('Settings sync', 'settings sync'),
  appstateActive('Appstate active', 'appstate active'),
  appstateBackground('Appstate background', 'appstate background'),
  settingsProfiles('Settings profiles', 'settings profiles'),
  fasthist('Activer le posemètre', 'fasthist'),
  capture('Déclencher', 'capture');

  const ProbeCommand(this.label, this.wire);
  final String label;
  final String wire;

  bool get expectsJson =>
      this != appstateActive &&
      this != appstateBackground &&
      this != fasthist &&
      this != capture;

  bool matchesJson(Object? value) {
    if (value is! Map) return false;
    final settings = value['settings'];
    return switch (this) {
      ping => value.containsKey('pong'),
      status => value.containsKey('status'),
      sysconfig => value.containsKey('sysconfig'),
      settingsSync => settings is Map && settings.containsKey('iso'),
      settingsProfiles => settings is Map && settings['profiles'] is List,
      _ => false,
    };
  }
}

List<List<int>> commandFragments(String command) {
  if (command.isEmpty || command.contains('\x00')) {
    throw ArgumentError('Commande vide ou NUL incorporé');
  }
  final bytes = [...ascii.encode(command), 0];
  return [
    for (var offset = 0; offset < bytes.length; offset += 20)
      bytes.sublist(offset, min(offset + 20, bytes.length)),
  ];
}

String hexBytes(List<int> bytes) =>
    bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join(' ');

String? printableAscii(List<int> bytes) {
  if (bytes.isEmpty ||
      bytes.any((b) => b > 126 || (b < 32 && ![0, 9, 10, 13].contains(b)))) {
    return null;
  }
  return ascii.decode(bytes).replaceAll('\x00', r'\0');
}

Map<String, Object?> decodeBce6(List<int> bytes) {
  final nul = bytes.indexOf(0);
  final token = ascii.decode(
    nul < 0 ? bytes : bytes.sublist(0, nul),
    allowInvalid: true,
  );
  final kind = switch (token) {
    'ACK' => 'ACK',
    'WAIT' => 'WAIT',
    _ when bytes.length == 12 && isPhotoName(token) => 'photo',
    _ => 'unknown',
  };
  return {
    'kind': kind,
    'text': token,
    if (nul >= 0 && nul + 1 < bytes.length)
      'residual_hex': hexBytes(bytes.sublist(nul + 1)),
  };
}

class Bce8Assembler {
  Bce8Assembler({this.maxBytes = 65536});

  final int maxBytes;
  final _buffer = <int>[];
  bool _discarding = false;

  bool get pending => _buffer.isNotEmpty || _discarding;
  int get bufferedBytes => _buffer.length;

  void reset() {
    _buffer.clear();
    _discarding = false;
  }

  void discardPartial() {
    _buffer.clear();
    _discarding = true;
  }

  Iterable<Map<String, Object?>> add(List<int> bytes) sync* {
    for (final byte in bytes) {
      if (byte == 0) {
        if (_discarding) {
          reset();
          yield {'status': 'resynchronized'};
          continue;
        }
        try {
          yield {
            'status': 'decoded',
            'value': jsonDecode(utf8.decode(_buffer)),
            'payload_bytes': _buffer.length,
          };
        } on FormatException catch (error) {
          yield {'status': 'invalid', 'error': error.message};
        }
        reset();
      } else if (!_discarding) {
        if (_buffer.length == maxBytes) {
          discardPartial();
          yield {'status': 'too_large', 'limit': maxBytes};
        } else {
          _buffer.add(byte);
        }
      }
    }
  }
}
