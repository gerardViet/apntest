import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

/// Raises the tap tolerance for an action's subtree, below its scroll ancestor.
class ActionTouchTolerance extends StatelessWidget {
  const ActionTouchTolerance({required this.child, super.key});

  static const minimumTouchSlop = 12.0;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.maybeOf(context);
    final nativeSlop = media?.gestureSettings.touchSlop ?? kTouchSlop;
    if (media == null || nativeSlop >= minimumTouchSlop) return child;
    return MediaQuery(
      data: media.copyWith(
        gestureSettings: const DeviceGestureSettings(
          touchSlop: minimumTouchSlop,
        ),
      ),
      child: child,
    );
  }
}
