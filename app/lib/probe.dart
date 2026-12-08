import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:path_provider/path_provider.dart';

import 'capture_diagnostics.dart';
import 'continuous_meter.dart';
import 'exposure.dart';
import 'iso_pilot.dart';
import 'live_capture.dart';
import 'live_view.dart';
import 'journal_export.dart';
import 'pixii_address.dart';
import 'protocol.dart';
import 'shot.dart';

Guid pixiiUuid(int suffix) =>
    Guid('90f3bce$suffix-ca35-4683-ba86-92e822b2cb42');

typedef _CommandRequest = ({
  ProbeCommand? command,
  IsoValue? iso,
  ExposureBias? bias,
});

class Probe extends ChangeNotifier {
  Probe({
    bool diagnosticsEnabled = const bool.fromEnvironment(
      'APNTEST_CAPTURE_DIAGNOSTICS',
    ),
  }) : _diagnosticsEnabled = diagnosticsEnabled;

  final bool _diagnosticsEnabled;
  static const linkTimeout = Duration(seconds: 20);
  static const connectDeadline = Duration(seconds: 25);
  static const scanStopTimeout = Duration(seconds: 5);
  static const frameDeadline = Duration(seconds: 30);
  static const responseDeadline = Duration(seconds: 10);
  static const lateObservation = Duration(seconds: 20);
  static const quietWindow = Duration(milliseconds: 750);

  final _clock = Stopwatch()..start();
  late final captureDiagnostics = CaptureDiagnostics(
    () => _clock.elapsedMicroseconds,
    enabled: _diagnosticsEnabled,
  );
  String? _liveAttempt;
  String? _shotAttempt;
  int? _shotTransaction;
  int? _bce5At;
  final _log = <Map<String, Object?>>[];
  final _assembler = Bce8Assembler();
  final _values = <int, BluetoothCharacteristic>{};
  final _subscriptions = <StreamSubscription<dynamic>>[];
  final _queue = <_CommandRequest>[];
  BluetoothDevice? _device;
  Timer? _frameTimer;
  bool _working = false;
  bool _ready = false;
  bool _disposed = false;
  int _generation = 0;
  int _lastTrafficUs = 0;
  int _transactionNumber = 0;
  int? _transaction;
  ProbeCommand? _activeCommand;
  bool _isoWriteActive = false;
  IsoPilot iso = IsoPilot();
  BiasPilot bias = BiasPilot();
  LiveMeter meter = LiveMeter();
  int notifications = 0;
  int fasthistWrites = 0;
  late final continuous = ContinuousMeter(
    now: () => _clock.elapsed,
    trySend: _sendContinuous,
    log: (event, fields) => _record(event, 'local', null, fields: fields),
    changed: _changed,
  );

  late Shot shot = _newShot();
  Shot _newShot() => Shot(
    (event) => trace(
      event,
      shot.state,
      fields: {
        'photo_name': shot.name,
        'received_at': shot.receivedAt?.toUtc().toIso8601String(),
        'delay_us': shot.delay?.inMicroseconds,
      },
    ),
  );

  Duration photoTimeout = const Duration(seconds: 30);
  bool _liveWasBusy = false;
  bool _foreground = true;
  bool _dngActive = false;
  bool get canDownloadDng => !_dngActive && !live.busy && !liveCapture.busy;
  bool beginDng() {
    if (!canDownloadDng) return false;
    _dngActive = true;
    _changed();
    return true;
  }

  void endDng() {
    _dngActive = false;
    _changed();
  }

  Duration _pausedAt = Duration.zero;
  Duration _videoBudget = Duration.zero;
  Duration _shotBudget = const Duration(seconds: 30);
  LiveMode _previousMode = LiveMode.normal;
  bool _resumeMeter = false;
  String? lastLivePhoto;

