import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rangefinderlab/probe.dart';
import 'package:rangefinderlab/scan_candidate.dart';

ScanResult announcement(
  BluetoothDevice device,
  String name,
  List<Guid> uuids,
) => ScanResult(
  device: device,
  advertisementData: AdvertisementData(
    advName: name,
    txPowerLevel: null,
    appearance: null,
    connectable: true,
    manufacturerData: {},
    serviceData: {},
    serviceUuids: uuids,
  ),
  rssi: -45,
  timeStamp: DateTime(2026),
);

void main() {
  final device = BluetoothDevice.fromId('02:00:00:00:00:01');
  final service = pixiiUuid(3);

  test('distingue nom Pixii et UUID annoncé pour la même adresse', () {
    final candidate = ScanCandidate(device);
    candidate.seeAdvertisement(announcement(device, 'Pixiiland', []), service);
    expect(candidate.eligible, isFalse);
    candidate.seeAdvertisement(announcement(device, '', [service]), service);
    expect(candidate.advertisedBce3, isTrue);
    expect(candidate.pixiiName, isFalse);
    candidate.seeAdvertisement(
      announcement(device, ' pIxIi-Max ', []),
      service,
    );
    expect(candidate.advertisedBce3, isTrue);
    expect(candidate.pixiiName, isTrue);
    expect(candidate.id, device.remoteId.str);
  });

  test('une connexion Android seule ne suffit pas à identifier un Pixii', () {
    final candidate = ScanCandidate(device)..seeSystemDevice(device, null);
    expect(candidate.systemConnected, isTrue);
    expect(candidate.eligible, isFalse);

    final previous = ScanCandidate(device);
    previous.seeAdvertisement(announcement(device, '', [service]), service);
    candidate.seeSystemDevice(device, previous);
    expect(candidate.eligible, isTrue);
    expect(candidate.rssi, isNull);
  });
}
