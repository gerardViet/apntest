import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

import 'mjpeg_parser.dart';
import 'pixii_http.dart';

enum LiveMode {
  normal('Normal'),
  peaking('Focus peaking'),
  zoom('Loupe ×3');

  const LiveMode(this.label);
  final String label;
}

Uri liveViewUrl(String ip, LiveMode mode, {int? port}) => pixiiUrl(
  ip,
  ['api', 'v1', 'live', ''],
  port: port,
  query: {'stream': 'pixii.mjpeg', 'peaking': '${mode.index}'},
);

typedef LiveFrame = ({ui.Image image, int width, int height});

Future<LiveFrame> decodeLiveFrame(Uint8List bytes) async {
  if (bytes.length < 4 ||
      bytes[0] != 255 ||
      bytes[1] != 216 ||
      bytes[bytes.length - 2] != 255 ||
      bytes.last != 217) {
    throw const FormatException('Marqueurs JPEG absents ou image incomplète');
  }
  final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
  try {
    final descriptor = await ui.ImageDescriptor.encoded(buffer);
    try {
      final width = descriptor.width;
      final height = descriptor.height;
      if (width <= 0 || height <= 0 || width * height > 24000000) {
        throw const FormatException('Dimensions JPEG hors limite');
      }
      final codec = await descriptor.instantiateCodec(
        targetWidth: width > 1600 ? 1600 : null,
      );
      try {
        final frame = await codec.getNextFrame();
        return (image: frame.image, width: width, height: height);
      } finally {
        codec.dispose();
      }
    } finally {
      descriptor.dispose();
    }
  } finally {
    buffer.dispose();
  }
}

class LiveView extends ChangeNotifier {
  LiveView({
    required this.log,
    required this.allowed,
    this.limit = const Duration(seconds: 60),
    this.port,
    this.decode = decodeLiveFrame,
  });

  final void Function(String event, Map<String, Object?> fields) log;
  final bool Function() allowed;
  final Duration limit;
  final int? port;
  final Future<LiveFrame> Function(Uint8List) decode;
  final _session = Stopwatch();
  HttpClient? _client;
  Future<void>? _task;
  Future<void>? _decoding;
  Timer? _ticker;
  Timer? _deadline;
  bool _disposed = false;
  bool _switching = false;
  int _intent = 0;
  String? _reason;
  bool _firstImage = true;
  LiveMode mode = LiveMode.normal;
  LiveMode? fluxMode;
  bool httpConnected = false;
  String status = 'Arrêté';
  String? lastError;
  int received = 0;
  int displayed = 0;
  int decoded = 0;
  int errors = 0;
  int bytes = 0;
  int dropped = 0;
  int serial = 0;
  int _lastDisplayed = -1;
  LiveFrame? frame;
  Duration? _lastImage;
  Duration _budget = Duration.zero;
  Duration get elapsed => _session.elapsed;
  Duration get remaining =>
      _budget > elapsed ? _budget - elapsed : Duration.zero;
  final _flux = Stopwatch();
  List<int> _baseline = List.filled(6, 0);
  final _modeTotals = <LiveMode, List<int>>{};
  List<int> get _counters => [
    received,
    decoded,
    displayed,
    dropped,
    bytes,
    errors,
  ];
  List<int> get _fluxTotals => [
    for (var i = 0; i < 6; i++) _counters[i] - _baseline[i],
    _flux.elapsedMicroseconds,
  ];

  Map<String, Object> _summary(List<int> values) => {
    'received': values[0],
    'decoded': values[1],
    'displayed': values[2],
    'dropped': values[3],
    'bytes': values[4],
    'errors': values[5],
    'duration_ms': values[6] ~/ 1000,
    'fps': values[6] == 0 ? 0.0 : values[0] * 1000000 / values[6],
    'kib_s': values[6] == 0 ? 0.0 : values[4] * 1000000 / values[6] / 1024,
  };

  Map<String, Object> get fluxStats => _summary(_fluxTotals);
  Map<String, Object> get modeStats => statsForMode(mode);
  Map<String, Object> statsForMode(LiveMode selected) {
    final prior = _modeTotals[selected] ?? List.filled(7, 0);
    final current = _client == null || selected != mode
        ? List.filled(7, 0)
        : _fluxTotals;
    return _summary([for (var i = 0; i < 7; i++) prior[i] + current[i]]);
  }

  Duration? get imageAge => _lastImage == null ? null : elapsed - _lastImage!;
  bool get busy => _client != null || _switching;
  bool get switching => _switching;
  bool get streaming => _client != null && _reason == null;
  double get fps => elapsed.inMicroseconds == 0
      ? 0
      : received * 1000000 / elapsed.inMicroseconds;
  double get kibPerSecond => elapsed.inMicroseconds == 0
      ? 0
      : bytes * 1000000 / elapsed.inMicroseconds / 1024;

  Map<String, Object?> get stats => {
    'mode': mode.index,
    'received': received,
    'displayed': displayed,
    'decoded': decoded,
    'dropped': dropped,
    'bytes': bytes,
    'errors': errors,
    'fps': fps,
    'kib_s': kibPerSecond,
    'duration_ms': elapsed.inMilliseconds,
    'image_age_ms': imageAge?.inMilliseconds,
    'width': frame?.width,
    'height': frame?.height,
    'flux': fluxStats,
    'mode_total': modeStats,
  };

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  void markDisplayed(int stamp) {
    if (_disposed ||
        !streaming ||
        frame == null ||
        stamp != serial ||
        stamp == _lastDisplayed) {
      return;
    }
    _lastDisplayed = stamp;
    displayed++;
  }