  late final LiveCapture liveCapture = LiveCapture(
    now: () => _clock.elapsed,
    log: (event, fields) {
      if (fields['stage'] == 'confirmed') lastLivePhoto = shot.name;
      if (_liveAttempt != null) {
        captureDiagnostics.record(
          event,
          _liveAttempt,
          transaction: _shotAttempt == _liveAttempt ? _shotTransaction : null,
          fields: {
            if (event == 'live_capture_state') ...{
              'stage': fields['stage'],
              'issued': fields['issued'],
              'photo_confirmed': fields['photo_confirmed'],
              if (fields['diagnostic_reason'] != null)
                'reason': fields['diagnostic_reason'],
              if (fields['stage'] == 'draining' || fields['stage'] == 'failed')
                ..._captureSnapshot(),
            },
            if (event == 'live_capture_interruption')
              'duration_us': fields['duration_us'],
          },
        );
        if (!liveCapture.busy) _liveAttempt = null;
      }
      _record(event, 'local', null, fields: fields);
    },
    suspendMeter: () => continuous.stop('capture_pause'),
    closeVideo: () {
      final attempt = _liveAttempt;
      final closing = live.stop('capture_pause');
      if (attempt != null) {
        unawaited(
          closing.then<void>(
            (_) => captureDiagnostics.record('http_close_completed', attempt),
            onError: (Object _, StackTrace _) =>
                captureDiagnostics.record('http_close_failed', attempt),
          ),
        );
      }
      return closing.timeout(const Duration(seconds: 5));
    },
    waitIdle: (valid) async {
      final idle = await _awaitCapture(
        valid,
        () => canStartContinuous,
        limit: const Duration(seconds: 35),
      );
      if (!idle && valid()) throw TimeoutException('File BLE non libérée');
      if (idle && _liveAttempt != null) {
        captureDiagnostics.record(
          'ble_queue_idle',
          _liveAttempt,
          fields: _captureSnapshot(),
        );
      }
    },
    take: () {
      if (!_foreground ||
          !canStartContinuous ||
          live.busy ||
          continuous.running) {
        if (_liveAttempt != null) {
          captureDiagnostics.record(
            'capture_gate_rejected',
            _liveAttempt,
            fields: {
              ..._captureSnapshot(),
              'live_busy': live.busy,
              'continuous_running': continuous.running,
              'ble_idle': canStartContinuous,
            },
          );
        }
        return false;
      }
      _sendCapture(_shotBudget, attempt: _liveAttempt);
      return _activeCommand == ProbeCommand.capture;
    },
    confirm: (valid) => _awaitCapture(
      valid,
      () =>
          shot.name != null &&
          shot.att &&
          shot.ack &&
          _activeCommand != ProbeCommand.capture,
      limit: _shotBudget,
      failed: () => !shot.waiting && shot.name == null,
    ),
    reopen: (valid) async {
      final budget = _videoBudget - (_clock.elapsed - _pausedAt);
      if (budget <= Duration.zero) return false;
      final address = ip;
      if (address == null || !live.resume(address, _previousMode, budget)) {
        throw StateError('Réouverture HTTP indisponible');
      }
      final opened = await _awaitCapture(
        valid,
        () => live.httpConnected,
        limit: budget,
        failed: () => !live.streaming,
      );
      if (!valid()) return false;
      if (!opened) throw StateError('Réouverture HTTP échouée');
      if (_resumeMeter && _foreground) continuous.resumeAfterCapture();
      return true;
    },
    waitImage: (valid) => _awaitCapture(
      valid,
      () => live.frame != null,
      limit: live.remaining,
      failed: () => !live.streaming,
    ),
    abort: (reason) {
      shot.stop('Séquence interrompue · résultat incertain', 'capture_aborted');
      continuous.stop(reason);
      unawaited(live.stop(reason));
    },
  );

  Future<bool> _awaitCapture(
    bool Function() valid,
    bool Function() condition, {
    required Duration limit,
    bool Function()? failed,
  }) async {
    final until = _clock.elapsed + limit;
    while (valid() && _clock.elapsed < until) {
      if (condition()) return true;
      if (failed?.call() ?? false) return false;
      await Future<void>.delayed(const Duration(milliseconds: 25));
    }
    return false;
  }

  Map<String, Object?> _captureSnapshot() => {
    'blocked_by': [
      if (!_ready) 'gatt_not_ready',
      if (!_foreground) 'background',
      if (!live.streaming) 'not_streaming',
      if (live.switching) 'switching_mode',
      if (shot.waiting) 'photo_pending',
      if (liveCapture.busy) 'capture_busy',
      if (_dngActive) 'dng_download',
    ],
    'gatt_ready': _ready,
    'foreground': _foreground,
    'streaming': live.streaming,
    'switching': live.switching,
    'shot_waiting': shot.waiting,
    'live_capture_busy': liveCapture.busy,
    'dng_active': _dngActive,
    'http_connected': live.httpConnected,
    'mode': live.mode.index,
    'stream_generation': live.streamGeneration,
    'image_age_us': live.imageAge?.inMicroseconds,
    'remaining_us': live.remaining.inMicroseconds,
    'bce5': cameraState,
    'bce5_seen_us': _bce5At,
    'queue_depth': _queue.length,
    'active_transaction': _transaction,
    'active_command': _activeCommand?.name,
    'bce6_wait': _waiting,
    'photo_att': shot.att,
    'photo_ack': shot.ack,
    'photo_wait': shot.wait,
    'photo_name_received': shot.name != null,
    'bce8_pending': _assembler.pending,
    'bce8_buffered_bytes': _assembler.bufferedBytes,
  };

  String? observeCaptureTouch(bool renderedEnabled) {
    final attempt = captureDiagnostics.newAttempt();
    if (attempt != null) {
      captureDiagnostics.record(
        'touch_down',
        attempt,
        fields: {
          'rendered_enabled': renderedEnabled,
          'eligible_now': canCaptureFromLive,
          ..._captureSnapshot(),
        },
      );
    }
    return attempt;
  }

  void finishCaptureTouch(String attempt, String outcome) {
    captureDiagnostics.record(
      switch (outcome) {
        'up' => 'touch_up',
        'cancelled' => 'touch_cancelled',
        _ => 'touch_without_activation',
      },
      attempt,
      fields: {if (outcome != 'up') 'reason': outcome},
    );
  }

  void recordCaptureTouchDetail(
    String attempt,
    String event,
    Map<String, Object?> fields,
  ) {
    captureDiagnostics.record(event, attempt, fields: fields);
  }

