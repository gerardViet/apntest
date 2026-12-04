import 'package:flutter_blue_plus/flutter_blue_plus.dart';

bool isPixiiName(String name) =>
    RegExp(r'^pixii(?:$|[\s_-])', caseSensitive: false).hasMatch(name.trim());

class ScanCandidate {
  ScanCandidate(this.device);

  BluetoothDevice device;
  bool advertisedBce3 = false;
  bool pixiiName = false;
  bool systemConnected = false;
  String name = '';
  int? rssi;

  String get id => device.remoteId.str;
  bool get eligible => advertisedBce3 || pixiiName;

  void seeAdvertisement(ScanResult result, Guid service) {
    device = result.device;
    advertisedBce3 |= result.advertisementData.serviceUuids.contains(service);
    final advertised = result.advertisementData.advName;
    final platform = device.platformName;
    pixiiName |= isPixiiName(advertised) || isPixiiName(platform);
    if (advertised.isNotEmpty) {
      name = advertised;
    } else if (name.isEmpty) {
      name = platform;
    }
    rssi = result.rssi;
  }

  void seeSystemDevice(BluetoothDevice connected, ScanCandidate? previous) {
    device = connected;
    systemConnected = true;
    advertisedBce3 |= previous?.advertisedBce3 ?? false;
    pixiiName |=
        isPixiiName(connected.platformName) || (previous?.pixiiName ?? false);
    if (name.isEmpty) {
      name = connected.platformName.isEmpty
          ? previous?.name ?? ''
          : connected.platformName;
    }
  }

  String get label => [
    name.isEmpty ? 'Sans nom' : name,
    if (advertisedBce3) 'BCE3 vu en annonce',
    if (pixiiName) 'Nom Pixii',
    if (systemConnected) 'Connecté au système',
    id,
    if (rssi != null) '$rssi dBm',
  ].join(' · ');
}
