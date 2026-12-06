import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:rangefinderlab/live_view.dart';

void main() {
  testWidgets('décode un vrai JPEG et conserve ses dimensions', (tester) async {
    await tester.runAsync(() async {
      final frame = await decodeLiveFrame(
        base64Decode(
          // Generated from two RGB pixels. JPEG metadata segments removed.
          '/9j/wAARCAABAAIDASIAAhEBAxEB/8QAHwAAAQUBAQEBAQEAAAAAAAAAAAECAwQFBgcICQoL'
          '/8QAtRAAAgEDAwIEAwUFBAQAAAF9AQIDAAQRBRIhMUEGE1FhByJxFDKBkaEII0KxwRVS0fAk'
          'M2JyggkKFhcYGRolJicoKSo0NTY3ODk6Q0RFRkdISUpTVFVWV1hZWmNkZWZnaGlqc3R1dnd4'
          'eXqDhIWGh4iJipKTlJWWl5iZmqKjpKWmp6ipqrKztLW2t7i5usLDxMXGx8jJytLT1NXW19jZ'
          '2uHi4+Tl5ufo6erx8vP09fb3+Pn6/8QAHwEAAwEBAQEBAQEBAQAAAAAAAAECAwQFBgcICQoL'
          '/8QAtREAAgECBAQDBAcFBAQAAQJ3AAECAxEEBSExBhJBUQdhcRMiMoEIFEKRobHBCSMzUvAV'
          'YnLRChYkNOEl8RcYGRomJygpKjU2Nzg5OkNERUZHSElKU1RVVldYWVpjZGVmZ2hpanN0dXZ3'
          'eHl6goOEhYaHiImKkpOUlZaXmJmaoqOkpaanqKmqsrO0tba3uLm6wsPExcbHyMnK0tPU1dbX'
          '2Nna4uPk5ebn6Onq8vP09fb3+Pn6/9sAQwACAgICAgIDAgIDBQMDAwUGBQUFBQYIBgYGBgYI'
          'CggICAgICAoKCgoKCgoKDAwMDAwMDg4ODg4PDw8PDw8PDw8P/9sAQwECAgIEBAQHBAQHEAsJ'
          'CxAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQ/90A'
          'BAAB/9oADAMBAAIRAxEAPwD8i/EP/If1L/r5m/8AQzWPWx4h/wCQ/qX/AF8zf+hmsev6oP7U'
          'P//Z',
        ),
      );
      try {
        expect((frame.width, frame.height), (2, 1));
        expect((frame.image.width, frame.image.height), (2, 1));
      } finally {
        frame.image.dispose();
      }
    });
  });
}