  void captureFromLive(
    Duration timeout, {
    String? attempt,
    bool renderedEnabled = true,
  }) {
    _commandPressed(ProbeCommand.capture.wire);
    final accepted = canCaptureFromLive;
    if (captureDiagnostics.enabled) {
      final fromPointer = attempt != null;
      attempt ??= captureDiagnostics.newAttempt();
      captureDiagnostics.record(
        'button_activation',
        attempt,
        fields: {
          'pointer_observed': fromPointer,
          'rendered_enabled': renderedEnabled,
        },
      );
      captureDiagnostics.record(
        accepted ? 'request_accepted' : 'request_rejected',
        attempt,
        fields: {
          if (!accepted) 'reason': 'capture_unavailable',
          ..._captureSnapshot(),
        },
      );
    }
    if (!accepted) {
      _commandRejected(ProbeCommand.capture.wire, 'capture_unavailable');
      return;
    }
    _liveAttempt = attempt;
    _pausedAt = _clock.elapsed;
    _videoBudget = live.remaining;
    _previousMode = live.mode;
    _resumeMeter = continuous.running;
    _shotBudget = timeout;
    _record(
      'live_capture_budget',
      'local',
      null,
      fields: {
        'live_remaining_ms': _videoBudget.inMilliseconds,
        'meter_remaining_ms': _resumeMeter
            ? continuous.remaining.inMilliseconds
            : 0,
        'mode': _previousMode.index,
        if (_resumeMeter) 'meter_interval_s': continuous.intervalSeconds,
      },
    );
    unawaited(liveCapture.run());
  }

  bool get canCaptureFromLive =>
      _ready &&
      _foreground &&
      live.streaming &&
      !live.switching &&
      !shot.waiting &&
      !liveCapture.busy &&
      !_dngActive;

  late final LiveView live = LiveView(
    log: (event, fields) {
      _record(event, 'local', null, fields: fields);
      if (_liveAttempt != null &&
          const {
            'live_view_start',
            'live_view_http_connected',
            'live_view_first_image',
            'live_view_stop',
            'live_view_error',
          }.contains(event)) {
        captureDiagnostics.record(
          event,
          _liveAttempt,
          fields: {
            'stream_generation': live.streamGeneration,
            'mode': live.mode.index,
            if (fields['reason'] != null) 'reason': fields['reason'],
          },
        );
      }
      if (event == 'live_view_first_image' &&
          liveCapture.busy &&
          (liveCapture.stage == LiveCaptureStage.reopening ||
              liveCapture.stage == LiveCaptureStage.firstImage)) {
        _record(
          'live_capture_first_new_image',
          'local',
          null,
          fields: {
            'interruption_us': (_clock.elapsed - _pausedAt).inMicroseconds,
          },
        );
      }
    },
    allowed: () => _liveAllowed,
  )..addListener(_liveStateChanged);

  void _liveStateChanged() {
    if (_liveWasBusy == live.busy) return;
    _liveWasBusy = live.busy;
    _changed();
  }

  bool get canStartLive => _liveAllowed && !liveCapture.busy;

  bool get _liveAllowed =>
      !_dngActive &&
      _ready &&
      !_disposed &&
      _foreground &&
      !shot.waiting &&
      _activeCommand != ProbeCommand.capture;

  void setForeground(bool value) {
    _foreground = value;
    continuous.setForeground(value);
    if (!value) {
      liveCapture.cancel('background');
      unawaited(live.stop('background'));
    }
  }

  bool get canCapture =>
      canStartContinuous &&
      _foreground &&
      !liveCapture.busy &&
      !continuous.running &&
      !live.busy;

  void capture(Duration timeout) {
    _commandPressed(ProbeCommand.capture.wire);
    if (!canCapture) {
      _commandRejected(ProbeCommand.capture.wire, 'capture_unavailable');
      return;
    }
    _sendCapture(timeout);
  }

  void _sendCapture(Duration timeout, {String? attempt}) {
    _shotAttempt = attempt;
    _shotTransaction = null;
    photoTimeout = timeout;
    trace(
      'capture_requested',
      'Déclenchement demandé',
      fields: {'timeout_s': timeout.inSeconds},
    );
    _enqueue((
      command: ProbeCommand.capture,
      iso: null,
      bias: null,
    ), capture: true);
  }

  bool get canStartContinuous =>
      _ready &&
      !shot.waiting &&
      !_disposed &&
      _transaction == null &&
      _queue.isEmpty &&
      !_assembler.pending &&
      !_waiting;

  void startContinuous(int seconds) {
    if (canStartContinuous && !liveCapture.busy) continuous.start(seconds);
  }

  bool _sendContinuous() {
    if (!continuous.running || !canStartContinuous) return false;
    _queue.add((command: ProbeCommand.fasthist, iso: null, bias: null));
    unawaited(_drain(_generation, automaticFirst: true));
    return true;
  }

  bool _biasWriteActive = false;
  Duration? get liveAge {
    final elapsed = meter.latestElapsed;
    return elapsed == null ? null : _clock.elapsed - elapsed;
  }

  int _matchingFrames = 0;
  bool _late = false;
  int _invalid = 0;
  int _acks = 0;
  bool _waiting = false;

