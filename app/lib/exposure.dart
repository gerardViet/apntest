import 'dart:convert';

enum ExposureBias {
  minus2('-2'),
  minus15('-1.5'),
  minus1('-1'),
  minus05('-0.5'),
  zero('0'),
  plus05('0.5'),
  plus1('1'),
  plus15('1.5'),
  plus2('2');

  const ExposureBias(this.wire);
  final String wire;
  String get command => 'settings bias $wire';
}

class BiasPilot {
  ExposureBias? requested;
  bool attReceived = false;
  String? signal;
  num? notificationValue;
  num? readBack;
  num? lastReceived;

  void begin(ExposureBias value) {
    requested = value;
    attReceived = false;
    signal = null;
    notificationValue = null;
    readBack = null;
  }

  void receive(Object? json, {required bool settingsSync}) {
    if (json is! Map || json['settings'] is! Map) return;
    final value = (json['settings'] as Map)['bias'];
    if (value is! num || !value.isFinite) return;
    lastReceived = value;
    if (settingsSync) {
      readBack = value;
    } else {
      notificationValue = value;
    }
  }
}

class LiveReading {
  const LiveReading({
    required this.speed,
    required this.iso,
    required this.exp,
    required this.program,
    required this.orientation,
  });

  final Object? speed;
  final Object? iso;
  final Object? exp;
  final Object? program;
  final Object? orientation;

  double? get exposure {
    final number = double.tryParse(exp?.toString() ?? '');
    return number != null && number.isFinite ? number : null;
  }

  static LiveReading? decode(Object? json) {
    if (json is! Map || json['live'] is! Map) return null;
    final values = json['live'] as Map;
    Object? scalar(String key) {
      final value = values[key];
      return value is String || value is num ? value : null;
    }

    final reading = LiveReading(
      speed: scalar('speed'),
      iso: scalar('iso'),
      exp: scalar('exp'),
      program: scalar('program'),
      orientation: scalar('orientation'),
    );
    return [
          reading.speed,
          reading.iso,
          reading.exp,
          reading.program,
          reading.orientation,
        ].any((value) => value != null)
        ? reading
        : null;
  }
}

class LiveMeter {
  LiveReading? initial;
  LiveReading? latest;
  DateTime? latestAt;
  Duration? latestElapsed;
  int count = 0;

  void receiveSnapshot(List<int> bytes) {
    final nul = bytes.indexOf(0);
    if (nul < 1) return;
    try {
      initial = LiveReading.decode(
        jsonDecode(utf8.decode(bytes.sublist(0, nul))),
      );
    } on FormatException {
      // An initial GATT read can contain a partial or residual value.
    }
  }

  void receiveNotification(Object? json, DateTime at, Duration elapsed) {
    final reading = LiveReading.decode(json);
    if (reading == null) return;
    latest = reading;
    latestAt = at;
    latestElapsed = elapsed;
    count++;
  }
}