  void start(String ip) {
    if (_disposed || busy || !allowed()) return;
    _session
      ..reset()
      ..start();
    _budget = limit;
    _modeTotals.clear();
    received = displayed = decoded = errors = bytes = dropped = 0;
    _lastImage = null;
    frame?.image.dispose();
    frame = null;
    _open(ip);
  }

  Future<void> selectMode(LiveMode next, String? ip) async {
    if (_disposed || _switching || next == mode || (busy && !streaming)) return;
    if (!streaming || ip == null) {
      mode = next;
      _changed();
      return;
    }
    final token = ++_intent;
    _switching = true;
    _changed();
    await _close('mode_change');
    _switching = false;
    if (!_disposed &&
        token == _intent &&
        allowed() &&
        remaining > Duration.zero) {
      mode = next;
      frame?.image.dispose();
      frame = null;
      _lastImage = null;
      log('live_view_mode', {'mode': next.index});
      _open(ip);
    } else {
      _session.stop();
      _changed();
    }
  }

  bool resume(String ip, LiveMode previousMode, Duration budget) {
    if (_disposed || busy || !allowed() || budget <= Duration.zero) {
      return false;
    }
    mode = previousMode;
    _budget = elapsed + budget;
    _session.start();
    frame?.image.dispose();
    frame = null;
    _lastImage = null;
    _open(ip);
    return true;
  }

  int _streamGeneration = 0;
  int get streamGeneration => _streamGeneration;

  void _open(String ip) {
    _streamGeneration++;
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 8)
      ..autoUncompress = false
      ..findProxy = (_) => 'DIRECT';
    fluxMode = mode;
    _baseline = _counters;
    _flux
      ..reset()
      ..start();
    _client = client;
    _reason = null;
    _firstImage = true;
    httpConnected = false;
    lastError = null;
    status = 'Connexion HTTP…';
    _task = _run(client, ip);
    _deadline = Timer(remaining, () => unawaited(stop('time_limit')));
    var ticks = 0;
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (++ticks % 5 == 0) log('live_view_stats', stats);
      _changed();
    });
    log('live_view_start', {
      'mode': mode.index,
      'ip': ip,
      'remaining_ms': remaining.inMilliseconds,
    });
    _changed();
  }

  Future<void> _run(HttpClient client, String ip) async {
    try {
      final request = await client
          .getUrl(liveViewUrl(ip, mode, port: port))
          .timeout(const Duration(seconds: 10));
      request.followRedirects = false;
      request.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
      final response = await request.close().timeout(
        const Duration(seconds: 15),
      );
      if (_reason != null) return;
      if (response.statusCode != 200) {
        throw HttpException('HTTP ${response.statusCode}');
      }
      final parser = MjpegParser(
        mjpegBoundary(response.headers.value(HttpHeaders.contentTypeHeader)),
      );
      httpConnected = true;
      status = 'HTTP connecté · attente d’images';
      log('live_view_http_connected', {
        'mode': mode.index,
        'content_type': response.headers.value(HttpHeaders.contentTypeHeader),
      });
      _changed();
      await for (final chunk in response) {
        if (_reason != null) break;
        bytes += chunk.length;
        parser.add(chunk, (jpeg) => _onFrame(client, jpeg));
      }
      if (_reason == null) {
        parser.finish();
        _reason = 'end_of_stream';
      }
    } catch (error) {
      if (_reason == null) {
        errors++;
        _reason = 'fatal_error';
        lastError = '$error';
        log('live_view_error', {'error': '$error', ...stats});
      }
    } finally {
      client.close(force: true);
      await _decoding;
      _deadline?.cancel();
      _ticker?.cancel();
      if (!_switching) _session.stop();
      httpConnected = false;
      final reason = _reason ?? 'closed';
      status = 'Flux fermé · $reason';
      _flux.stop();
      final totals = _fluxTotals;
      final prior = _modeTotals[mode] ?? List.filled(7, 0);
      _modeTotals[mode] = [for (var i = 0; i < 7; i++) prior[i] + totals[i]];
      _client = null;
      _task = null;
      log('live_view_stop', {'reason': reason, ...stats});
      _changed();
    }
  }

  void _onFrame(HttpClient client, Uint8List jpeg) {
    received++;
    if (_decoding != null) {
      dropped++;
      return;
    }
    _decoding = _decode(client, jpeg).whenComplete(() => _decoding = null);
  }

  Future<void> _decode(HttpClient client, Uint8List jpeg) async {
    try {
      final next = await decode(jpeg);
      if (_disposed ||
          _client != client ||
          _reason != null && _reason != 'end_of_stream') {
        next.image.dispose();
        return;
      }
      frame?.image.dispose();
      frame = next;
      decoded++;
      serial++;
      _lastImage = elapsed;
      status = 'Images reçues';
      if (_firstImage) {
        _firstImage = false;
        log('live_view_first_image', stats);
      }
      _changed();
    } catch (error) {
      if (!_disposed && (_reason == null || _reason == 'end_of_stream')) {
        errors++;
        lastError = '$error';
        log('live_view_decode_error', {'error': '$error', ...stats});
        _changed();
      }
    }
  }

  Future<void> _close(String reason) async {
    final task = _task;
    if (task == null) return;
    _reason ??= reason;
    status = 'Fermeture du flux…';
    _client?.close(force: true);
    _changed();
    await task;
  }

  Future<void> stop(String reason) async {
    _intent++;
    await _close(reason);
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(stop('disposed'));
    frame?.image.dispose();
    frame = null;
    super.dispose();
  }
}