  late final addresses = PixiiAddress(
    log: (event, fields) {
      if (event == 'ipv4_effective' &&
          fields['previous_ip'] != null &&
          fields['previous_ip'] != fields['ip'] &&
          !_disposed &&
          _ready) {
        liveCapture.cancel('ip_changed');
        unawaited(live.stop('ip_changed'));
      }
      _record(event, 'local', null, fields: fields);
    },
  );
  String? get ip => addresses.effective?.address;
  String? cameraState;
  String status = 'Déconnecté';
  BluetoothDevice? get device => _device;
  bool get ready => _ready;
  bool get working => _working;
  int get pending => _queue.length + (_transaction == null ? 0 : 1);
  List<Map<String, Object?>> get log => List.unmodifiable(_log);

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  void _record(
    String event,
    String direction,
    int? characteristic, {
    List<int> bytes = const [],
    Map<String, Object?>? json,
    Map<String, Object?> fields = const {},
  }) {
    if (captureDiagnostics.enabled) {
      if (characteristic == 5 &&
          (event == 'value' ||
              event == 'read_snapshot' ||
              event == 'bce5_transition')) {
        _bce5At = _clock.elapsedMicroseconds;
      }
      _recordCaptureBle(event, fields);
    }
    _log.add({
      'timestamp': DateTime.now().toUtc().toIso8601String(),
      'elapsed_us': _clock.elapsedMicroseconds,
      'direction': direction,
      'characteristic_uuid': characteristic == null
          ? null
          : pixiiUuid(characteristic).str,
      'length': bytes.length,
      'hex': hexBytes(bytes),
      'ascii': printableAscii(bytes),
      'json': json,
      'event': event,
      'transaction': _transaction,
      if (_late) 'observation_phase': 'late',
      ...fields,
    });
    _changed();
  }

  void _recordCaptureBle(String event, Map<String, Object?> fields) {
    final attempt = _shotAttempt;
    if (event == 'bce6') {
      final kind = fields['kind'];
      if (attempt != null &&
          ((_shotTransaction != null && _transaction == _shotTransaction) ||
              (kind == 'photo' && shot.waiting))) {
        captureDiagnostics.record(
          'bce6',
          attempt,
          transaction: _shotTransaction,
          fields: {
            'signal': kind,
            if (kind == 'photo')
              'photo_alias': captureDiagnostics.photoAlias(
                fields['text'] as String?,
              ),
          },
        );
      } else if (_liveAttempt != null || _shotAttempt != null) {
        captureDiagnostics.record(
          'bce6_unattributed',
          null,
          transaction: _transaction,
          fields: {'signal': kind},
        );
      }
      return;
    }
    if (_liveAttempt != null &&
        (event == 'bce5_transition' || event == 'queue_paused')) {
      captureDiagnostics.record(
        event,
        _liveAttempt,
        transaction: _transaction,
        fields: {
          ..._captureSnapshot(),
          if (event == 'queue_paused') 'reason': fields['reason'],
        },
      );
    }
    if (attempt == null) return;
    if (event == 'write_request' && _activeCommand == ProbeCommand.capture) {
      _shotTransaction = _transaction;
    }
    if (event == 'capture_photo_matched' ||
        event == 'capture_timeout' ||
        event == 'capture_aborted' ||
        event == 'capture_error' ||
        event == 'capture_disconnected' ||
        (_shotTransaction != null &&
            _transaction == _shotTransaction &&
            const {
              'write_request',
              'att_write_response',
              'application_timeout',
              'observation_closed',
              'transaction_error',
            }.contains(event))) {
      captureDiagnostics.record(
        event,
        attempt,
        transaction: _shotTransaction,
        fields: {
          if (event == 'capture_photo_matched') ...{
            'photo_alias': captureDiagnostics.photoAlias(shot.name),
            'photo_delay_us': shot.delay?.inMicroseconds,
          },
          if (event == 'observation_closed') 'outcome': fields['outcome'],
          if (event == 'application_timeout' || event == 'observation_closed')
            'wait_pending': fields['wait_pending'],
        },
      );
    }
  }

  Future<JournalExport> exportCaptureDiagnostics() async {
    final snapshot = captureDiagnostics.snapshot();
    final directory = await getApplicationDocumentsDirectory();
    return exportJournal(directory, snapshot, research: true);
  }

  String get jsonLines => encodeJournal(_log.map(journalSummary));

  Future<String?> latestExportPath() async {
    final directory = await getApplicationDocumentsDirectory();
    File? latest;
    var latestStamp = -1;
    await for (final entry in directory.list()) {
      if (entry is! File) continue;
      final match = RegExp(
        r'^pixii-ble-(\d+)(?:-[A-Za-z0-9]+)?\.jsonl$',
      ).firstMatch(entry.uri.pathSegments.last);
      final stamp = int.tryParse(match?.group(1) ?? '');
      if (stamp != null && stamp > latestStamp) {
        latestStamp = stamp;
        latest = entry;
      }
    }
    return latest?.path;
  }

  Future<JournalExport> export() async {
    final snapshot = _log.map(journalSummary).toList();
    final directory = await getApplicationDocumentsDirectory();
    return exportJournal(directory, snapshot);
  }

  void trace(
    String event,
    String message, {
    int? characteristic,
    Map<String, Object?> fields = const {},
  }) {
    final line = 'PIXII_PROBE $message';
    _record(
      event,
      'local',
      characteristic,
      fields: {'message': line, ...fields},
    );
  }

  void traceError(
    String event,
    String stage,
    Object error,
    StackTrace stack, {
    int? characteristic,
    Map<String, Object?> fields = const {},
  }) {
    trace(
      event,
      '$stage · $error',
      characteristic: characteristic,
      fields: {'error': '$error', 'stack_trace': '$stack', ...fields},
    );
  }

  void _connectionStep(String event, String message) {
    status = message;
    trace(event, message);
  }

