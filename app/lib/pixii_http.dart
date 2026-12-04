import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import 'shot.dart';

Uri pixiiUrl(
  String ip,
  List<String> segments, {
  Map<String, String>? query,
  int? port,
}) {
  final address = InternetAddress.tryParse(ip);
  if (address == null ||
      address.type != InternetAddressType.IPv4 ||
      address.address != ip) {
    throw const FormatException('IPv4 locale invalide');
  }
  final a = address.rawAddress;
  if (!(a[0] == 10 ||
      a[0] == 127 ||
      (a[0] == 172 && a[1] >= 16 && a[1] <= 31) ||
      (a[0] == 192 && a[1] == 168) ||
      (a[0] == 169 && a[1] == 254))) {
    throw const FormatException('IPv4 non locale');
  }
  return Uri(
    scheme: 'http',
    host: ip,
    port: port,
    pathSegments: ['', ...segments],
    queryParameters: query,
  );
}

Uri dngUrl(String ip, String name, {int? port}) {
  if (!isPhotoName(name)) throw const FormatException('Nom DNG invalide');
  return pixiiUrl(ip, ['media', 'DCIM', '101PIXII', name], port: port);
}

bool hasTiffHeader(List<int> bytes) =>
    bytes.length >= 8 &&
    ((bytes[0] == 73 && bytes[1] == 73 && bytes[2] == 42 && bytes[3] == 0) ||
        (bytes[0] == 77 && bytes[1] == 77 && bytes[2] == 0 && bytes[3] == 42));

class PixiiHttp {
  PixiiHttp(this.ip, {this.port});
  final String ip;
  final int? port;
  final _client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 8)
    ..autoUncompress = false
    ..findProxy = (_) => 'DIRECT';
  bool _cancelled = false;

  void close() {
    _cancelled = true;
    _client.close(force: true);
  }

  void _checkCancelled() {
    if (_cancelled) throw const HttpException('Opération annulée');
  }

  Future<HttpClientResponse> _get(Uri uri) async {
    _checkCancelled();
    final request = await _client
        .getUrl(uri)
        .timeout(const Duration(seconds: 10));
    request.followRedirects = false;
    request.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
    final response = await request.close().timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) {
      throw HttpException('HTTP ${response.statusCode}', uri: uri);
    }
    return response;
  }

  Future<String> _small(Uri uri) async {
    final response = await _get(uri);
    final bytes = <int>[];
    await for (final chunk in response.timeout(const Duration(seconds: 10))) {
      if (bytes.length + chunk.length > 131072) {
        throw const FormatException('Réponse HTTP trop grande');
      }
      bytes.addAll(chunk);
    }
    return utf8.decode(bytes);
  }

  Future<void> ping() async =>
      _small(pixiiUrl(ip, ['api', 'v1', 'ping', ''], port: port));

  Future<bool> galleryHas(String name) async {
    if (!isPhotoName(name)) throw const FormatException('Nom DNG invalide');
    final result = jsonDecode(
      await _small(
        pixiiUrl(
          ip,
          ['api', 'v1', 'photos', ''],
          port: port,
          query: {'index': '0', 'results': '3'},
        ),
      ),
    );
    if (result is! Map || result['photos'] is! List) {
      throw const FormatException('Réponse galerie inattendue');
    }
    return (result['photos'] as List).any(
      (item) => item is Map && item['id'] == name,
    );
  }

  Future<({String path, int bytes, String sha256})> download(
    String name,
    Directory directory,
    void Function(int received, int? total) progress,
  ) async {
    final uri = dngUrl(ip, name, port: port);
    final response = await _get(uri);
    final total = response.contentLength < 0 ? null : response.contentLength;
    final staging = await directory.createTemp('.pixii-dng-');
    try {
      final pending = File('${staging.path}/download.part');
      final file = await pending.open(mode: FileMode.write);
      final header = <int>[];
      var bytes = 0;
      try {
        progress(0, total);
        await for (final chunk in response.timeout(
          const Duration(seconds: 60),
        )) {
          _checkCancelled();
          if (header.length < 8) header.addAll(chunk.take(8 - header.length));
          await file.writeFrom(chunk);
          bytes += chunk.length;
          progress(bytes, total);
        }
        await file.flush();
      } finally {
        await file.close();
      }
      _checkCancelled();
      if (total != null && bytes != total || await pending.length() != bytes) {
        throw const FormatException('Taille DNG incohérente');
      }
      if (!hasTiffHeader(header)) {
        throw const FormatException('Signature TIFF classique absente');
      }
      final digest = await sha256.bind(pending.openRead()).first;
      _checkCancelled();
      // Reserve the name exclusively before the atomic rename.
      final destination = File('${directory.path}/$name');
      await destination.create(exclusive: true);
      try {
        _checkCancelled();
        await pending.rename(destination.path);
      } catch (_) {
        await destination.delete();
        rethrow;
      }
      return (path: destination.path, bytes: bytes, sha256: digest.toString());
    } finally {
      await staging.delete(recursive: true);
    }
  }
}
