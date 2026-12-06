import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:rangefinderlab/protocol.dart';

void main() {
  test('seules les neuf commandes prévues sont exposées', () {
    expect(ProbeCommand.values.map((command) => command.wire), [
      'ping',
      'status',
      'sysconfig',
      'settings sync',
      'appstate active',
      'appstate background',
      'settings profiles',
      'fasthist',
      'capture',
    ]);
    expect(
      commandFragments(ProbeCommand.appstateBackground.wire).single.length,
      20,
    );
  });

  test('distingue la synchronisation, les profils et la télémétrie', () {
    final full = {
      'settings': {'iso': 160},
    };
    final profiles = {
      'settings': {
        'profiles': ['Standard'],
      },
    };
    final profile = {
      'settings': {'profile': 'Standard'},
    };
    expect(ProbeCommand.settingsSync.matchesJson(full), isTrue);
    expect(ProbeCommand.settingsSync.matchesJson(profiles), isFalse);
    expect(ProbeCommand.settingsSync.matchesJson(profile), isFalse);
    expect(
      ProbeCommand.settingsSync.matchesJson({
        'live': {'iso': 160},
      }),
      isFalse,
    );
    expect(ProbeCommand.settingsProfiles.matchesJson(full), isFalse);
    expect(ProbeCommand.settingsProfiles.matchesJson(profiles), isTrue);
    expect(ProbeCommand.appstateActive.expectsJson, isFalse);
    expect(ProbeCommand.appstateBackground.expectsJson, isFalse);
  });

  test('les commandes sont transmises en ASCII avec NUL', () {
    for (final command in ProbeCommand.values) {
      expect(commandFragments(command.wire), [
        [...ascii.encode(command.wire), 0],
      ]);
    }
  });

  test('une commande de 20 octets impose un fragment NUL séparé', () {
    expect(commandFragments('a' * 20).map((bytes) => bytes.length), [20, 1]);
    final parts = commandFragments('b' * 42);
    expect(parts.map((bytes) => bytes.length), [20, 20, 3]);
    expect(parts.expand((part) => part), [...ascii.encode('b' * 42), 0]);
  });

  test(
    'rejette la chaîne vide, le NUL incorporé et les caractères non ASCII',
    () {
      for (final command in ['', 'ping\x00status', 'é']) {
        expect(() => commandFragments(command), throwsArgumentError);
      }
    },
  );

  test('réassemble même au milieu d’un caractère UTF-8', () {
    final parser = Bce8Assembler();
    final bytes = utf8.encode('{"label":"é"}\x00');
    final split = bytes.indexOf(0xc3) + 1;
    expect(parser.add(bytes.sublist(0, split)), isEmpty);
    expect(parser.pending, isTrue);
    expect(parser.add(bytes.sublist(split)).single['value'], {'label': 'é'});
    expect(parser.pending, isFalse);
  });

  test('distingue JSON invalide et deux trames valides contiguës', () {
    final parser = Bce8Assembler();
    final output = parser.add(utf8.encode('{\x00{}\x00[]\x00')).toList();
    expect(output.map((event) => event['status']), [
      'invalid',
      'decoded',
      'decoded',
    ]);
  });

  test('rejette l’UTF-8 invalide sans perdre la trame suivante', () {
    final output = Bce8Assembler().add([255, 0, 49, 0]).toList();
    expect(output.map((event) => event['status']), ['invalid', 'decoded']);
  });

  test('abandonne les trames surdimensionnées et reprend au prochain NUL', () {
    final parser = Bce8Assembler(maxBytes: 2);
    expect(parser.add([1, 2, 3]).single['status'], 'too_large');
    expect(parser.bufferedBytes, 0);
    final output = parser.add([4, 0, 123, 125, 0]).toList();
    expect(output.map((event) => event['status']), [
      'resynchronized',
      'decoded',
    ]);
  });

  test('ignore la fin d’une trame abandonnée après expiration', () {
    final parser = Bce8Assembler();
    expect(parser.add([123]), isEmpty);
    parser.discardPartial();
    expect(parser.add([125, 0]).single['status'], 'resynchronized');
    expect(parser.add([49, 0]).single['value'], 1);
  });

  test('BCE6 décode ACK et WAIT avec résidus, photo sans NUL et inconnu', () {
    expect(decodeBce6([...ascii.encode('ACK'), 0, 255])['kind'], 'ACK');
    expect(decodeBce6([...ascii.encode('WAIT'), 0, 35])['kind'], 'WAIT');
    expect(decodeBce6(ascii.encode('P1234567.DNG')), {
      'kind': 'photo',
      'text': 'P1234567.DNG',
    });
    expect(decodeBce6(ascii.encode('ACKX'))['kind'], 'unknown');
    expect(decodeBce6([])['kind'], 'unknown');
  });
}
