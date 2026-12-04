import 'dart:async';

enum MeasurementFreshness { none, recent, stale }

MeasurementFreshness measurementFreshness(Duration? age) => age == null
    ? MeasurementFreshness.none
    : age < ContinuousMeter.freshFor
    ? MeasurementFreshness.recent
    : MeasurementFreshness.stale;

class ContinuousMeter {
  ContinuousMeter({
    required this.now,
    required this.trySend,
    required this.log,
    required this.changed,
  });

  static const intervals = [6, 8, 10, 12];
  static const limit = Duration(seconds: 60);
  static const freshFor = Duration(seconds: 2);
  final Duration Function() now;
  final bool Function() trySend;
  final void Function(String, Map<String, Object?>) log;
  final void Function() changed;

  Timer? _timer;
  Duration? _started;
  Duration? _ended;
  Duration? _lastWrite;
  Duration? _lastLive;
  Duration _next = Duration.zero;
  Duration _interval = const Duration(seconds: 8);
  bool _gap = false;
  bool _foreground = true;
  int get intervalSeconds => _interval.inSeconds;
  int writes = 0;
  int liveFrames = 0;
  bool get running => _timer != null;
  Duration get elapsed =>
      _started == null ? Duration.zero : (_ended ?? now()) - _started!;
  Duration get remaining => elapsed >= limit ? Duration.zero : limit - elapsed;

  void start(int seconds) {
    if (running || !_foreground || !intervals.contains(seconds)) return;
    _started = now();
    _ended = _lastWrite = _lastLive = null;
    _gap = false;
    writes = liveFrames = 0;
    _interval = Duration(seconds: seconds);
    _next = Duration.zero;
    _timer = Timer.periodic(const Duration(milliseconds: 250), (_) => _tick());
    log('continuous_start', {
      'interval_s': seconds,
      'limit_s': limit.inSeconds,
    });
    _tick();
  }

  bool resumeAfterCapture() {
    final started = _started;
    if (running ||
        !_foreground ||
        started == null ||
        now() - started >= limit) {
      return false;
    }
    _ended = null;
    final age = elapsed;
    if (_next <= age) {
      final missed =
          (age - _next).inMicroseconds ~/ _interval.inMicroseconds + 1;
      _next += _interval * missed;
    }
    _timer = Timer.periodic(const Duration(milliseconds: 250), (_) => _tick());
    log('continuous_capture_resumed', {
      'interval_s': _interval.inSeconds,
      'remaining_ms': remaining.inMilliseconds,
    });
    changed();
    return true;
  }

  void _tick() {
    final age = elapsed;
    if (age >= limit) {
      stop('time_limit');
      return;
    }
    if (!_gap && now() - (_lastLive ?? _started!) >= freshFor) {
      _gap = true;
      log('continuous_measurement_gap', {'elapsed_ms': age.inMilliseconds});
    }
    if (age >= _next) {
      final due = _next;
      // Skip all missed slots. Never catch up with several BLE writes.
      _next = age + _interval;
      log('continuous_scheduled', {
        'due_ms': due.inMilliseconds,
        'delay_us': (age - due).inMicroseconds,
        'missed_slots': (age - due).inMicroseconds ~/ _interval.inMicroseconds,
      });
      if (running && !trySend()) {
        log('continuous_skipped', {
          'due_ms': due.inMilliseconds,
          'reason': 'busy_or_unavailable',
        });
      }
    }
    changed();
  }

  void wrote() {
    if (!running) return;
    final time = now();
    final previous = _lastWrite;
    _lastWrite = time;
    writes++;
    log('continuous_write', {
      'count': writes,
      'experiment_elapsed_us': elapsed.inMicroseconds,
      if (previous != null) 'interval_us': (time - previous).inMicroseconds,
    });
  }

  void live() {
    if (!running) return;
    liveFrames++;
    _lastLive = now();
    if (_gap) {
      _gap = false;
      log('continuous_measurement_resumed', {
        'elapsed_ms': elapsed.inMilliseconds,
      });
    }
  }

  void linkLost() => stop('disconnected');
  void transmissionFailed() => stop('transmission_error');

  void setForeground(bool value) {
    _foreground = value;
    if (!value) stop('background');
  }

  void stop(String reason) {
    if (!running) return;
    _ended = now();
    _timer!.cancel();
    _timer = null;
    log('continuous_stop', {
      'reason': reason,
      'elapsed_ms': elapsed.inMilliseconds,
      'writes': writes,
      'live_frames': liveFrames,
      'measurement_gap': _gap,
    });
    changed();
  }
}
