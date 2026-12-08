import 'dart:async';

enum LiveCaptureStage {
  idle('Prêt'),
  suspending('Suspension du posemètre'),
  closing('Fermeture du flux MJPEG'),
  draining('Attente de la file BLE'),
  taking('Envoi de capture'),
  waiting('Attente ATT et publication BCE6'),
  confirmed('Photographie confirmée'),
  reopening('Réouverture du flux MJPEG'),
  firstImage('Attente de la première nouvelle image'),
  finished('Prise et reprise terminées'),
  failed('Échec ou résultat incertain'),
  cancelled('Séquence annulée');

  const LiveCaptureStage(this.label);
  final String label;
}

class LiveCapture {
  LiveCapture({
    required this.suspendMeter,
    required this.closeVideo,
    required this.waitIdle,
    required this.take,
    required this.confirm,
    required this.reopen,
    required this.waitImage,
    required this.abort,
    required this.now,
    required this.log,
  });

  final void Function() suspendMeter;
  final Future<void> Function() closeVideo;
  final Future<void> Function(bool Function()) waitIdle;
  final bool Function() take;
  final Future<bool> Function(bool Function()) confirm;
  final Future<bool> Function(bool Function()) reopen;
  final Future<bool> Function(bool Function()) waitImage;
  final void Function(String) abort;
  final Duration Function() now;
  final void Function(String, Map<String, Object?>) log;
  bool busy = false;
  bool issued = false;
  bool photoConfirmed = false;
  int _generation = 0;
  LiveCaptureStage stage = LiveCaptureStage.idle;
  String? detail;

  void _stage(
    LiveCaptureStage value, {
    String? reason,
    String? diagnosticReason,
  }) {
    stage = value;
    detail = reason;
    log('live_capture_state', {
      'stage': value.name,
      'issued': issued,
      'photo_confirmed': photoConfirmed,
      if (reason != null) 'reason': reason,
      if (diagnosticReason != null) 'diagnostic_reason': diagnosticReason,
    });
  }

  Future<void> run() async {
    if (busy) return;
    final generation = ++_generation;
    final start = now();
    bool valid() => busy && generation == _generation;
    busy = true;
    issued = photoConfirmed = false;
    log('live_capture_pressed', {});
    try {
      _stage(LiveCaptureStage.suspending);
      suspendMeter();
      _stage(LiveCaptureStage.closing);
      await closeVideo();
      if (!valid()) return;
      _stage(LiveCaptureStage.draining);
      await waitIdle(valid);
      if (!valid()) return;
      _stage(LiveCaptureStage.taking);
      issued = take();
      if (!issued) throw StateError('Écriture capture indisponible');
      _stage(LiveCaptureStage.waiting);
      if (!await confirm(valid)) {
        if (valid()) throw StateError('ATT, ACK ou nom BCE6 absent');
        return;
      }
      if (!valid()) return;
      photoConfirmed = true;
      _stage(LiveCaptureStage.confirmed);
      _stage(LiveCaptureStage.reopening);
      final opened = await reopen(valid);
      if (!valid()) return;
      if (!opened) {
        busy = false;
        _stage(
          LiveCaptureStage.finished,
          reason: 'Budget de visée épuisé',
          diagnosticReason: 'live_budget_exhausted',
        );
        return;
      }
      _stage(LiveCaptureStage.firstImage);
      if (!await waitImage(valid)) {
        if (valid()) throw StateError('Flux rouvert sans nouvelle image');
        return;
      }
      if (!valid()) return;
      log('live_capture_interruption', {
        'duration_us': (now() - start).inMicroseconds,
      });
      busy = false;
      _stage(LiveCaptureStage.finished);
    } catch (error) {
      if (!valid()) return;
      final code = switch (stage) {
        LiveCaptureStage.closing =>
          error is TimeoutException ? 'http_close_timeout' : 'http_close_error',
        LiveCaptureStage.draining =>
          error is TimeoutException ? 'ble_queue_timeout' : 'ble_queue_error',
        LiveCaptureStage.taking => 'capture_not_issued',
        LiveCaptureStage.waiting => 'photo_confirmation_incomplete',
        LiveCaptureStage.reopening => 'http_reopen_failed',
        LiveCaptureStage.firstImage => 'first_new_image_missing',
        _ => 'capture_sequence_error',
      };
      busy = false;
      abort('capture_sequence_error');
      _stage(LiveCaptureStage.failed, reason: '$error', diagnosticReason: code);
    }
  }

  void cancel(String reason) {
    if (!busy) return;
    _generation++;
    busy = false;
    abort(reason);
    _stage(
      LiveCaptureStage.cancelled,
      reason: reason,
      diagnosticReason: reason,
    );
  }
}