  Future<void> connect(BluetoothDevice? target) async {
    trace('connect_pressed', 'Appui sur Connecter');
    if (_disposed || _device != null || _working) {
      trace('connect_ignored', 'Liaison active ou opération déjà en cours');
      return;
    }
    if (target == null) {
      _connectionStep(
        'selection_missing',
        'Sélectionnez un appareil dans la liste.',
      );
      return;
    }
    _working = true;
    _device = target;
    final generation = ++_generation;
    addresses.reset();
    _waiting = false;
    iso = IsoPilot();
    bias = BiasPilot();
    meter = LiveMeter();
    shot = _newShot();
    lastLivePhoto = null;
    notifications = fasthistWrites = 0;
    var seenConnected = false;
    var stage = 'Arrêt du scan';
    try {
      trace(
        'connect_target',
        'Périphérique sélectionné · ${target.platformName} · ${target.remoteId}',
      );
      _connectionStep('scan_stop_start', 'Arrêt du scan avant connexion…');
      await FlutterBluePlus.stopScan().timeout(scanStopTimeout);
      _guard(generation);
      if (FlutterBluePlus.isScanningNow) {
        throw StateError('FlutterBluePlus indique un scan encore actif');
      }
      trace('scan_stop_done', 'Scan arrêté selon FlutterBluePlus');

      stage = 'Connexion BLE';
      _subscriptions.add(
        target.connectionState.listen(
          (state) {
            if (generation != _generation) return;
            final lostLink =
                state == BluetoothConnectionState.disconnected && seenConnected;
            final reason = state == BluetoothConnectionState.disconnected
                ? target.disconnectReason
                : null;
            trace(
              'connection_state',
              'connectionState · ${state.name}'
                  '${reason == null ? '' : ' · ${reason.code} ${reason.description}'}',
            );
            if (state == BluetoothConnectionState.connected) {
              seenConnected = true;
            }
            if (lostLink) {
              unawaited(
                disconnect(
                  reason: 'Liaison BLE interrompue. Voir le journal.',
                  linkAlreadyLost: true,
                ),
              );
            }
          },
          onError: (Object error, StackTrace stack) {
            traceError(
              'connection_state_error',
              'Flux connectionState',
              error,
              stack,
            );
          },
        ),
      );
      _connectionStep(
        'connect_start',
        'Connexion BLE directe… (délai GATT ${linkTimeout.inSeconds} s)',
      );
      await target
          .connect(timeout: linkTimeout, autoConnect: false, mtu: null)
          .timeout(connectDeadline);
      _guard(generation);
      seenConnected = true;
      trace('connect_success', 'Connexion BLE établie');

      stage = 'Découverte des services';
      _connectionStep('services_start', 'Découverte des services GATT…');
      final services = await target.discoverServices();
      _guard(generation);
      final serviceUuids = services.map((s) => s.uuid.str).toList();
      trace(
        'services_found',
        '${services.length} service(s) GATT découvert(s) · ${serviceUuids.join(', ')}',
        fields: {'service_uuids': serviceUuids},
      );
      final service = services.singleWhere(
        (s) => s.uuid == pixiiUuid(3),
        orElse: () => throw StateError('Service Pixii BCE3 absent'),
      );

      stage = 'Découverte des caractéristiques BCE3';
      _connectionStep(
        'characteristics_start',
        'Vérification des caractéristiques BCE3…',
      );
      for (final characteristic in service.characteristics) {
        final p = characteristic.properties;
        trace(
          'characteristic_found',
          'Caractéristique ${characteristic.uuid.str} · read=${p.read}'
              ' · write=${p.write} · notify=${p.notify}',
        );
      }
      for (final suffix in [4, 5, 6, 7, 8]) {
        final characteristic = service.characteristics.singleWhere(
          (c) => c.uuid == pixiiUuid(suffix),
          orElse: () => throw StateError('Caractéristique BCE$suffix absente'),
        );
        _values[suffix] = characteristic;
        if (suffix == 7) {
          if (!characteristic.properties.write) {
            throw StateError('BCE7 sans écriture avec réponse');
          }
          continue;
        }
        if (!characteristic.properties.notify ||
            !characteristic.properties.read) {
          throw StateError('BCE$suffix sans lecture ou notification');
        }
      }

      // Read snapshots before CCCD subscription because FlutterBluePlus combines
      // read responses and notifications in onValueReceived.
      _connectionStep('snapshots_start', 'Lectures initiales GATT…');
      for (final suffix in [4, 5, 6, 8]) {
        stage = 'Lecture initiale BCE$suffix';
        try {
          final bytes = await _values[suffix]!.read(timeout: 5);
          _guard(generation);
          _recordSnapshot(suffix, bytes);
        } catch (error, stack) {
          _guard(generation);
          traceError('read_error', stage, error, stack, characteristic: suffix);
        }
      }
      for (final suffix in [4, 5, 6, 8]) {
        stage = 'Abonnement BCE$suffix';
        _connectionStep('subscribe_start', '$stage…');
        final characteristic = _values[suffix]!;
        _subscriptions.add(
          characteristic.onValueReceived.listen(
            (bytes) {
              if (generation == _generation) _receive(suffix, bytes);
            },
            onError: (Object error, StackTrace stack) {
              traceError(
                'notification_error',
                'Flux BCE$suffix',
                error,
                stack,
                characteristic: suffix,
              );
            },
          ),
        );
        final subscribed = await characteristic.setNotifyValue(true);
        _guard(generation);
        if (!subscribed) throw StateError('Abonnement BCE$suffix refusé');
        trace(
          'subscribe_done',
          '$stage terminé · isNotifying=${characteristic.isNotifying}',
          characteristic: suffix,
        );
      }
      _ready = true;
      _connectionStep('gatt_ready', 'GATT prêt');
    } catch (error, stack) {
      traceError('connection_error', stage, error, stack);
      if (generation == _generation) {
        final failure = 'Échec · $stage. Voir le journal.';
        await disconnect(reason: failure, progress: '$failure Nettoyage BLE…');
      }
    } finally {
      if (generation == _generation) {
        _working = false;
        _changed();
      }
    }
  }

