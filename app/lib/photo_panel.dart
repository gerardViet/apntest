import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import 'pixii_http.dart';
import 'probe.dart';

class PhotoPanel extends StatefulWidget {
  const PhotoPanel({required this.probe, super.key});
  final Probe probe;

  @override
  State<PhotoPanel> createState() => _PhotoPanelState();
}

enum _PhotoAction { ping, gallery, download }

class _PhotoPanelState extends State<PhotoPanel> {
  int _timeout = 30;
  PixiiHttp? _client;
  _PhotoAction? _active;
  Timer? _ticker;
  Stopwatch? _clock;
  int _bytes = 0;
  int? _total;
  String? _path;
  String? _digest;
  String? _result;
  bool _cancelled = false;

  Future<void> _run(_PhotoAction action) async {
    final probe = widget.probe;
    final ip = probe.ip;
    final name = probe.shot.name;
    if (_active != null ||
        ip == null ||
        (action != _PhotoAction.ping && name == null)) {
      return;
    }
    if (action == _PhotoAction.download && !probe.beginDng()) return;
    final client = action == _PhotoAction.ping ? null : PixiiHttp(ip);
    void cancelOnAddressChange() {
      if (probe.ip != ip) client?.close();
    }

    probe.addListener(cancelOnAddressChange);
    setState(() {
      _active = action;
      _client = client;
      _result = null;
      _cancelled = false;
      if (action == _PhotoAction.download) {
        _clock = Stopwatch()..start();
        _bytes = 0;
        _total = null;
        _path = _digest = null;
      }
    });
    if (action == _PhotoAction.download) {
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    }
    final fields = {'operation': action.name, 'ip': ip, 'photo_name': name};
    probe.trace('photo_http_start', 'HTTP · ${action.name}', fields: fields);
    try {
      String result;
      switch (action) {
        case _PhotoAction.ping:
          await probe.addresses.pingEffective();
          result = 'Ping HTTP 200';
        case _PhotoAction.gallery:
          final found = await client!.galleryHas(name!);
          result = found
              ? '$name est présent dans la galerie'
              : '$name absent des trois entrées reçues';
        case _PhotoAction.download:
          final root = await getApplicationDocumentsDirectory();
          final directory = await Directory(
            '${root.path}/pixii-dng',
          ).create(recursive: true);
          final file = await client!.download(name!, directory, (
            received,
            total,
          ) {
            if (!mounted) return;
            _bytes = received;
            _total = total;
          });
          if (mounted) {
            _path = file.path;
            _digest = file.sha256;
          }
          probe.trace(
            'dng_verified',
            'DNG enregistré',
            fields: {
              ...fields,
              'path': file.path,
              'bytes': file.bytes,
              'sha256': file.sha256,
              'duration_ms': _clock!.elapsedMilliseconds,
            },
          );
          result = 'Téléchargement terminé · taille et en-tête contrôlés';
      }
      if (mounted) setState(() => _result = result);
      probe.trace('photo_http_done', result, fields: fields);
    } catch (error, stack) {
      final event = _cancelled ? 'dng_cancelled' : 'photo_http_error';
      final result = _cancelled
          ? 'Téléchargement annulé'
          : '${action.name} · $error';
      if (mounted) setState(() => _result = result);
      probe.traceError(event, result, error, stack, fields: fields);
    } finally {
      _ticker?.cancel();
      if (action == _PhotoAction.download) {
        _clock?.stop();
        probe.endDng();
      }
      probe.removeListener(cancelOnAddressChange);
      client?.close();
      if (mounted) {
        setState(() {
          _active = null;
          _client = null;
        });
      }
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _client?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final probe = widget.probe;
    final shot = probe.shot;
    final name = shot.name;
    final canHttp = probe.ip != null && _active == null;
    final time = _clock?.elapsedMilliseconds;
    final rate = time == null || time == 0 ? 0.0 : _bytes / time / 1.024;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Prise de vue', style: Theme.of(context).textTheme.titleMedium),
        Wrap(
          spacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            DropdownButton<int>(
              value: _timeout,
              onChanged: shot.waiting
                  ? null
                  : (value) {
                      if (value != null) setState(() => _timeout = value);
                    },
              items: [
                for (final seconds in [10, 20, 30, 45, 60])
                  DropdownMenuItem(
                    value: seconds,
                    child: Text('Attente photo $seconds s'),
                  ),
              ],
            ),
            FilledButton.tonal(
              onPressed: probe.canCapture
                  ? () => probe.capture(Duration(seconds: _timeout))
                  : null,
              child: const Text('Déclencher'),
            ),
          ],
        ),
        if (probe.continuous.running)
          const Text('Arrêter le posemètre continu avant de déclencher.'),
        Text(shot.state),
        Text('Commande envoyée · ${shot.sentAt == null ? '—' : 'capture'}'),
        Text(
          'ATT · ${shot.att ? 'reçue' : '—'} · WAIT · ${shot.wait ? 'reçu' : '—'} · ACK · ${shot.ack ? 'reçu' : '—'}',
        ),
        if (name != null) ...[
          SelectableText(name),
          Text(
            'Reçu à ${shot.receivedAt!.toLocal().toIso8601String()} · +${shot.delay!.inMilliseconds} ms',
          ),
        ],
        Text('IPv4 Pixii · ${probe.ip ?? '—'}'),
        Wrap(
          spacing: 8,
          children: [
            OutlinedButton(
              onPressed: canHttp ? () => _run(_PhotoAction.ping) : null,
              child: const Text('Tester la connexion HTTP'),
            ),
            OutlinedButton(
              onPressed: canHttp && name != null
                  ? () => _run(_PhotoAction.gallery)
                  : null,
              child: const Text('Vérifier dans la galerie'),
            ),
            OutlinedButton(
              onPressed: canHttp && name != null && probe.canDownloadDng
                  ? () => _run(_PhotoAction.download)
                  : null,
              child: const Text('Télécharger le DNG'),
            ),
            if (_active == _PhotoAction.download)
              OutlinedButton(
                onPressed: _cancelled
                    ? null
                    : () {
                        setState(() => _cancelled = true);
                        _client?.close();
                      },
                child: const Text('Annuler le téléchargement'),
              ),
          ],
        ),
        if (_active == _PhotoAction.download)
          LinearProgressIndicator(
            value: _total == null || _total! <= 0
                ? null
                : (_bytes / _total!).clamp(0.0, 1.0),
          ),
        if (time != null)
          Text(
            '$_bytes octets / ${_total ?? 'taille inconnue'} · ${(time / 1000).toStringAsFixed(1)} s · ${rate.toStringAsFixed(1)} Kio/s',
          ),
        if (_path != null) SelectableText('$_path\nSHA-256 $_digest'),
        if (_result != null) Text(_result!),
      ],
    );
  }
}
