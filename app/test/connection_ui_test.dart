import 'dart:convert';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:apntest/main.dart';

void main() {
  late Directory documents;
  const channel = MethodChannel('plugins.flutter.io/path_provider');
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    documents = Directory.systemTemp.createTempSync('pixii-export-test');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (_) async => documents.path);
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    documents.deleteSync(recursive: true);
  });

  testWidgets('limits the local tolerance to the three requested actions', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            gestureSettings: const DeviceGestureSettings(touchSlop: 8),
          ),
          child: child!,
        ),
        home: const ProbeScreen(),
      ),
    );

    double? slop(String label) => MediaQuery.gestureSettingsOf(
      tester.element(find.text(label)),
    ).touchSlop;
    for (final label in ['Connecter', 'Ping', 'Déclencher depuis la visée']) {
      expect(slop(label), 12, reason: label);
    }
    for (final label in ['Scanner', 'Déconnecter', 'Status', 'Déclencher']) {
      expect(slop(label), 8, reason: label);
    }
    expect(
      MediaQuery.gestureSettingsOf(
        tester.element(find.byType(Scrollable).first),
      ).touchSlop,
      8,
    );
    await tester.pumpAndSettle();
  });

  testWidgets(
    'les actions nommées exportent le journal et copient des données distinctes',
    (tester) async {
      tester.view.physicalSize = const Size(800, 3600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final copied = <String>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copied.add((call.arguments as Map)['text'] as String);
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      await tester.pumpWidget(const ProbeApp());
      await tester.tap(find.widgetWithText(FilledButton, 'Connecter'));
      await tester.pumpAndSettle();
      expect(find.text('APNTest'), findsOneWidget);
      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).title,
        'APNTest',
      );
      final export = find.text('Exporter le résumé');
      await tester.ensureVisible(export);
      await tester.runAsync(() async {
        await tester.tap(export);
        for (var attempt = 0; attempt < 30; attempt++) {
          await Future<void>.delayed(const Duration(milliseconds: 5));
          await tester.pump();
          if (find.text('Copier le chemin').evaluate().isNotEmpty) break;
        }
      });
      final file = documents.listSync().whereType<File>().single;
      final content = file.readAsStringSync();
      final events = const LineSplitter()
          .convert(content)
          .map(jsonDecode)
          .toList();
      expect(events.map((event) => event['event']), [
        'connect_pressed',
        'selection_missing',
      ]);
      expect(events.map((event) => event['app']), everyElement('APNTest'));
      await tester.ensureVisible(find.text('Copier le résumé'));
      await tester.tap(find.text('Copier le résumé'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Copier le chemin'));
      await tester.tap(find.text('Copier le chemin'));
      await tester.pumpAndSettle();
      expect(copied, [content, file.path]);
    },
  );

  testWidgets('retrouve le dernier chemin déjà exporté au démarrage', (
    tester,
  ) async {
    File('${documents.path}/pixii-ble-12.jsonl').writeAsStringSync('');
    final file = File('${documents.path}/pixii-ble-123-token.jsonl')
      ..writeAsStringSync('');
    await tester.pumpWidget(const ProbeApp());
    await tester.runAsync(() async {
      for (var attempt = 0; attempt < 20; attempt++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
        await tester.pump();
        if (find.text(file.path).evaluate().isNotEmpty) break;
      }
    });
    expect(find.text(file.path), findsOneWidget);
    expect(find.text('Copier le chemin'), findsOneWidget);
  });
  testWidgets(
    'Connecter sans sélection affiche une instruction et journalise le tap',
    (tester) async {
      await tester.pumpWidget(const ProbeApp());
      await tester.tap(find.widgetWithText(FilledButton, 'Connecter'));
      await tester.pumpAndSettle();

      expect(
        find.text('Sélectionnez un appareil dans la liste.'),
        findsOneWidget,
      );
      expect(find.text('Journal · 2'), findsOneWidget);
      expect(find.text('Copier le résumé'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