  void _guard(int generation) {
    if (generation != _generation) throw StateError('Connexion terminée');
  }

  Future<void> disconnect({
    String reason = 'Déconnecté',
    String progress = 'Déconnexion…',
    bool linkAlreadyLost = false,
  }) async {
    liveCapture.cancel('disconnected');
    continuous.linkLost();
    if (!_disposed) unawaited(live.stop('disconnected'));
    shot.stop('Liaison interrompue', 'capture_disconnected');
    final target = _device;
    if (target == null) return;
    ++_generation;
    _device = null;
    _working = true;
    _ready = false;
    if (_queue.isNotEmpty) {
      trace(
        'commands_cancelled',
        'Commandes annulées · liaison terminée',
        fields: {
          'reason': 'disconnected',
          'commands': _queue.map(_wire).toList(),
        },
      );
      _queue.clear();
    }
    _endPartial('disconnected');
    _assembler.reset();
    _transaction = null;
    _activeCommand = null;
    _isoWriteActive = false;
    _biasWriteActive = false;
    _late = false;
    _values.clear();
    addresses.reset();
    cameraState = null;
    _bce5At = null;
    final subscriptions = List.of(_subscriptions);
    _subscriptions.clear();
    status = progress;
    _changed();
    try {
      await Future.wait(subscriptions.map((s) => s.cancel()));
      if (!linkAlreadyLost) await target.disconnect(timeout: 5);
      final cause = target.disconnectReason;
      status = reason;
      trace(
        'disconnected',
        cause == null ? reason : '$reason · ${cause.code} ${cause.description}',
        fields: {
          'remote_id': target.remoteId.str,
          'reason_code': cause?.code,
          'reason_description': cause?.description,
          'link_already_lost': linkAlreadyLost,
        },
      );
    } catch (error, stack) {
      status = '$reason Nettoyage BLE en échec.';
      traceError('disconnect_error', 'Déconnexion BLE', error, stack);
    } finally {
      _working = false;
      _changed();
    }
  }

  void _recordSnapshot(int suffix, List<int> bytes) {
    if (suffix == 8) meter.receiveSnapshot(bytes);
    _updateDisplay(suffix, bytes);
    _record(
      'read_snapshot',
      'RX',
      suffix,
      bytes: bytes,
      fields: suffix == 6 ? decodeBce6(bytes) : const {},
    );
  }

  void _updateDisplay(int suffix, List<int> bytes) {
    if (suffix == 4) {
      addresses.receiveBce4(bytes);
    }
    if (suffix == 5) {
      cameraState = bytes.length == 1
          ? '0x${hexBytes(bytes)}'
          : 'Valeur invalide';
    }
  }

  void _receive(int suffix, List<int> bytes) {
    notifications++;
    final previousState = cameraState;
    _updateDisplay(suffix, bytes);
    if (suffix == 6) {
      final signal = decodeBce6(bytes);
      if (signal['kind'] == 'ACK') {
        _acks++;
        _waiting = false;
        _lastTrafficUs = _clock.elapsedMicroseconds;
      }
      if (signal['kind'] == 'WAIT') {
        _waiting = true;
        _lastTrafficUs = _clock.elapsedMicroseconds;
      }
      if (_isoWriteActive &&
          (signal['kind'] == 'ACK' || signal['kind'] == 'WAIT')) {
        iso.signal = signal['kind'] as String;
      }
      if (_biasWriteActive &&
          (signal['kind'] == 'ACK' || signal['kind'] == 'WAIT')) {
        bias.signal = signal['kind'] as String;
      }
      final kind = signal['kind'];
      if (_activeCommand == ProbeCommand.capture) {
        if (kind == 'ACK') shot.ack = true;
        if (kind == 'WAIT') shot.wait = true;
      }
      _record('bce6', 'RX', suffix, bytes: bytes, fields: signal);
      if (kind == 'photo') {
        final name = signal['text'] as String;
        if (!shot.receive(name, DateTime.now(), _clock.elapsed)) {
          trace(
            'photo_unsolicited',
            'Notification photo hors attente',
            fields: {'photo_name': name},
          );
        }
      }
      return;
    }
    _record(suffix == 8 ? 'fragment' : 'value', 'RX', suffix, bytes: bytes);
    if (suffix == 5 && bytes.length == 1 && cameraState != previousState) {
      _record(
        'bce5_transition',
        'RX',
        5,
        fields: {'previous': previousState, 'state': cameraState},
      );
    }
    if (suffix != 8) return;
    if (_activeCommand != ProbeCommand.fasthist) {
      _lastTrafficUs = _clock.elapsedMicroseconds;
    }
    _frameTimer?.cancel();
    _frameTimer = null;
    final attempt = _liveAttempt;
    final wasPending = attempt != null && _assembler.pending;
    for (final result in _assembler.add(bytes)) {
      int? readBack;
      switch (result['status']) {
        case 'decoded':
          addresses.receiveJson(result['value']);
          final settingsSync = _activeCommand == ProbeCommand.settingsSync;
          final previousCount = meter.count;
          meter.receiveNotification(
            result['value'],
            DateTime.now(),
            _clock.elapsed,
          );
          if (meter.count != previousCount) {
            continuous.live();
            _record(
              'live_notification',
              'RX',
              8,
              fields: {
                'connection_count': meter.count,
                'experiment_count': continuous.liveFrames,
                'experiment_running': continuous.running,
                'ble_notifications': notifications,
              },
            );
          }
          bias.receive(result['value'], settingsSync: settingsSync);
          readBack = iso.receive(result['value'], settingsSync: settingsSync);
          if (_activeCommand?.matchesJson(result['value']) ?? false) {
            _matchingFrames++;
          }
        case 'invalid':
        case 'too_large':
          _invalid++;
      }
      _record('bce8_decode', 'RX', 8, json: result);
      if (readBack != null) {
        trace(
          'iso_readback',
          'ISO relu par settings sync · $readBack',
          fields: {'iso': readBack, 'requested_iso': iso.requested},
        );
      }
    }
    if (attempt != null && (wasPending || _assembler.pending)) {
      captureDiagnostics.record(
        'bce8_fragment_state',
        attempt,
        transaction: _transaction,
        fields: {
          'pending_before': wasPending,
          'pending_after': _assembler.pending,
          'buffered_bytes': _assembler.bufferedBytes,
        },
      );
    }
    if (_assembler.pending) {
      _frameTimer = Timer(frameDeadline, () => _endPartial('frame_timeout'));
    }
  }

