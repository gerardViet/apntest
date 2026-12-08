import 'dart:convert';
import 'dart:io';

import 'package:apntest/action_touch_tolerance.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

typedef _Sample = ({int us, Offset position});

class _Gesture {
  const _Gesture(this.moves, this.durationUs);

  final List<_Sample> moves;
  final int durationUs;

  factory _Gesture.fromJson(Map<String, dynamic> json, double units) {
    final samples = json['samples'] as List;
    return _Gesture([
      for (final point in samples.skip(1))
        (
          us: point[0] as int,
          position: Offset(
            (point[1] as num) / units,
            (point[2] as num) / units,
          ),
        ),
    ], json['duration_us'] as int);
  }

  factory _Gesture.vertical(double delta) => _Gesture([
    (us: 40000, position: Offset(0, delta * 0.3)),
    (us: 80000, position: Offset(0, delta * 0.6)),
    (us: 120000, position: Offset(0, delta * 0.9)),
    (us: 160000, position: Offset(0, delta)),
  ], 220000);
}

Future<double?> _build(
  WidgetTester tester, {
  required double? nativeSlop,
  required ScrollController controller,
  required VoidCallback? activate,
}) async {
  double? scrollSlop;
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              gestureSettings: DeviceGestureSettings(touchSlop: nativeSlop),
            ),
            child: Builder(
              builder: (context) {
                scrollSlop = MediaQuery.gestureSettingsOf(context).touchSlop;
                return CustomScrollView(
                  controller: controller,
                  slivers: [
                    SliverToBoxAdapter(
                      child: Column(
                        children: [
                          const SizedBox(height: 340),
                          Wrap(
                            children: [
                              ActionTouchTolerance(
                                child: FilledButton.tonal(
                                  onPressed: activate,
                                  child: const Text('Action'),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 1000),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    ),
  );
  return scrollSlop;
}

Future<void> _replay(
  WidgetTester tester,
  _Gesture trace, {
  bool cancelled = false,
}) async {
  final center = tester.getCenter(find.byType(FilledButton));
  final gesture = await tester.startGesture(center);
  var elapsedUs = 0;
  for (final sample in trace.moves) {
    await tester.pump(Duration(microseconds: sample.us - elapsedUs));
    await gesture.moveTo(
      center + sample.position,
      timeStamp: Duration(microseconds: sample.us),
    );
    elapsedUs = sample.us;
  }
  await tester.pump(Duration(microseconds: trace.durationUs - elapsedUs));
  final end = Duration(microseconds: trace.durationUs);
  if (cancelled) {
    await gesture.cancel(timeStamp: end);
  } else {
    await gesture.up(timeStamp: end);
  }
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('applies the local floor without lowering native values', (
    tester,
  ) async {
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    for (final native in <double?>[null, 8, 12, 14, 18, 24]) {
      final scrollSlop = await _build(
        tester,
        nativeSlop: native,
        controller: scroll,
        activate: () {},
      );
      final button = tester.element(find.byType(FilledButton));
      final settings = MediaQuery.gestureSettingsOf(button);
      expect(settings.touchSlop, native == 8 ? 12 : native);
      expect(scrollSlop, native);
    }
  });

  // F.1 references from report 83. Relative deltas and times only.
  final fixture =
      jsonDecode(File('test/fixtures/gesture_replays.json').readAsStringSync())
          as Map<String, dynamic>;
  final units = (fixture['raw_units_per_logical_pixel'] as num).toDouble();
  final traces = fixture['gestures'] as Map<String, dynamic>;

  for (final name in ['connecter', 'ping_support', 'ping_main']) {
    testWidgets('replays $name with native scroll and local tap tolerance', (
      tester,
    ) async {
      final scroll = ScrollController(initialScrollOffset: 200);
      addTearDown(scroll.dispose);
      var callbacks = 0;
      await _build(
        tester,
        nativeSlop: 8,
        controller: scroll,
        activate: () => callbacks++,
      );
      await _replay(
        tester,
        _Gesture.fromJson(traces[name] as Map<String, dynamic>, units),
      );
      expect(callbacks, name == 'ping_support' ? 0 : 1);
      expect(scroll.offset, name == 'ping_support' ? lessThan(200) : 200);
    });
  }

  for (final native in [8.0, 18.0]) {
    final short = native == 8 ? 10.0 : 24.0;
    for (final delta in [short, -short, 64.0, -64.0]) {
      testWidgets(
        'scroll $delta remains a scroll at native threshold $native',
        (tester) async {
          final scroll = ScrollController(initialScrollOffset: 200);
          addTearDown(scroll.dispose);
          var callbacks = 0;
          await _build(
            tester,
            nativeSlop: native,
            controller: scroll,
            activate: () => callbacks++,
          );
          await _replay(tester, _Gesture.vertical(delta));
          expect(callbacks, 0);
          expect(scroll.offset, delta > 0 ? lessThan(200) : greaterThan(200));
        },
      );
    }
  }

  testWidgets('disabled and cancelled actions do not activate', (tester) async {
    final scroll = ScrollController(initialScrollOffset: 200);
    addTearDown(scroll.dispose);
    const still = _Gesture([], 369000);
    await _build(tester, nativeSlop: 8, controller: scroll, activate: null);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    await _replay(tester, still);
    await _replay(tester, _Gesture.vertical(10));
    expect(scroll.offset, lessThan(200));

    var callbacks = 0;
    await _build(
      tester,
      nativeSlop: 8,
      controller: scroll,
      activate: () => callbacks++,
    );
    await _replay(tester, still, cancelled: true);
    expect(callbacks, 0);
    await _replay(tester, still);
    expect(callbacks, 1);
  });
}
