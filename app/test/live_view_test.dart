import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rangefinderlab/probe.dart';
import 'package:rangefinderlab/live_view.dart';
import 'package:rangefinderlab/mjpeg_parser.dart';

const jpeg = [255, 216, 12, 34, 255, 217];

void main() {
  test('multipart morcelé, longueurs et variantes de séparateur historiques', () {
    for (final marker in ['jpegframe', '"--jpegframe"']) {
      final parser = MjpegParser(
        mjpegBoundary('multipart/x-mixed-replace; boundary=$marker'),
      );
      final frames = <List<int>>[];
      for (final byte in [
        ...ascii.encode(
          '--jpegframe\r\nContent-Length: 6\r\nStatus: 200 OK\nContent-type: image/jpeg\n\n',
        ),
        ...jpeg,
        ...ascii.encode('\r\n--jpegframe\nContent-type: image/jpeg\n\n'),
        ...jpeg,
        ...ascii.encode('\r\n--jpegframe--\r\n'),
      ]) {
        parser.add([byte], frames.add);
      }
      parser.finish();
      expect(frames, [jpeg, jpeg]);
    }
  });

  test('borne les en-têtes et images et refuse une fin de JPEG incomplète', () {
    final oversized = MjpegParser('x', maxImage: 32);
    expect(
      () => oversized.add(ascii.encode('--x\nContent-Length: 33\n\n'), (_) {}),
      throwsFormatException,
    );
    final unknownLength = MjpegParser('x', maxImage: 32);
    expect(
      () => unknownLength.add([
        ...ascii.encode('--x\n\n'),
        ...List.filled(110, 2),
      ], (_) {}),
      throwsFormatException,
    );
    final longHeader = MjpegParser('x');
    expect(
      () => longHeader.add(List.filled(8193, 65), (_) {}),
      throwsFormatException,
    );
    final partial = MjpegParser('x');
    partial.add([
      ...ascii.encode('--x\nContent-Length: 6\n\n'),
      ...jpeg.take(4),
    ], (_) => fail('trame incomplète'));
    expect(partial.finish, throwsFormatException);
    expect(() => mjpegBoundary('image/jpeg'), throwsFormatException);
  });

  test(
    'le serveur local reçoit les modes en ordre, puis arrêts manuel et automatique',
    () async {
      final probe = Probe();
      addTearDown(probe.dispose);
      probe.addresses.receiveBce4([0, 0, 0, 0]);
      probe.addresses.receiveJson({
        'status': {'ip_address': '127.0.0.1'},
      });
      final ip = probe.ip!;
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final requests = <String>[];
      final closes = <String>[];
      final logs = <String>[];
      final live = LiveView(
        allowed: () => true,
        log: (event, fields) => logs.add(
          event == 'live_view_stop' ? '$event:${fields['reason']}' : event,
        ),
        limit: const Duration(milliseconds: 700),
        port: server.port,
        decode: (_) async => throw const FormatException('JPEG simulé'),
      );
      addTearDown(() async {
        await live.stop('test');
        live.dispose();
        await server.close(force: true);
      });
      server.listen((request) async {
        final mode = request.uri.queryParameters['peaking']!;
        expect(request.uri.path, '/api/v1/live/');
        expect(request.uri.queryParameters['stream'], 'pixii.mjpeg');
        requests.add(mode);
        final response = request.response
          ..headers.chunkedTransferEncoding = false
          ..headers.set(HttpHeaders.connectionHeader, 'close')
          ..headers.set(
            HttpHeaders.contentTypeHeader,
            'multipart/x-mixed-replace; boundary=x',
          );
        final socket = await response.detachSocket(writeHeaders: true);
        socket.listen(
          (_) {},
          onDone: () {
            closes.add(mode);
            socket.destroy();
          },
          onError: (Object _) {
            closes.add(mode);
            socket.destroy();
          },
        );
        socket.add([...ascii.encode('--x\nContent-Length: 6\n\n'), ...jpeg]);
        await socket.flush();
      });
      Future<void> waitFor(bool Function() ready) async {
        final deadline = DateTime.now().add(const Duration(seconds: 4));
        while (!ready()) {
          if (DateTime.now().isAfter(deadline)) {
            fail(
              'Condition non atteinte. Requêtes $requests, événements $logs',
            );
          }
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
      }

      live.start(ip);
      await waitFor(() => live.errors == 1);
      expect(live.received, 1);
      expect(live.bytes, greaterThan(jpeg.length));
      await live.selectMode(LiveMode.peaking, ip);
      await waitFor(() => requests.length == 2 && live.errors == 2);
      expect(
        logs.indexOf('live_view_stop:mode_change'),
        lessThan(logs.indexOf('live_view_mode')),
      );
      expect(live.received, 2);
      expect(live.fluxStats['received'], 1);
      expect(live.statsForMode(LiveMode.normal)['received'], 1);
      expect(live.statsForMode(LiveMode.peaking)['received'], 1);
      await live.stop('manual');
      expect(live.busy, isFalse);
      await waitFor(() => closes.contains('0') && closes.contains('1'));
      await live.selectMode(LiveMode.zoom, ip);
      live.start(ip);
      await waitFor(() => !live.busy);
      expect(requests, ['0', '1', '2']);
      expect(logs, contains('live_view_stop:time_limit'));
      expect(live.fps, greaterThan(0));
    },
  );
}
