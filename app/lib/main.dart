import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import 'action_touch_tolerance.dart';
import 'app_identity.dart';
import 'continuous_meter.dart';
import 'exposure.dart';
import 'iso_pilot.dart';
import 'live_view_panel.dart';
import 'photo_panel.dart';
import 'pixii_address.dart';
import 'probe.dart';
import 'protocol.dart';
import 'scan_candidate.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await FlutterBluePlus.setLogLevel(LogLevel.none);
  runApp(const ProbeApp());
}

class ProbeApp extends StatelessWidget {
  const ProbeApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: appDisplayName,
    theme: ThemeData(colorSchemeSeed: const Color(0xff275c63)),
    home: const ProbeScreen(),
  );
}

class ProbeScreen extends StatefulWidget {
  const ProbeScreen({super.key, this.probe});

  final Probe? probe;

  @override
  State<ProbeScreen> createState() => _ProbeScreenState();
}

class _ProbeScreenState extends State<ProbeScreen> with WidgetsBindingObserver {
  late final _probe = widget.probe ?? Probe();
  final _scroll = ScrollController();
  Map<String, ScanCandidate> _candidates = {};
  StreamSubscription<List<ScanResult>>? _scanSubscription;
  String? _selectionId;
  bool _scanning = false;
  String? _scanError;
  String? _lastExportPath;
  bool _exporting = false;
  String? _journalError;
  IsoValue? _selectedIso;
  ExposureBias? _selectedBias;
  int _meterInterval = 8;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (lifecycle != null) didChangeAppLifecycleState(lifecycle);
    unawaited(_restoreExportPath());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _probe.setForeground(state == AppLifecycleState.resumed);
  }

  Future<void> _restoreExportPath() async {
    try {
      final path = await _probe.latestExportPath();
      if (mounted && _lastExportPath == null && path != null) {
        setState(() => _lastExportPath = path);
      }
    } catch (error, stack) {
      if (mounted) {
        _probe.traceError(
          'export_lookup_error',
          'Dernier export',
          error,
          stack,
        );
      }
    }
  }

  Future<void> _scan() async {
    if (_scanning || _probe.working || _probe.device != null) return;
    final found = <String, ScanCandidate>{};
    setState(() {
      _scanError = null;
      _scanning = true;
    });
    try {
      _scanSubscription = FlutterBluePlus.onScanResults.listen((results) {
        if (!mounted) return;
        for (final result in results) {
          final device = result.device;
          final id = device.remoteId.str;
          final candidate = found.putIfAbsent(id, () => ScanCandidate(device));
          final data = result.advertisementData;
          candidate.seeAdvertisement(result, pixiiUuid(3));
          if (!candidate.eligible) continue;
          final uuids = data.serviceUuids.map((uuid) => uuid.str).toList();
          _probe.trace(
            'pixii_advertisement',
            'Annonce · $id · ${data.advName} · ${result.rssi} dBm · ${uuids.join(', ')}',
            fields: {
              'remote_id': id,
              'advertised_name': data.advName,
              'platform_name': device.platformName,
              'service_uuids': uuids,
              'rssi': result.rssi,
              'advertises_bce3': data.serviceUuids.contains(pixiiUuid(3)),
              'pixii_name':
                  isPixiiName(data.advName) || isPixiiName(device.platformName),
            },
          );
        }
      }, onError: _reportScanError);
      await FlutterBluePlus.startScan(
        timeout: const Duration(seconds: 15),
        continuousUpdates: true,
        oneByOne: true,
        androidCheckLocationServices: false,
      );
      await FlutterBluePlus.isScanning.where((active) => !active).first;
      await FlutterBluePlus.stopScan();
    } catch (error, stack) {
      _reportScanError(error, stack);
    } finally {
      await _scanSubscription?.cancel();
      _scanSubscription = null;
    }
    if (!mounted) return;

    try {
      // Android ignores the service list. Confirm identity from name or
      // previously observed advertising, then discover GATT only on Connect.
      final system = await FlutterBluePlus.systemDevices([
        pixiiUuid(3),
      ]).timeout(const Duration(seconds: 5));
      for (final device in system) {
        final id = device.remoteId.str;
        final candidate = found.putIfAbsent(id, () => ScanCandidate(device));
        candidate.seeSystemDevice(device, _candidates[id]);
        if (candidate.eligible && mounted) {
          _probe.trace(
            'pixii_system_device',
            'GATT système · ${candidate.label}',
            fields: {'remote_id': id, 'name': candidate.name},
          );
        }
      }
    } catch (error, stack) {
      if (mounted) {
        _probe.traceError(
          'system_devices_error',
          'Inventaire GATT Android',
          error,
          stack,
        );
      }
    }
    if (!mounted) return;

    final selected = found.values.where((item) => item.eligible).toList()
      ..sort((a, b) => a.id.compareTo(b.id));
    setState(() {
      _candidates = {for (final item in selected) item.id: item};
      _selectionId = selected.length == 1
          ? selected.single.id
          : _candidates.containsKey(_selectionId)
          ? _selectionId
          : null;
      _scanning = false;
    });
    _probe.trace('scan_finished', '${selected.length} candidat(s) Pixii');
  }

  void _reportScanError(Object error, StackTrace stack) {
    if (!mounted) return;
    _probe.traceError('scan_error', 'Scan BLE', error, stack);
    setState(() => _scanError = '$error');
  }

  Future<void> _save({required bool copy, bool research = false}) async {
    if (!copy && _exporting) return;
    setState(() => _journalError = null);
    try {
      if (copy) {
        await Clipboard.setData(ClipboardData(text: _probe.jsonLines));
        _message('Résumé copié');
      } else {
        setState(() => _exporting = true);
        try {
          final result = research
              ? await _probe.exportCaptureDiagnostics()
              : await _probe.export();
          if (mounted && !research) {
            setState(() => _lastExportPath = result.path);
          }
          _message(
            research
                ? 'Journal de recherche privé exporté · ${result.events} événements'
                : 'Export vérifié · ${result.events} événement(s) · ${result.bytes} octets',
          );
        } finally {
          if (mounted) setState(() => _exporting = false);
        }
      }
    } catch (error, stack) {
      _probe.traceError(
        'journal_error',
        'Copie ou export du journal',
        error,
        stack,
      );
      if (mounted) setState(() => _journalError = '$error');
      _message('Journal indisponible · $error');
    }
  }

  Future<void> _copyExportPath(String path) async {
    try {
      await Clipboard.setData(ClipboardData(text: path));
      _message('Chemin copié');
    } catch (error, stack) {
      if (mounted) {
        setState(() => _journalError = '$error');
        _probe.traceError(
          'export_path_copy_error',
          'Copie du chemin',
          error,
          stack,
        );
      }
    }
  }

  void _message(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: SelectableText(message),
        duration: const Duration(seconds: 8),
      ),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_scanSubscription?.cancel());
    if (_scanning) unawaited(FlutterBluePlus.stopScan());
    _scroll.dispose();
    if (widget.probe == null) _probe.dispose();
    super.dispose();
  }

  Widget _commandButton(ProbeCommand command) {
    final button = FilledButton.tonal(
      onPressed: () => _probe.enqueue(command),
      child: Text(command.label),
    );
    return command == ProbeCommand.ping
        ? ActionTouchTolerance(child: button)
        : button;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _probe,
    builder: (context, child) {
      final rows = _probe.log;
      final canSelect = !_scanning && !_probe.working && _probe.device == null;
      final exportPath = _lastExportPath;
      final canSend = _probe.canSendCommand;
      final iso = _probe.iso;
      return Scaffold(
        appBar: AppBar(title: const Text(appDisplayName)),
        body: SafeArea(
          child: CustomScrollView(
            controller: _scroll,
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          OutlinedButton(
                            onPressed: canSelect && !_scanning ? _scan : null,
                            child: Text(
                              _scanning ? 'Scan en cours…' : 'Scanner',
                            ),
                          ),
                          ActionTouchTolerance(
                            child: FilledButton(
                              onPressed: canSelect
                                  ? () => _probe.connect(
                                      _candidates[_selectionId]?.device,
                                    )
                                  : null,
                              child: const Text('Connecter'),
                            ),
                          ),
                          OutlinedButton(
                            onPressed: _probe.device == null || _probe.working
                                ? null
                                : _probe.disconnect,
                            child: const Text('Déconnecter'),
                          ),
                        ],
                      ),
                      if (_scanError != null) Text(_scanError!),
                      if (_candidates.isNotEmpty)
                        DropdownButton<String>(
                          isExpanded: true,
                          value: _selectionId,
                          hint: const Text('Sélectionner le Pixii'),
                          onChanged: canSelect
                              ? (id) => setState(() => _selectionId = id)
                              : null,
                          items: [
                            for (final candidate in _candidates.values)
                              DropdownMenuItem(
                                value: candidate.id,
                                child: Text(
                                  candidate.label,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                        ),
                      const SizedBox(height: 12),
                      Text(
                        _probe.status,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text(
                        'IPv4 BCE4 · ${_probe.addresses.reading(IpSource.bce4)?.address ?? '—'}\n'
                        'IPv4 Status · ${_probe.addresses.reading(IpSource.status)?.address ?? '—'}\n'
                        'IPv4 effective · ${_probe.ip ?? '—'} '
                        '(${switch (_probe.addresses.effective?.source) {
                          IpSource.bce4 => 'BCE4',
                          IpSource.status => 'Status',
                          null => '—',
                        }})\n'
                        'Dernier Ping HTTP · ${_probe.addresses.lastPing?.result ?? '—'}'
                        '${_probe.addresses.lastPing == null ? '' : ' · ${_probe.addresses.lastPing!.address}'}\n'
                        'État BCE5 · ${_probe.cameraState ?? '—'}',
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final command in ProbeCommand.values)
                            if (command != ProbeCommand.fasthist &&
                                command != ProbeCommand.capture)
                              _commandButton(command),
                        ],
                      ),
                      if (_probe.pending > 0)
                        Text(
                          'Commandes en cours ou en file · ${_probe.pending}',
                        ),
                      const Divider(height: 32),
                      Text(
                        'Pilotage ISO',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text(
                        'Dernier ISO reçu · ${iso.lastReceived ?? '—'}'
                        '${iso.lastSource == null ? '' : ' (${iso.lastSource})'}',
                      ),
                      DropdownButton<IsoValue>(
                        value: _selectedIso,
                        hint: const Text('Choisir une valeur ISO'),
                        onChanged: (value) =>
                            setState(() => _selectedIso = value),
                        items: [
                          for (final value in IsoValue.values)
                            DropdownMenuItem(
                              value: value,
                              child: Text('${value.number}'),
                            ),
                        ],
                      ),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          FilledButton.tonal(
                            onPressed: canSend && _selectedIso != null
                                ? () => _probe.enqueueIso(_selectedIso!)
                                : null,
                            child: const Text('Envoyer ISO'),
                          ),
                          OutlinedButton(
                            onPressed: () =>
                                _probe.enqueue(ProbeCommand.settingsSync),
                            child: const Text('Relire les réglages'),
                          ),
                        ],
                      ),
                      Text('ISO demandé · ${iso.requested ?? '—'}'),
                      Text('Réponse ATT · ${iso.attReceived ? 'reçue' : '—'}'),
                      Text('Signal BCE6 · ${iso.signal ?? '—'}'),
                      Text(
                        'ISO relu par settings sync · ${iso.readBack ?? '—'}',
                      ),
                      const Divider(height: 32),
                      Text(
                        'Correction d’exposition',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      DropdownButton<ExposureBias>(
                        value: _selectedBias,
                        hint: const Text('Choisir une correction EV'),
                        onChanged: (value) =>
                            setState(() => _selectedBias = value),
                        items: [
                          for (final value in ExposureBias.values)
                            DropdownMenuItem(
                              value: value,
                              child: Text('${value.wire} EV'),
                            ),
                        ],
                      ),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          FilledButton.tonal(
                            onPressed: canSend && _selectedBias != null
                                ? () => _probe.enqueueBias(_selectedBias!)
                                : null,
                            child: const Text('Envoyer EV'),
                          ),
                          OutlinedButton(
                            onPressed: canSend
                                ? () => _probe.enqueueBias(ExposureBias.zero)
                                : null,
                            child: const Text('Remettre à zéro'),
                          ),
                          OutlinedButton(
                            onPressed: () =>
                                _probe.enqueue(ProbeCommand.settingsSync),
                            child: const Text('Confirmer par settings sync'),
                          ),
                        ],
                      ),
                      Text(
                        'Correction demandée · ${_probe.bias.requested?.wire ?? '—'}',
                      ),
                      Text(
                        'Réponse ATT · ${_probe.bias.attReceived ? 'reçue' : '—'}',
                      ),
                      Text('Signal BCE6 · ${_probe.bias.signal ?? '—'}'),
                      Text(
                        'Bias reçu hors relecture · ${_probe.bias.notificationValue ?? '—'}',
                      ),
                      Text(
                        'Bias relu par settings sync · ${_probe.bias.readBack ?? '—'}',
                      ),
                      const Divider(height: 32),
                      Text(
                        'Posemètre',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: FilledButton.tonal(
                          onPressed: () =>
                              _probe.enqueue(ProbeCommand.fasthist),
                          child: const Text('Activer le posemètre'),
                        ),
                      ),
                      Text('État BCE5 · ${_probe.cameraState ?? '—'}'),
                      Text(
                        'ISO effectif reçu · ${_probe.iso.lastReceived ?? '—'}',
                      ),
                      Text(
                        'Correction settings.bias · ${_probe.bias.lastReceived ?? '—'} EV',
                      ),
                      Text(
                        'Notifications BLE depuis la connexion · ${_probe.notifications}',
                      ),
                      Text(
                        'Commandes fasthist depuis la connexion · ${_probe.fasthistWrites}',
                      ),
                      Text(
                        'Trames live reçues par notification · ${_probe.meter.count}',
                      ),
                      if (_probe.meter.initial case final initial?)
                        Text(
                          'Lecture initiale BCE8, potentiellement résiduelle · ${_liveValues(initial)}',
                        ),
                      if (_probe.meter.latest case final reading?) ...[
                        Text(
                          'Dernière notification BCE8 · ${_probe.meter.latestAt!.toLocal().toIso8601String()}',
                        ),
                        _LiveAge(age: () => _probe.liveAge),
                        Text(_liveValues(reading)),
                        _ExposureScale(value: reading.exposure),
                      ] else
                        const Text('Aucune mesure dynamique reçue.'),
                      const Divider(height: 32),
                      Text(
                        'Posemètre continu expérimental',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Wrap(
                        spacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          DropdownButton<int>(
                            value: _meterInterval,
                            onChanged:
                                _probe.continuous.running ||
                                    _probe.liveCapture.busy
                                ? null
                                : (seconds) {
                                    if (seconds != null) {
                                      setState(() => _meterInterval = seconds);
                                    }
                                  },
                            items: [
                              for (final seconds in ContinuousMeter.intervals)
                                DropdownMenuItem(
                                  value: seconds,
                                  child: Text('Intervalle $seconds s'),
                                ),
                            ],
                          ),
                          FilledButton.tonal(
                            onPressed:
                                _probe.canStartContinuous &&
                                    !_probe.liveCapture.busy &&
                                    !_probe.continuous.running
                                ? () => _probe.startContinuous(_meterInterval)
                                : null,
                            child: const Text('Démarrer'),
                          ),
                          OutlinedButton(
                            onPressed: _probe.continuous.running
                                ? () => _probe.continuous.stop('manual')
                                : null,
                            child: const Text('Arrêter'),
                          ),
                        ],
                      ),
                      Text(
                        'Temps écoulé · ${_probe.continuous.elapsed.inSeconds} s',
                      ),
                      if (_probe.continuous.running)
                        Text(
                          'Avant l’arrêt automatique · ${(_probe.continuous.remaining.inMilliseconds + 999) ~/ 1000} s',
                        ),
                      Text(
                        'Commandes fasthist de l’expérience · ${_probe.continuous.writes}',
                      ),
                      Text(
                        'Trames live pendant l’expérience · ${_probe.continuous.liveFrames}',
                      ),
                      const Divider(height: 32),
                      LiveViewPanel(probe: _probe),
                      const Divider(height: 32),
                      PhotoPanel(probe: _probe),
                      const Divider(height: 32),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Journal · ${rows.length}',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                          ),
                          IconButton(
                            tooltip: 'Aller au dernier événement',
                            onPressed: rows.isEmpty
                                ? null
                                : () => _scroll.jumpTo(
                                    _scroll.position.maxScrollExtent,
                                  ),
                            icon: const Icon(Icons.vertical_align_bottom),
                          ),
                        ],
                      ),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          OutlinedButton(
                            onPressed: rows.isEmpty || _exporting
                                ? null
                                : () => _save(copy: false),
                            child: Text(
                              _exporting
                                  ? 'Export en cours…'
                                  : 'Exporter le résumé',
                            ),
                          ),
                          OutlinedButton(
                            onPressed: rows.isEmpty
                                ? null
                                : () => _save(copy: true),
                            child: const Text('Copier le résumé'),
                          ),
                          if (_probe.captureDiagnostics.enabled)
                            OutlinedButton(
                              onPressed: _exporting
                                  ? null
                                  : () => _save(copy: false, research: true),
                              child: const Text(
                                'Exporter le journal de recherche privé',
                              ),
                            ),
                          if (exportPath != null)
                            OutlinedButton(
                              onPressed: () => _copyExportPath(exportPath),
                              child: const Text('Copier le chemin'),
                            ),
                        ],
                      ),
                      if (exportPath != null) SelectableText(exportPath),
                      if (_journalError != null)
                        SelectableText('Erreur de journal · $_journalError'),
                    ],
                  ),
                ),
              ),
              SliverList.builder(
                itemCount: rows.length,
                itemBuilder: (context, index) {
                  final row = rows[index];
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                    child: SelectableText(
                      '${row['timestamp']} · ${row['direction']} · ${row['event']}\n'
                      '${row['message'] ?? jsonEncode(row)}'
                      '${row['stack_trace'] == null ? '' : '\n${row['stack_trace']}'}',
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 11,
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      );
    },
  );
}

