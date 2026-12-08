import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

typedef CaptureTouchTrace =
    void Function(String attempt, String event, Map<String, Object?> fields);

/// Observes pointer events without entering the gesture arena.
class CaptureAttemptButton extends StatefulWidget {
  const CaptureAttemptButton({
    required this.enabled,
    required this.observe,
    required this.finish,
    required this.activate,
    this.trace,
    super.key,
  });

  final bool enabled;
  final String? Function(bool enabled) observe;
  final void Function(String attempt, String outcome) finish;
  final void Function(String? attempt, bool renderedEnabled) activate;
  final CaptureTouchTrace? trace;

  @override
  State<CaptureAttemptButton> createState() => _CaptureAttemptButtonState();
}

class _CaptureAttemptButtonState extends State<CaptureAttemptButton> {
  final _attempts = <int, _Touch>{};
  final _activated = <String>{};
  ScrollPosition? _scroll;
  int? _primary;
  String? _released;

  RenderBox? get _buttonBox {
    final box = context.findRenderObject();
    return box is RenderBox && box.attached && box.hasSize ? box : null;
  }

  Map<String, Object?> _pointerLocation(PointerEvent event) {
    final box = _buttonBox;
    if (box == null) return {};
    final local = box.globalToLocal(event.position);
    final rect = MatrixUtils.transformRect(
      box.getTransformTo(null),
      Offset.zero & box.size,
    );
    return {
      'local_x': local.dx,
      'local_y': local.dy,
      'button_left': rect.left,
      'button_top': rect.top,
      'button_width': rect.width,
      'button_height': rect.height,
    };
  }

  double? get _scrollOffset {
    final scroll = _scroll;
    return scroll != null && scroll.hasPixels ? scroll.pixels : null;
  }

  bool? get _scrolling => _scroll?.isScrollingNotifier.value;

  void _watchScroll() {
    if (_scroll != null) return;
    final scroll = Scrollable.maybeOf(context)?.position;
    if (scroll == null ||
        axisDirectionToAxis(scroll.axisDirection) != Axis.vertical) {
      return;
    }
    _scroll = scroll;
    scroll.addListener(_scrollChanged);
    scroll.isScrollingNotifier.addListener(_scrollChanged);
  }

  void _unwatchScroll() {
    _scroll?.removeListener(_scrollChanged);
    _scroll?.isScrollingNotifier.removeListener(_scrollChanged);
    _scroll = null;
  }

  void _scrollChanged() {
    final offset = _scrollOffset;
    final scrolling = _scrolling;
    for (final attempt in _attempts.values) {
      final wasScrolling = attempt.scrolling;
      attempt.recordScroll(offset, scrolling);
      if (scrolling != wasScrolling) {
        widget.trace?.call(attempt.id, 'touch_scroll_activity', {
          'scrolling': scrolling,
          'offset': offset,
        });
      }
    }
  }

