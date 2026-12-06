import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:rangefinderlab/iso_pilot.dart';
import 'package:rangefinderlab/protocol.dart';

void main() {
  test(
    'les six valeurs produisent uniquement une commande ISO ASCII avec NUL',
    () {
      expect(IsoValue.values.map((value) => value.number), [
        100,
        200,
        320,
        400,
        640,
        800,
      ]);
      for (final value in IsoValue.values) {
        expect(commandFragments(value.command).single, [
          ...ascii.encode('settings iso ${value.number}'),
          0,
        ]);
      }
    },
  );

  test('la demande, les signaux et la relecture sont indépendants', () {
    final pilot = IsoPilot()..begin(IsoValue.iso400);
    pilot.attReceived = true;
    pilot.signal = 'ACK';
    expect(pilot.requested, 400);
    expect(pilot.readBack, isNull);
    expect(
      pilot.receive({
        'live': {'iso': '640'},
      }, settingsSync: true),
      isNull,
    );
    expect(pilot.lastReceived, 640);
    expect(
      pilot.receive({
        'settings': {'iso': 320},
      }, settingsSync: false),
      isNull,
    );
    expect(pilot.lastReceived, 320);
    expect(
      pilot.receive({
        'settings': {'iso': 200},
      }, settingsSync: true),
      200,
    );
    expect(pilot.readBack, 200);
    expect(pilot.requested, 400);
    pilot.begin(IsoValue.iso800);
    expect(pilot.lastReceived, 200);
    expect(pilot.readBack, isNull);
    expect(pilot.signal, isNull);
    expect(pilot.attReceived, isFalse);
  });
}
