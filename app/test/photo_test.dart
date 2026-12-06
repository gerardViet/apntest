import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rangefinderlab/probe.dart';
import 'package:rangefinderlab/pixii_http.dart';
import 'package:rangefinderlab/protocol.dart';

const name = 'P1234567.DNG';
const data = [73, 73, 42, 0, 8, 0, 0, 0, 1, 2, 3];

void main() {
  test('capture ASCII et notifications BCE6 distinctes', () {
    expect(commandFragments('capture').single, [
      99,
      97,
      112,
      116,
      117,
      114,
      101,
      0,
    ]);
    expect(decodeBce6([65, 67, 75, 0, 19])['residual_hex'], '13');
    expect(decodeBce6([65, 67, 75, 0, 19])['kind'], 'ACK');
    expect(decodeBce6(name.codeUnits)['kind'], 'photo');
    expect(decodeBce6([...name.codeUnits, 0])['kind'], 'unknown');
  });

  test('URL locale et nom strict, signatures TIFF', () {
    expect(
      dngUrl('10.231.0.21', name).toString(),
      'http://10.231.0.21/media/DCIM/101PIXII/$name',
    );
    expect(() => dngUrl('8.8.8.8', name), throwsFormatException);
    expect(() => dngUrl('10.231.0.21', '../$name'), throwsFormatException);
    expect(hasTiffHeader([77, 77, 0, 42, 0, 0, 0, 8]), isTrue);
    expect(hasTiffHeader([73, 73, 42, 0]), isFalse);
  });

  test(
    'HTTP simulé, galerie, DNG en flux, SHA-256 et absence d’écrasement',
    () async {
      final probe = Probe();
      addTearDown(probe.dispose);
      probe.addresses.receiveBce4([0, 0, 0, 0]);
      probe.addresses.receiveJson({
        'status': {'ip_address': '127.0.0.1'},
      });
      final ip = probe.ip!;
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final directory = await Directory.systemTemp.createTemp('pixii-test-');
      final client = PixiiHttp(ip, port: server.port);
      addTearDown(() async {
        client.close();
        await server.close(force: true);
        await directory.delete(recursive: true);
      });
      server.listen((request) async {
        final response = request.response;
        if (request.uri.path == '/api/v1/ping/') {
          response.write('{}');
        } else if (request.uri.path == '/api/v1/photos/') {
          expect(request.uri.queryParameters, {'index': '0', 'results': '3'});
          response.write('{"photos":[{"id":"$name"}]}');
        } else {
          response.contentLength = data.length;
          response.add(data.take(4).toList());
          await response.flush();
          response.add(data.skip(4).toList());
        }
        await response.close();
      });
      await client.ping();
      expect(await client.galleryHas(name), isTrue);
      final progress = <int>[];
      final result = await client.download(
        name,
        directory,
        (n, _) => progress.add(n),
      );
      expect(await File(result.path).readAsBytes(), data);
      expect(result.sha256, sha256.convert(data).toString());
      expect(progress.last, data.length);
      await expectLater(
        client.download(name, directory, (_, _) {}),
        throwsA(isA<FileSystemException>()),
      );
      expect(directory.listSync().single.path, result.path);
    },
  );

  test('refuse un contenu invalide et nettoie après annulation', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final directory = await Directory.systemTemp.createTemp('pixii-test-');
    final client = PixiiHttp('127.0.0.1', port: server.port);
    final cancelled = PixiiHttp('127.0.0.1', port: server.port);
    final release = Completer<void>();
    addTearDown(() async {
      if (!release.isCompleted) release.complete();
      client.close();
      cancelled.close();
      await server.close(force: true);
      await directory.delete(recursive: true);
    });
    server.listen((request) async {
      if (request.uri.path.endsWith(name)) {
        request.response.write('HTML');
      } else {
        request.response.bufferOutput = false;
        request.response.add(data);
        await request.response.flush();
        await release.future;
      }
      await request.response.close();
    });
    await expectLater(
      client.download(name, directory, (_, _) {}),
      throwsFormatException,
    );
    await expectLater(
      cancelled.download('P1234568.DNG', directory, (n, _) {
        if (n > 0) {
          cancelled.close();
          if (!release.isCompleted) release.complete();
        }
      }),
      throwsA(anything),
    );
    expect(directory.listSync(), isEmpty);
  });
}