  @override
  void didUpdateWidget(CaptureAttemptButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.enabled == widget.enabled) return;
    for (final attempt in _attempts.values) {
      widget.trace?.call(attempt.id, 'touch_on_pressed_changed', {
        'was_enabled': oldWidget.enabled,
        'enabled': widget.enabled,
      });
    }
  }

  void _down(PointerDownEvent event) {
    final id = widget.observe(widget.enabled);
    if (id == null) return;
    if (widget.trace != null) _watchScroll();
    final offset = _scrollOffset;
    final scrolling = _scrolling;
    _attempts[event.pointer] = _Touch(
      id,
      widget.enabled,
      event,
      initialScrollOffset: offset,
      scrolling: scrolling,
    );
    widget.trace?.call(id, 'touch_pointer_start', {
      ..._pointerLocation(event),
      'pointer_kind': event.kind.name,
      'buttons': event.buttons,
      'rendered_enabled': widget.enabled,
      'scroll_offset': offset,
      'scrolling': scrolling,
    });
    if (widget.enabled && event.buttons == kPrimaryButton) {
      _primary ??= event.pointer;
    }
  }

  void _move(PointerMoveEvent event) {
    if (widget.trace != null) _attempts[event.pointer]?.recordMove(event);
  }

  void _end(PointerEvent event, {required bool cancelled}) {
    final attempt = _attempts.remove(event.pointer);
    if (attempt == null) return;
    if (_primary == event.pointer) {
      _primary = null;
      if (!cancelled) {
        _released = attempt.id;
      }
    }
    widget.finish(attempt.id, cancelled ? 'cancelled' : 'up');
    final trace = widget.trace;
    Map<String, Object?>? details;
    if (trace != null) {
      attempt.recordScroll(_scrollOffset, _scrolling);
      details = {
        ..._pointerLocation(event),
        ...attempt.complete(event),
        'rendered_enabled': widget.enabled,
        'pointer_end': cancelled ? 'cancel' : 'up',
      };
    }
    if (_attempts.isEmpty) _unwatchScroll();
    // Allow either ordering of the listener and the gesture callback.
    final finish = widget.finish;
    scheduleMicrotask(() {
      if (_released == attempt.id) _released = null;
      final activated = _activated.remove(attempt.id);
      if (!cancelled && !activated) {
        finish(attempt.id, attempt.enabled ? 'no_activation' : 'disabled');
      }
      if (details != null) {
        trace?.call(attempt.id, 'touch_pointer_result', {
          ...details,
          'tap_outcome': cancelled
              ? 'pointer_cancelled'
              : activated
              ? 'activated'
              : 'no_activation',
        });
      }
    });
  }

  @override
  void dispose() {
    _unwatchScroll();
    for (final attempt in _attempts.values) {
      widget.trace?.call(attempt.id, 'touch_pointer_result', {
        'pointer_end': 'widget_disposed',
        'tap_outcome': 'unobserved',
      });
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.opaque,
    onPointerDown: _down,
    onPointerMove: widget.trace == null ? null : _move,
    onPointerUp: (event) => _end(event, cancelled: false),
    onPointerCancel: (event) => _end(event, cancelled: true),
    child: FilledButton.tonal(
      onPressed: widget.enabled
          ? () {
              final attempt = _released ?? _attempts[_primary]?.id;
              if (attempt != null) _activated.add(attempt);
              _released = null;
              _primary = null;
              widget.activate(attempt, widget.enabled);
            }
          : null,
      child: const Text('Déclencher depuis la visée'),
    ),
  );
}

class _Touch {
  _Touch(
    this.id,
    this.enabled,
    this.down, {
    required this.initialScrollOffset,
    required this.scrolling,
  }) : scrollOffset = initialScrollOffset,
       minScrollOffset = initialScrollOffset,
       maxScrollOffset = initialScrollOffset,
       scrolled = scrolling == true;

  // Preserve the tail and extrema even when very long gestures hit this limit.
  static const _sampleLimit = 128;
  final String id;
  final bool enabled;
  final PointerDownEvent down;
  final _trajectory = <List<num>>[];
  List<num>? _lastMove;
  int _moveCount = 0;
  double _maxX = 0;
  double _maxY = 0;
  double _maxDistance = 0;
  final double? initialScrollOffset;
  double? scrollOffset;
  double? minScrollOffset;
  double? maxScrollOffset;
  bool? scrolling;
  bool scrolled;

  void recordMove(PointerEvent event) {
    _moveCount++;
    final sample = _sample(event);
    if (_trajectory.length < _sampleLimit - 1) {
      _trajectory.add(sample);
    } else {
      _lastMove = sample;
    }
  }

  List<num> _sample(PointerEvent event) {
    final delta = event.position - down.position;
    _maxX = math.max(_maxX, delta.dx.abs());
    _maxY = math.max(_maxY, delta.dy.abs());
    _maxDistance = math.max(_maxDistance, delta.distance);
    return [
      (event.timeStamp - down.timeStamp).inMicroseconds,
      delta.dx,
      delta.dy,
    ];
  }

  void recordScroll(double? offset, bool? active) {
    if (offset != null) {
      minScrollOffset = math.min(minScrollOffset ?? offset, offset);
      maxScrollOffset = math.max(maxScrollOffset ?? offset, offset);
      scrollOffset = offset;
    }
    scrolling = active;
    scrolled |= active == true;
  }

  Map<String, Object?> complete(PointerEvent end) {
    final endpoint = _sample(end);
    return {
      'duration_us': endpoint.first,
      'move_count': _moveCount,
      'moves_omitted':
          _moveCount - _trajectory.length - (_lastMove == null ? 0 : 1),
      // Triplets: microseconds since down, global dx and dy in logical pixels.
      'trajectory': [
        [0, 0, 0],
        ..._trajectory,
        if (_lastMove case final last?) last,
        endpoint,
      ],
      'max_dx': _maxX,
      'max_dy': _maxY,
      'max_distance': _maxDistance,
      'scroll_offset': scrollOffset,
      'scroll_delta': switch ((initialScrollOffset, scrollOffset)) {
        (final double start, final double end) => end - start,
        _ => null,
      },
      'scroll_min_offset': minScrollOffset,
      'scroll_max_offset': maxScrollOffset,
      'scrolling': scrolling,
      'scroll_activity_observed': scrolled,
    };
  }
}
