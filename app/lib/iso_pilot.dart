enum IsoValue {
  iso100(100),
  iso200(200),
  iso320(320),
  iso400(400),
  iso640(640),
  iso800(800);

  const IsoValue(this.number);
  final int number;
  String get command => 'settings iso $number';
}

class IsoPilot {
  int? requested;
  bool attReceived = false;
  String? signal;
  int? lastReceived;
  String? lastSource;
  int? readBack;

  void begin(IsoValue value) {
    requested = value.number;
    attReceived = false;
    signal = null;
    readBack = null;
  }

  int? receive(Object? json, {required bool settingsSync}) {
    if (json is! Map) return null;
    for (final source in ['settings', 'live']) {
      final object = json[source];
      if (object is! Map) continue;
      final iso = object['iso'];
      final value = switch (iso) {
        int n => n,
        String s => int.tryParse(s),
        _ => null,
      };
      if (value == null || value <= 0) continue;
      lastReceived = value;
      lastSource = source;
      if (source == 'settings' && settingsSync) {
        readBack = value;
        return value;
      }
      return null;
    }
    return null;
  }
}
