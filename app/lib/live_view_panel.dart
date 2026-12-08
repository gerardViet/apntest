import 'package:flutter/material.dart';

import 'action_touch_tolerance.dart';
import 'capture_attempt_button.dart';
import 'continuous_meter.dart';
import 'live_view.dart';
import 'probe.dart';

class LiveViewPanel extends StatelessWidget {
  const LiveViewPanel({required this.probe, super.key});
  final Probe probe;

  @override
  Widget build(BuildContext context) {
    final live = probe.live;
    return ListenableBuilder(
      listenable: live,
      builder: (context, _) {
        final frame = live.frame;
        final ip = probe.ip;
        final age = live.imageAge;
        final reading = probe.meter.latest;
        final frameStatus = frame == null
            ? 'Aucune image'
            : live.httpConnected && age! < const Duration(seconds: 2)
            ? 'Image récente'
            : 'Dernière image conservée · flux figé ou arrêté';
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Live View HTTP',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                DropdownButton<LiveMode>(
                  value: live.mode,
                  onChanged:
                      (live.busy && !live.streaming) || probe.liveCapture.busy
                      ? null
                      : (mode) {
                          if (mode != null) live.selectMode(mode, ip);
                        },
                  items: [
                    for (final mode in LiveMode.values)
                      DropdownMenuItem(value: mode, child: Text(mode.label)),
                  ],
                ),
                FilledButton.tonal(
                  onPressed: !live.busy && probe.canStartLive && ip != null
                      ? () => live.start(ip)
                      : null,
                  child: const Text('Démarrer le Live View'),
                ),
                OutlinedButton(
                  onPressed: live.busy
                      ? () {
                          if (probe.liveCapture.busy) {
                            probe.liveCapture.cancel('manual');
                          } else {
                            live.stop('manual');
                          }
                        }
                      : null,
                  child: const Text('Arrêter le Live View'),
                ),
              ],
            ),
            Wrap(
              spacing: 8,
              children: [
                ActionTouchTolerance(
                  child: probe.captureDiagnostics.enabled
                      ? CaptureAttemptButton(
                          enabled: probe.canCaptureFromLive,
                          observe: probe.observeCaptureTouch,
                          finish: probe.finishCaptureTouch,
                          trace: probe.recordCaptureTouchDetail,
                          activate: (attempt, renderedEnabled) =>
                              probe.captureFromLive(
                                probe.photoTimeout,
                                attempt: attempt,
                                renderedEnabled: renderedEnabled,
                              ),
                        )
                      : FilledButton.tonal(
                          onPressed: probe.canCaptureFromLive
                              ? () => probe.captureFromLive(probe.photoTimeout)
                              : null,
                          child: const Text('Déclencher depuis la visée'),
                        ),
                ),
                if (probe.liveCapture.busy)
                  OutlinedButton(
                    onPressed: () => probe.liveCapture.cancel('manual'),
                    child: const Text('Annuler la prise en cours'),
                  ),
              ],
            ),
            Text(probe.liveCapture.stage.label),
            if (probe.liveCapture.detail != null)
              Text(probe.liveCapture.detail!),
            if (probe.liveCapture.issued)
              Text(
                'ATT ${probe.shot.att ? 'reçue' : '—'} · ACK ${probe.shot.ack ? 'reçu' : '—'} · WAIT ${probe.shot.wait ? 'reçu' : '—'}',
              ),
            if (probe.lastLivePhoto != null)
              Text('Dernière photo confirmée · ${probe.lastLivePhoto}'),
            Text(live.status),
            if (live.lastError != null) Text(live.lastError!),
            Text(
              'Connexion HTTP · ${live.httpConnected ? 'établie' : 'fermée ou en cours'}',
            ),
            AspectRatio(
              aspectRatio: frame == null ? 3 / 2 : frame.width / frame.height,
              child: ColoredBox(
                color: const Color(0xff202124),
                child: frame == null
                    ? const SizedBox.shrink()
                    : Builder(
                        builder: (imageContext) {
                          final stamp = live.serial;
                          WidgetsBinding.instance.addPostFrameCallback((_) {
                            if (!imageContext.mounted) return;
                            final box = imageContext.findRenderObject();
                            final viewport = Scrollable.maybeOf(
                              imageContext,
                            )?.context.findRenderObject();
                            if (box is! RenderBox ||
                                !box.attached ||
                                !box.hasSize ||
                                viewport is! RenderBox ||
                                !viewport.attached ||
                                !viewport.hasSize) {
                              return;
                            }
                            final image =
                                box.localToGlobal(Offset.zero) & box.size;
                            final visible =
                                viewport.localToGlobal(Offset.zero) &
                                viewport.size;
                            if (image.overlaps(visible)) {
                              live.markDisplayed(stamp);
                            }
                          });
                          return RawImage(
                            image: frame.image,
                            fit: BoxFit.contain,
                            filterQuality: FilterQuality.low,
                          );
                        },
                      ),
              ),
            ),
            Text(
              '$frameStatus · âge ${age == null ? '—' : '${(age.inMilliseconds / 1000).toStringAsFixed(1)} s'}',
            ),
            Text(
              frame == null
                  ? 'Dimensions JPEG —'
                  : 'JPEG ${frame.width} × ${frame.height}',
            ),
            Text(
              'Flux HTTP ${live.fluxMode?.label ?? '—'} · ${_metrics(live.fluxStats)}',
            ),
            Text('Session de visée · ${_metrics(live.stats)}'),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: const Text('Statistiques par mode dans la session'),
              children: [
                for (final mode in LiveMode.values)
                  ListTile(
                    title: Text(mode.label),
                    subtitle: Text(_metrics(live.statsForMode(mode))),
                  ),
              ],
            ),
            Text(
              'Vitesse brute ${reading?.speed ?? '—'} · ISO ${probe.iso.lastReceived ?? '—'}'
              ' · live.exp ${reading?.exp ?? '—'} · bias ${probe.bias.lastReceived ?? '—'}',
            ),
            Text(
              'BCE5 ${probe.cameraState ?? '—'} · ${switch (measurementFreshness(probe.liveAge)) {
                MeasurementFreshness.none => 'Aucune mesure BLE',
                MeasurementFreshness.recent => 'Mesure BLE récente',
                MeasurementFreshness.stale => 'Mesure BLE ancienne',
              }}',
            ),
            const Text(
              'L’activation du posemètre est manuelle. Les mesures BLE et les images HTTP ont des horloges distinctes.',
            ),
          ],
        );
      },
    );
  }
}

String _metrics(Map<String, Object?> stats) =>
    '${stats['received']} reçus · ${stats['decoded']} décodés · ${stats['displayed']} affichés'
    ' · ${stats['dropped']} ignorés · ${stats['errors']} erreurs'
    '\n${(stats['fps'] as num).toStringAsFixed(1)} i/s · ${(stats['kib_s'] as num).toStringAsFixed(1)} Kio/s'
    ' · ${((stats['duration_ms'] as num) / 1000).toStringAsFixed(1)} s';
