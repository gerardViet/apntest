import 'dart:collection';
import 'dart:math';

/// Bounded, opt-in research trace. Callers supply only structured diagnostics.
class CaptureDiagnostics {
  CaptureDiagnostics(this.now, {required this.enabled});

  static const capacity = 4096;
  final int Function() now;
  final bool enabled;
  final _events = Queue<Map<String, Object?>>();
  final _photos = <String, int>{};
  late final _session = List.generate(
    16,
    (_) => _random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
  late final _random = Random.secure();
  int _nextAttempt = 0;
  int _dropped = 0;

  String? newAttempt() => enabled ? '$_session-${++_nextAttempt}' : null;

  int? photoAlias(String? name) {
    if (!enabled || name == null) return null;
    final existing = _photos[name];
    if (existing != null) return existing;
    if (_photos.length >= capacity) return null;
    return _photos.putIfAbsent(name, () => _photos.length + 1);
  }

  void record(
    String event,
    String? attempt, {
    int? transaction,
    Map<String, Object?> fields = const {},
  }) {
    if (!enabled) return;
    if (_events.length == capacity) {
      _events.removeFirst();
      _dropped++;
    }
    _events.add({
      'elapsed_us': now(),
      'event': event,
      'session': _session,
      if (attempt != null) 'attempt': attempt,
      if (transaction != null) 'transaction': transaction,
      ...fields,
    });
  }

  List<Map<String, Object?>> snapshot() => [
    if (_dropped > 0) {'event': 'events_evicted', 'count': _dropped},
    ..._events,
  ];
}