  void _endPartial(String reason) {
    _frameTimer?.cancel();
    _frameTimer = null;
    if (!_assembler.pending) return;
    final buffered = _assembler.bufferedBytes;
    _assembler.discardPartial();
    _invalid++;
    if (_liveAttempt != null) {
      captureDiagnostics.record(
        'bce8_incomplete',
        _liveAttempt,
        transaction: _transaction,
        fields: {'reason': reason, 'buffered_bytes': buffered},
      );
    }
    _record(
      'bce8_incomplete',
      'RX',
      8,
      json: {
        'status': 'incomplete',
        'reason': reason,
        'buffered_bytes': buffered,
      },
    );
  }

  static String _wire(_CommandRequest request) =>
      request.iso?.command ?? request.bias?.command ?? request.command!.wire;

  String? _commandBlock({bool capture = false}) {
    if (_disposed) return 'disposed';
    if (!_ready) return 'gatt_not_ready';
    if (liveCapture.busy && !capture) return 'live_capture_busy';
    if (pending >= 8) return 'queue_full';
    return null;
  }

  bool get canSendCommand => _commandBlock() == null;

  void enqueue(ProbeCommand command) {
    _commandPressed(command.wire);
    if (command == ProbeCommand.capture) {
      _commandRejected(command.wire, 'use_capture_action');
      return;
    }
    _enqueue((command: command, iso: null, bias: null));
  }

  void enqueueIso(IsoValue value) {
    _commandPressed(value.command);
    _enqueue((command: null, iso: value, bias: null));
  }

  void enqueueBias(ExposureBias value) {
    _commandPressed(value.command);
    _enqueue((command: null, iso: null, bias: value));
  }

  void _commandPressed(String wire) =>
      trace('command_pressed', 'Appui · $wire', fields: {'command': wire});

  void _commandRejected(String wire, String reason) {
    final detail = switch (reason) {
      'disposed' || 'gatt_not_ready' => 'GATT indisponible',
      'live_capture_busy' => 'Capture depuis la visée en cours',
      'queue_full' => 'File de commandes pleine',
      'capture_unavailable' => 'Déclenchement indisponible',
      _ => 'Utilisez l’action de déclenchement',
    };
    status = '$wire · $detail';
    trace(
      'command_rejected',
      status,
      fields: {'command': wire, 'reason': reason, 'pending': pending},
    );
  }

  void _enqueue(_CommandRequest request, {bool capture = false}) {
    final reason = _commandBlock(capture: capture);
    final wire = _wire(request);
    if (reason != null) {
      _commandRejected(wire, reason);
      return;
    }
    _queue.add(request);
    trace(
      'command_queued',
      'En file · $wire',
      fields: {
        'command': wire,
        'pending': pending,
        'active_transaction': _transaction,
      },
    );
    if (_transaction == null) unawaited(_drain(_generation));
  }

