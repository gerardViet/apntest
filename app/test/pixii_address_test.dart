import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:rangefinderlab/pixii_address.dart';

Map<String, Object> status(String ip) => {
  'status': {'ip_address': ip, 'wpa_state': 'COMPLETED'},
};

void main() {
  late List<String> events;
  late PixiiAddress addresses;

  setUp(() {
    events = [];
    addresses = PixiiAddress(log: (event, _) => events.add(event));
  });

  test('Status prend le relais et survit à un nouveau zéro BCE4', () {
    addresses.receiveBce4([0, 0, 0, 0]);
    addresses.receiveJson(status('10.231.0.5'));
    final selected = addresses.effective!;
    expect(selected.source, IpSource.status);
    expect(selected.address, '10.231.0.5');
    addresses.receiveBce4([0, 0, 0, 0]);
    expect(addresses.reading(IpSource.bce4)?.address, '0.0.0.0');
    expect(addresses.effective, selected);
  });

  test('BCE4 valide survit à Status non local et à BCE4 nul', () {
    addresses.receiveBce4([10, 0, 0, 7]);
    addresses.receiveJson(status('8.8.8.8'));
    addresses.receiveBce4([0, 0, 0, 0]);
    expect(addresses.effective?.address, '10.0.0.7');
    expect(addresses.effective?.source, IpSource.bce4);
    expect(addresses.reading(IpSource.status)?.address, '8.8.8.8');
  });

  test('seul le chemin imbriqué et une adresse locale sont acceptés', () async {
    addresses.receiveJson({'ip_address': '10.0.0.7'});
    addresses.receiveJson(status('0.0.0.0'));
    addresses.receiveBce4([10, 0, 0]);
    expect(addresses.effective, isNull);
    await expectLater(addresses.pingEffective(), throwsStateError);
  });

  test('conflit : BCE4 inaccessible, Status vérifié avant bascule', () async {
    final checked = <String>[];
    final result = Completer<void>();
    addresses = PixiiAddress(
      log: (event, _) => events.add(event),
      ping: (address) async {
        checked.add(address);
        if (address == '10.0.0.7') throw StateError('inaccessible');
        await result.future;
      },
    );
    addresses.receiveBce4([10, 0, 0, 7]);
    addresses.receiveJson(status('10.0.0.8'));
    expect(addresses.effective, isNull);
    expect(events, contains('ipv4_conflict'));
    result.complete();
    await Future<void>.delayed(Duration.zero);
    expect(checked, ['10.0.0.7', '10.0.0.8']);
    expect(addresses.effective?.address, '10.0.0.8');
    expect(addresses.lastPing?.result, 'HTTP 200');
  });

  test('le Ping de la connexion précédente est ignoré', () async {
    final result = Completer<void>();
    addresses = PixiiAddress(log: (_, _) {}, ping: (_) => result.future);
    addresses.receiveBce4([10, 0, 0, 7]);
    addresses.receiveJson(status('10.0.0.8'));
    addresses.reset();
    expect(addresses.reading(IpSource.bce4), isNull);
    expect(addresses.reading(IpSource.status), isNull);
    expect(addresses.effective, isNull);
    addresses.receiveJson(status('10.0.0.9'));
    result.complete();
    await Future<void>.delayed(Duration.zero);
    expect(addresses.effective?.address, '10.0.0.9');
    expect(addresses.lastPing, isNull);
  });
}
