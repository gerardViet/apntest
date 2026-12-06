import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:rangefinderlab/exposure.dart';
import 'package:rangefinderlab/protocol.dart';

void main() {
  test('les corrections produisent du ASCII canonique suivi de NUL', () {
    expect(ExposureBias.values.map((value) => value.wire), [
      '-2',
      '-1.5',
      '-1',
      '-0.5',
      '0',
      '0.5',
      '1',
      '1.5',
      '2',
    ]);
    for (final value in ExposureBias.values) {
      expect(commandFragments(value.command).single, [
        ...ascii.encode('settings bias ${value.wire}'),
        0,
      ]);
    }
  });

  test('le retour bias et la relecture restent distincts de live.exp', () {
    final pilot = BiasPilot()..begin(ExposureBias.plus05);
    pilot.receive({
      'live': {'exp': '0.5'},
    }, settingsSync: false);
    expect(pilot.notificationValue, isNull);
    pilot.receive({
      'settings': {'bias': 0.5},
    }, settingsSync: false);
    expect(pilot.notificationValue, 0.5);
    expect(pilot.readBack, isNull);
    pilot.receive({
      'settings': {'bias': 0},
    }, settingsSync: true);
    expect(pilot.readBack, 0);
    expect(pilot.notificationValue, 0.5);
  });

  test('lecture initiale et notification live fragmentée sont indépendantes', () {
    const payload =
        '{"live":{"speed":"v","iso":"320","exp":"-0.50","program":3,"orientation":1}}';
    final bytes = [...utf8.encode(payload), 0];
    final meter = LiveMeter()..receiveSnapshot(bytes);
    expect(meter.initial?.speed, 'v');
    expect(meter.latest, isNull);
    expect(meter.count, 0);
    final assembler = Bce8Assembler();
    expect(assembler.add(bytes.take(20).toList()), isEmpty);
    final value = assembler.add(bytes.skip(20).toList()).single['value'];
    final time = DateTime.utc(2026);
    const elapsed = Duration(seconds: 3);
    meter.receiveNotification(value, time, elapsed);
    meter.receiveNotification(
      {
        'settings': {'bias': 0},
      },
      time,
      elapsed,
    );
    expect(meter.count, 1);
    expect(meter.latestAt, time);
    expect(meter.latestElapsed, elapsed);
    expect(meter.latest?.speed, 'v');
    expect(meter.latest?.iso, '320');
    expect(meter.latest?.exposure, -0.5);
    expect(meter.latest?.program, 3);
    expect(meter.latest?.orientation, 1);
  });

  test('ignore les lectures tronquées et les mesures non finies', () {
    final meter = LiveMeter()
      ..receiveSnapshot(utf8.encode('{"live":{"speed":"6"}}'));
    expect(meter.initial, isNull);
    expect(
      LiveReading.decode({
        'live': {'exp': 'Infinity'},
      })?.exposure,
      isNull,
    );
  });
}
