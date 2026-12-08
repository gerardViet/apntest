import 'package:apntest/capture_attempt_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('observes a disabled button and preserves enabled activation', (
    tester,
  ) async {
    final events = <String>[];
    var count = 0;
    Widget panel(bool enabled) => MaterialApp(
      home: Center(
        child: CaptureAttemptButton(
          enabled: enabled,
          observe: (enabled) {
            events.add('down:$enabled');
            return 'attempt-${++count}';
          },
          finish: (attempt, outcome) => events.add('$outcome:$attempt'),
          activate: (attempt, enabled) =>
              events.add('activate:$attempt:$enabled'),
        ),
      ),
    );
    final button = find.text('Déclencher depuis la visée');
    await tester.pumpWidget(panel(false));
    await tester.tap(button);
    expect(events, ['down:false', 'up:attempt-1', 'disabled:attempt-1']);

    events.clear();
    await tester.pumpWidget(panel(true));
    await tester.tap(button);
    expect(
      events,
      unorderedEquals(['down:true', 'up:attempt-2', 'activate:attempt-2:true']),
    );

    events.clear();
    final gesture = await tester.startGesture(tester.getCenter(button));
    await gesture.cancel();
    expect(events, ['down:true', 'cancelled:attempt-3']);

    events.clear();
    tester.widget<FilledButton>(find.byType(FilledButton)).onPressed!();
    expect(events, ['activate:null:true']);
  });

  testWidgets(
    'records a 369 ms tap through six rebuilds and a geometry change',
    (tester) async {
      final fixture = _TouchFixture();
      await tester.pumpWidget(fixture.panel());
      final button = find.byType(FilledButton);
      final box = tester.getRect(button);
      final gesture = await tester.startGesture(box.center);
      for (var i = 0; i < 6; i++) {
        await tester.pumpWidget(fixture.panel(top: i < 3 ? 140 : 150));
        await tester.pump(const Duration(milliseconds: 60));
      }
      await gesture.up(timeStamp: const Duration(milliseconds: 369));
      await tester.pump();

      expect(fixture.activations, ['attempt-1']);
      final down = fixture.event('touch_pointer_start');
      final end = fixture.event('touch_pointer_result');
      expect(down['local_x'], closeTo(box.width / 2, 0.01));
      expect(down['local_y'], closeTo(box.height / 2, 0.01));
      expect(end['local_y'], closeTo(box.height / 2 - 10, 0.01));
      expect(end['button_top'], (down['button_top'] as double) + 10);
      expect(end['duration_us'], 369000);
      expect(end['trajectory'], [
        [0, 0, 0],
        [369000, 0.0, 0.0],
      ]);
      expect(end['tap_outcome'], 'activated');
    },
  );

  testWidgets('retains the relative trajectory and displacement extrema', (
    tester,
  ) async {
    final fixture = _TouchFixture();
    await tester.pumpWidget(fixture.panel());
    final center = tester.getCenter(find.byType(FilledButton));
    final gesture = await tester.startGesture(center);
    await gesture.moveTo(
      center + const Offset(3, -4),
      timeStamp: const Duration(milliseconds: 70),
    );
    await gesture.moveTo(
      center + const Offset(-6, 8),
      timeStamp: const Duration(milliseconds: 180),
    );
    await gesture.moveTo(center, timeStamp: const Duration(milliseconds: 300));
    await gesture.up(timeStamp: const Duration(milliseconds: 369));
    await tester.pump();

    final end = fixture.event('touch_pointer_result');
    expect(end['trajectory'], [
      [0, 0, 0],
      [70000, 3.0, -4.0],
      [180000, -6.0, 8.0],
      [300000, 0.0, 0.0],
      [369000, 0.0, 0.0],
    ]);
    expect(end['move_count'], 3);
    expect(end['max_dx'], 6.0);
    expect(end['max_dy'], 8.0);
    expect(end['max_distance'], 10.0);
    expect(end['tap_outcome'], 'activated');
    expect(fixture.activations, ['attempt-1']);
  });

  testWidgets(
    'records both onPressed transitions and preserves tap rejection',
    (tester) async {
      final fixture = _TouchFixture();
      await tester.pumpWidget(fixture.panel());
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(FilledButton)),
      );
      await tester.pump(const Duration(milliseconds: 120));
      await tester.pumpWidget(fixture.panel(enabled: false));
      await tester.pump(const Duration(milliseconds: 60));
      await tester.pumpWidget(fixture.panel());
      await gesture.up(timeStamp: const Duration(milliseconds: 369));
      await tester.pump();

      expect(fixture.activations, isEmpty);
      expect(
        fixture.events
            .where((row) => row.$2 == 'touch_on_pressed_changed')
            .map((row) => row.$3['enabled']),
        [false, true],
      );
      final end = fixture.event('touch_pointer_result');
      expect(end['rendered_enabled'], true);
      expect(end['tap_outcome'], 'no_activation');
      expect(end['pointer_end'], 'up');
    },
  );

  testWidgets('records pointer cancellation without activation', (
    tester,
  ) async {
    final fixture = _TouchFixture();
    await tester.pumpWidget(fixture.panel());
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(FilledButton)),
    );
    await gesture.cancel(timeStamp: const Duration(milliseconds: 180));
    await tester.pump();
    expect(fixture.activations, isEmpty);
    final end = fixture.event('touch_pointer_result');
    expect(end['pointer_end'], 'cancel');
    expect(end['tap_outcome'], 'pointer_cancelled');
    expect(end['duration_us'], 180000);
  });

  testWidgets('observes vertical scrolling without winning its gesture', (
    tester,
  ) async {
    final fixture = _TouchFixture();
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    await tester.pumpWidget(fixture.panel(scroll: scroll));
    final target = tester.getCenter(find.byType(FilledButton));
    final gesture = await tester.startGesture(target);
    await gesture.moveBy(
      const Offset(0, -26),
      timeStamp: const Duration(milliseconds: 120),
    );
    await tester.pump(const Duration(milliseconds: 80));
    await gesture.moveBy(
      const Offset(0, -22),
      timeStamp: const Duration(milliseconds: 200),
    );
    await tester.pump(const Duration(milliseconds: 169));
    await gesture.up(timeStamp: const Duration(milliseconds: 369));
    await tester.pump();
    expect(scroll.offset, greaterThan(0));
    expect(fixture.activations, isEmpty);
    final end = fixture.event('touch_pointer_result');
    expect(end['scroll_delta'], greaterThan(0));
    expect(end['scroll_max_offset'], greaterThan(0));
    expect(end['scroll_activity_observed'], true);
    expect(end['max_dy'], 48.0);
    expect(end['tap_outcome'], 'no_activation');
    expect(
      fixture.events.any((row) => row.$2 == 'touch_scroll_activity'),
      true,
    );
    await tester.pumpAndSettle();
  });

  testWidgets('bounds stored moves while measuring extrema after the limit', (
    tester,
  ) async {
    final fixture = _TouchFixture();
    await tester.pumpWidget(fixture.panel());
    final center = tester.getCenter(find.byType(FilledButton));
    final gesture = await tester.startGesture(center);
    for (var i = 1; i <= 140; i++) {
      await gesture.moveTo(
        center + Offset(i.isEven ? 1 : 0, 0),
        timeStamp: Duration(milliseconds: i),
      );
    }
    await gesture.moveTo(
      center + const Offset(10, -5),
      timeStamp: const Duration(milliseconds: 150),
    );
    await gesture.up(timeStamp: const Duration(milliseconds: 170));
    await tester.pump();
    final end = fixture.event('touch_pointer_result');
    expect((end['trajectory'] as List), hasLength(130));
    expect(end['move_count'], 141);
    expect(end['moves_omitted'], 13);
    expect(end['max_dx'], 10);
    expect(end['max_dy'], 5);
  });
}

class _TouchFixture {
  final activations = <String?>[];
  final events = <(String, String, Map<String, Object?>)>[];

  Map<String, Object?> event(String type) {
    final row = events.singleWhere((row) => row.$2 == type);
    expect(row.$1, 'attempt-1');
    return row.$3;
  }

  Widget panel({
    bool enabled = true,
    double top = 140,
    ScrollController? scroll,
  }) {
    final content = Column(
      children: [
        SizedBox(height: top),
        CaptureAttemptButton(
          enabled: enabled,
          observe: (_) => 'attempt-1',
          finish: (_, _) {},
          activate: (attempt, _) => activations.add(attempt),
          trace: (attempt, event, fields) =>
              events.add((attempt, event, fields)),
        ),
        if (scroll != null) const SizedBox(height: 1000),
      ],
    );
    return MaterialApp(
      home: Scaffold(
        body: scroll == null
            ? content
            : CustomScrollView(
                controller: scroll,
                slivers: [SliverToBoxAdapter(child: content)],
              ),
      ),
    );
  }
}