  Future<void> _drain(int generation, {bool automaticFirst = false}) async {
    while (_queue.isNotEmpty && generation == _generation) {
      final automatic = automaticFirst;
      automaticFirst = false;
      if (automatic && !continuous.running) return;
      final request = _queue.removeAt(0);
      final command = request.command;
      final isoValue = request.iso;
      final biasValue = request.bias;
      final wire = _wire(request);
      final label =
          command?.label ??
          (isoValue == null
              ? 'EV ${biasValue!.wire}'
              : 'ISO ${isoValue.number}');
      final expectsJson = command?.expectsJson ?? false;
      if (_assembler.pending || _waiting) {
        final cancelled = [wire, ..._queue.map(_wire)];
        final reason = _assembler.pending ? 'incomplete_bce8' : 'bce6_wait';
        _queue.clear();
        status = _assembler.pending
            ? 'Trame BCE8 incomplète. Attente du NUL de resynchronisation.'
            : 'WAIT BCE6 actif. Attente d’un ACK.';
        trace(
          'queue_paused',
          status,
          fields: {
            'reason': reason,
            'queued_cancelled': cancelled.length,
            'commands': cancelled,
          },
        );
        return;
      }
      _transaction = ++_transactionNumber;
      _activeCommand = command;
      _isoWriteActive = isoValue != null;
      _biasWriteActive = biasValue != null;
      if (biasValue != null) {
        bias.begin(biasValue);
        trace('bias_requested', 'Correction demandée · ${biasValue.wire} EV');
      }
      if (isoValue != null) {
        iso.begin(isoValue);
        trace(
          'iso_requested',
          'ISO demandé · ${isoValue.number}',
          fields: {'iso': isoValue.number},
        );
      }
      _matchingFrames = 0;
      final startInvalid = _invalid;
      var terminalAcks = _acks;
      try {
        final fragments = commandFragments(wire);
        for (var index = 0; index < fragments.length; index++) {
          final fragment = fragments[index];
          final priorAcks = _acks;
          terminalAcks = priorAcks;
          final fields = {
            'command': wire,
            'fragment': index + 1,
            if (command == ProbeCommand.fasthist) 'automatic': automatic,
          };
          _record('write_request', 'TX', 7, bytes: fragment, fields: fields);
          if (automatic && !continuous.running) {
            _transaction = null;
            _activeCommand = null;
            _changed();
            return;
          }
          if (command == ProbeCommand.capture) {
            shot.begin(_clock.elapsed, photoTimeout);
          }
          if (command == ProbeCommand.capture && _shotAttempt != null) {
            captureDiagnostics.record(
              'capture_write_invoked',
              _shotAttempt,
              transaction: _transaction,
            );
          }
          final writing = _values[7]!.write(
            fragment,
            withoutResponse: false,
            timeout: 5,
          );
          if (command == ProbeCommand.fasthist && index == 0) {
            fasthistWrites++;
            if (automatic) continuous.wrote();
          }
          await writing;
          _guard(generation);
          if (index + 1 == fragments.length) {
            if (isoValue != null) iso.attReceived = true;
            if (biasValue != null) bias.attReceived = true;
            if (command == ProbeCommand.capture) shot.att = true;
          }
          _record('att_write_response', 'RX', 7, fields: fields);
          if (index + 1 < fragments.length) {
            final released = await _observe(
              generation,
              () => _acks > priorAcks && !_waiting,
            );
            if (!released) throw TimeoutException('ACK de fragment absent');
          }
        }
        // Garder une fenêtre d'observation après les derniers octets/signal
        // de flux pour inclure les ACK tardifs et les objets JSON successifs.
        _lastTrafficUs = _clock.elapsedMicroseconds;
        bool settled() => command == ProbeCommand.capture
            ? shot.ack && !_waiting
            : (expectsJson ? _matchingFrames > 0 : _acks > terminalAcks) &&
                  !_waiting &&
                  !_assembler.pending &&
                  _clock.elapsedMicroseconds - _lastTrafficUs >=
                      quietWindow.inMicroseconds;

        var observed = await _observe(generation, settled);
        if (!observed) {
          _late = true;
          status = 'Délai applicatif écoulé · observation prolongée';
          trace(
            'application_timeout',
            '$wire · $status',
            fields: {
              'ack_observed': _acks > terminalAcks,
              'wait_pending': _waiting,
            },
          );
          observed = await _observe(
            generation,
            settled,
            duration: lateObservation,
          );
        }
        final outcome = observed
            ? (expectsJson ? 'json_observed' : 'ack_observed')
            : _acks > terminalAcks
            ? 'ack_without_completion'
            : 'no_completion';
        status = switch (outcome) {
          'json_observed' => 'JSON observé · $label',
          'ack_observed' => 'ACK observé · $label',
          _ => 'Observation terminée · $label',
        };
        trace(
          'observation_closed',
          status,
          fields: {
            'command': wire,
            'outcome': outcome,
            'matching_json_frames': _matchingFrames,
            'invalid_frames': _invalid - startInvalid,
            'ack_observed': _acks > terminalAcks,
            'wait_pending': _waiting,
          },
        );
        _transaction = null;
        _activeCommand = null;
        _isoWriteActive = false;
        _biasWriteActive = false;
        _late = false;
        _changed();
      } catch (error, stack) {
        if (generation == _generation) {
          traceError(
            'transaction_error',
            'Échange BCE7',
            error,
            stack,
            characteristic: 7,
            fields: {'command': wire, 'queued_cancelled': _queue.length},
          );
          if (command == ProbeCommand.capture) {
            shot.stop('Erreur de transmission', 'capture_error');
            liveCapture.cancel('transmission_error');
          }
          continuous.transmissionFailed();
          await disconnect(reason: 'Échange ambigu. Reconnexion manuelle.');
        }
        return;
      }
    }
  }

  Future<bool> _observe(
    int generation,
    bool Function() condition, {
    Duration duration = responseDeadline,
  }) async {
    final deadline = _clock.elapsed + duration;
    while (_clock.elapsed < deadline) {
      _guard(generation);
      if (condition()) return true;
      await Future<void>.delayed(const Duration(milliseconds: 25));
    }
    _guard(generation);
    return false;
  }

  @override
  void dispose() {
    _disposed = true;
    liveCapture.cancel('disposed');
    continuous.stop('disposed');
    live.dispose();
    unawaited(disconnect());
    super.dispose();
  }
}