String _liveValues(LiveReading value) =>
    'speed brut ${value.speed ?? '—'} · ISO ${value.iso ?? '—'} · '
    'exp ${value.exp ?? '—'} · program ${value.program ?? '—'} · '
    'orientation ${value.orientation ?? '—'}';

class _LiveAge extends StatefulWidget {
  const _LiveAge({required this.age});
  final Duration? Function() age;

  @override
  State<_LiveAge> createState() => _LiveAgeState();
}

class _LiveAgeState extends State<_LiveAge> {
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final age = widget.age();
    final freshness = measurementFreshness(age);
    return Row(
      children: [
        Icon(
          freshness == MeasurementFreshness.recent
              ? Icons.circle
              : Icons.schedule,
          size: 14,
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(switch (freshness) {
            MeasurementFreshness.none => 'Aucune mesure reçue',
            MeasurementFreshness.recent =>
              'Mesure récente · ${age!.inSeconds} s',
            MeasurementFreshness.stale =>
              'Mesure ancienne, dernière valeur conservée · ${age!.inSeconds} s',
          }),
        ),
      ],
    );
  }
}

class _ExposureScale extends StatelessWidget {
  const _ExposureScale({required this.value});
  final double? value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final position = value?.clamp(-3.0, 3.0).toDouble();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Mesure live.exp (EV)'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: SizedBox(
            height: 24,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Divider(color: theme.colorScheme.outline),
                for (var tick = -3; tick <= 3; tick++)
                  Align(
                    alignment: Alignment(tick / 3, 0),
                    child: Container(
                      width: 1,
                      height: 10,
                      color: theme.colorScheme.outline,
                    ),
                  ),
                if (position != null)
                  Align(
                    alignment: Alignment(position / 3, 0),
                    child: Icon(
                      Icons.circle,
                      size: 12,
                      color: theme.colorScheme.primary,
                    ),
                  ),
              ],
            ),
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [for (var tick = -3; tick <= 3; tick++) Text('$tick')],
        ),
      ],
    );
  }
}
