import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rangefinderlab/main.dart';
import 'package:rangefinderlab/probe.dart';

class _Characteristic extends BluetoothCharacteristic {
  _Characteristic(DeviceIdentifier id, this.suffix)
    : super(
        remoteId: id,
        serviceUuid: pixiiUuid(3),
        characteristicUuid: pixiiUuid(suffix),
      );

  final int suffix;
  final received = StreamController<List<int>>.broadcast(sync: true);
  final writes = <({List<int> bytes, bool withoutResponse})>[];

  @override
  CharacteristicProperties get properties => CharacteristicProperties(
    read: true,
    write: suffix == 7,
    notify: suffix != 7,
  );

  @override
  bool get isNotifying => true;

  @override
  Stream<List<int>> get onValueReceived => received.stream;

  @override
  Future<bool> setNotifyValue(
    bool notify, {
    int timeout = 15,
    bool forceIndications = false,
  }) async => notify;

  @override
  Future<List<int>> read({int timeout = 15}) async => switch (suffix) {
    4 => [0, 0, 0, 0],
    5 => [2],
    _ => [],
  };

  @override
  Future<void> write(
    List<int> value, {
    bool withoutResponse = false,
    bool allowLongWrite = false,
    int timeout = 15,
  }) async {
    writes.add((bytes: value, withoutResponse: withoutResponse));
  }
}

class _Service implements BluetoothService {
  _Service(DeviceIdentifier id)
    : characteristics = [
        for (var suffix = 4; suffix <= 8; suffix++) _Characteristic(id, suffix),
      ];

  @override
  final List<_Characteristic> characteristics;

  @override
  Guid get uuid => pixiiUuid(3);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Device extends BluetoothDevice {
  _Device() : super.fromId('02:00:00:00:00:05');

  late final service = _Service(remoteId);
  final connectionEvents = StreamController<BluetoothConnectionState>.broadcast();
  _Characteristic characteristic(int suffix) =>
      service.characteristics[suffix - 4];

  @override
  Stream<BluetoothConnectionState> get connectionState => connectionEvents.stream;

  @override
  Future<void> connect({
    Duration timeout = const Duration(seconds: 35),
    int? mtu = 512,
    bool autoConnect = false,
  }) async {}

  @override
  Future<List<BluetoothService>> discoverServices({
    bool subscribeToServicesChanged = true,
    int timeout = 15,
  }) async => [service];

  @override
  Future<void> disconnect({
    int timeout = 35,
    bool queue = true,
    int androidDelay = 2000,
  }) async {}
}

void main() {
  testWidgets('Status journalise un rejet, puis écrit status NUL sur BCE7', (
    tester,
  ) async {
    final probe = Probe();
    final device = _Device();
    final directory = Directory.systemTemp.createTempSync('pixii-status-test');
    const channel = MethodChannel('plugins.flutter.io/path_provider');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (_) async => directory.path);
    addTearDown(() async {
      messenger.setMockMethodCallHandler(channel, null);
      directory.deleteSync(recursive: true);
      probe.dispose();
      await device.connectionEvents.close();
      for (final characteristic in device.service.characteristics) {
        await characteristic.received.close();
      }
    });

    await tester.pumpWidget(MaterialApp(home: ProbeScreen(probe: probe)));
    final button = find.widgetWithText(FilledButton, 'Status');
    await tester.ensureVisible(button);
    await tester.tap(button);
    expect(probe.log.map((row) => row['event']), [
      'command_pressed',
      'command_rejected',
    ]);
    expect(probe.log.last['reason'], 'gatt_not_ready');
    expect(device.characteristic(7).writes, isEmpty);

    await probe.connect(device);
    await tester.pump();
    expect(probe.ready, isTrue);
    await tester.ensureVisible(button);

    device.characteristic(6).received.add(ascii.encode('WAIT\x00'));
    await tester.tap(button);
    expect(probe.log.last['event'], 'queue_paused');
    expect(probe.log.last['reason'], 'bce6_wait');
    expect(probe.log.last['commands'], ['status']);
    expect(device.characteristic(7).writes, isEmpty);

    device.characteristic(6).received.add(ascii.encode('ACK\x00'));
    final offset = probe.log.length;
    await tester.tap(button);
    final write = device.characteristic(7).writes.single;
    expect(write.bytes, ascii.encode('status\x00'));
    expect(write.withoutResponse, isFalse);
    expect(probe.log.skip(offset).map((row) => row['event']), [
      'command_pressed',
      'command_queued',
      'write_request',
      'att_write_response',
    ]);
    device
        .characteristic(8)
        .received
        .add(ascii.encode('{"status":{"ip_address":"10.231.0.5"}}\x00'));
    await tester.pump();
    expect(probe.ip, '10.231.0.5');
    expect(find.textContaining('IPv4 Status · 10.231.0.5'), findsOneWidget);
    for (var index = 0; index < 7; index++) {
      await tester.tap(button);
    }
    expect(probe.pending, 8);
    await tester.tap(button);
    expect(probe.log.last['event'], 'command_rejected');
    expect(probe.log.last['reason'], 'queue_full');
    expect(device.characteristic(7).writes, hasLength(1));

    await tester.runAsync(
      () => probe.disconnect().timeout(const Duration(seconds: 2)),
    );
    final cancelled = probe.log.singleWhere(
      (event) => event['event'] == 'commands_cancelled',
    );
    expect(cancelled['commands'], List.filled(7, 'status'));
    await tester.pump(const Duration(milliseconds: 50));
  });
}
