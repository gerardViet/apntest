import 'dart:async';

import 'pixii_http.dart';

enum IpSource { bce4, status }

typedef IpReading = ({String? address, IpSource source, DateTime at});
typedef HttpPing = ({String address, DateTime at, String result});

class PixiiAddress {
  PixiiAddress({required this.log, Future<void> Function(String) ping = _ping})
    : _sendPing = ping;

  final void Function(String, Map<String, Object?>) log;
  final Future<void> Function(String) _sendPing;
  final _raw = <IpSource, IpReading>{};
  final _valid = <IpSource, String>{};
  IpReading? _effective;
  HttpPing? _lastPing;
  bool _failedConflict = false;
  int _revision = 0;
  int _session = 0;

  IpReading? reading(IpSource source) => _raw[source];
  IpReading? get effective => _effective;
  HttpPing? get lastPing => _lastPing;

  void reset() {
    _revision++;
    _failedConflict = false;
    _session++;
    _raw.clear();
    _valid.clear();
    _lastPing = null;
    _select(null);
  }

  void receiveBce4(List<int> bytes) =>
      _observe(IpSource.bce4, bytes.length == 4 ? bytes.join('.') : null);

  void receiveJson(Object? value) {
    final status = value is Map ? value['status'] : null;
    if (status is! Map) return;
    final ip = status['ip_address'];
    _observe(IpSource.status, ip is String ? ip : null);
  }

  void _observe(IpSource source, String? address) {
    final at = DateTime.now().toUtc();
    _raw[source] = (address: address, source: source, at: at);
    final valid = _isLocal(address);
    final changed = valid && _valid[source] != address;
    if (changed) _valid[source] = address!;
    log('ipv4_observed', {
      'source': source.name,
      'ip': address,
      'observed_at': at.toIso8601String(),
      'valid_local': valid,
    });
    if (!changed && !(valid && _failedConflict)) return;
    _failedConflict = false;

    final revision = ++_revision;
    final bce4 = _valid[IpSource.bce4];
    final status = _valid[IpSource.status];
    if (bce4 != null && status != null && bce4 != status) {
      _select(null);
      log('ipv4_conflict', {'bce4': bce4, 'status': status});
      unawaited(_resolveConflict(revision, bce4, status));
    } else {
      _select(bce4 != null ? IpSource.bce4 : IpSource.status);
    }
  }

  Future<void> _resolveConflict(
    int revision,
    String bce4,
    String status,
  ) async {
    for (final (source, address) in [
      (IpSource.bce4, bce4),
      (IpSource.status, status),
    ]) {
      if (_revision != revision) return;
      final error = await _check(address);
      if (_revision != revision) return;
      _recordPing(address, error);
      if (error == null) {
        _select(source);
        return;
      }
    }
    _failedConflict = true;
  }

  Future<void> pingEffective() async {
    final selected = _effective;
    final address = selected?.address;
    if (address == null) throw StateError('IPv4 effective indisponible');
    final session = _session;
    final error = await _check(address);
    if (_session != session || _effective != selected) {
      throw StateError('Adresse effective modifiée pendant le Ping HTTP');
    }
    _recordPing(address, error);
    if (error != null) throw error;
  }

  void _select(IpSource? source) {
    final address = _valid[source];
    if (_effective?.address == address && _effective?.source == source) return;
    final previous = _effective;
    final at = DateTime.now().toUtc();
    _effective = source == null
        ? null
        : (address: address, source: source, at: at);
    log('ipv4_effective', {
      'previous_ip': previous?.address,
      'ip': address,
      'source': source?.name,
      'selected_at': at.toIso8601String(),
    });
  }

  Future<Object?> _check(String address) async {
    try {
      await _sendPing(address);
      return null;
    } catch (error) {
      return error;
    }
  }

  void _recordPing(String address, Object? error) {
    final at = DateTime.now().toUtc();
    final result = error == null ? 'HTTP 200' : 'Échec · $error';
    _lastPing = (address: address, at: at, result: result);
    log('http_ping_result', {
      'ip': address,
      'result': result,
      'checked_at': at.toIso8601String(),
    });
  }

  static bool _isLocal(String? address) {
    if (address == null) return false;
    try {
      pixiiUrl(address, const []);
      return true;
    } on FormatException {
      return false;
    }
  }

  static Future<void> _ping(String address) async {
    final client = PixiiHttp(address);
    try {
      await client.ping().timeout(const Duration(seconds: 10));
    } finally {
      client.close();
    }
  }
}
