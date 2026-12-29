import 'dart:async';
import 'dart:ui' show Rect;

import 'package:flutter/gestures.dart';

/// Opens Dev Rig from anywhere in the app.
///
/// Extend this for your own trigger: start listening in [start], call `open`
/// when it should open, and release everything in [stop]. For gestures, extend
/// [PointerTrigger] instead.
abstract class GlobalTrigger {
  /// Begins listening. Calling [open] while Dev Rig is open does nothing.
  void start(void Function() open);

  /// Stops listening. The trigger may be started again later.
  void stop();
}

/// A [GlobalTrigger] that watches every touch and click in the app.
///
/// It only observes: the app underneath still receives the same events.
abstract class PointerTrigger extends GlobalTrigger {
  void Function()? _open;

  /// Called for every pointer event, with positions in logical pixels.
  void onPointerEvent(PointerEvent event);

  /// Opens Dev Rig.
  void open() => _open?.call();

  @override
  void start(void Function() open) {
    _open = open;
    GestureBinding.instance.pointerRouter.addGlobalRoute(onPointerEvent);
  }

  @override
  void stop() {
    GestureBinding.instance.pointerRouter.removeGlobalRoute(onPointerEvent);
    _open = null;
  }
}

/// Opens Dev Rig when two fingers are held still on the screen.
///
/// The default [duration] is just under Flutter's long press, and the touches
/// are cancelled when it fires, so widgets underneath don't normally react.
class TwoFingerLongPress extends PointerTrigger {
  TwoFingerLongPress({
    this.duration = const Duration(milliseconds: 450),
    this.tolerance = 24,
  });

  final Duration duration;

  /// How far each finger may drift, in logical pixels.
  final double tolerance;

  final _fingers = <int, Offset>{};
  Timer? _timer;

  /// Set once a touch sequence can't match, until every finger is lifted.
  var _rejected = false;

  @override
  void onPointerEvent(PointerEvent event) {
    if (event.kind != PointerDeviceKind.touch) return;
    if (event is PointerDownEvent) {
      _fingers[event.pointer] = event.position;
      if (_fingers.length > 2) _reject();
      if (_fingers.length == 2 && !_rejected) _timer = Timer(duration, _fire);
    } else if (event is PointerMoveEvent) {
      final start = _fingers[event.pointer];
      if (start != null && (event.position - start).distance > tolerance) {
        _reject();
      }
    } else if (event is PointerUpEvent || event is PointerCancelEvent) {
      if (_fingers.remove(event.pointer) == null) return;
      _reject();
      if (_fingers.isEmpty) _rejected = false;
    }
  }

  void _reject() {
    _timer?.cancel();
    _rejected = true;
  }

  void _fire() {
    for (final pointer in _fingers.keys.toList()) {
      GestureBinding.instance.cancelPointer(pointer);
    }
    open();
  }

  @override
  void stop() {
    _timer?.cancel();
    _fingers.clear();
    _rejected = false;
    super.stop();
  }
}

/// Opens Dev Rig after several fast taps in the same spot.
///
/// The taps also reach the app. If people tap one of your buttons this quickly,
/// raise [count], limit it with [area], or leave this trigger out.
class RapidTaps extends PointerTrigger {
  RapidTaps({
    this.count = 5,
    this.within = const Duration(milliseconds: 1500),
    this.radius = 40,
    this.area,
  }) : assert(count > 1);

  final int count;

  /// The longest time from the first tap to the last.
  final Duration within;

  /// How far apart the taps may be, in logical pixels.
  final double radius;

  /// Limits the trigger to part of the screen, in logical pixels from the top
  /// left. Null means anywhere.
  final Rect? area;

  final _taps = <({Offset position, Duration time})>[];
  PointerDownEvent? _down;

  @override
  void onPointerEvent(PointerEvent event) {
    if (event is PointerDownEvent) {
      if (_down != null) return _reset(); // A second finger isn't a tap.
      _down = event;
    } else if (event is PointerCancelEvent) {
      _reset();
    } else if (event is PointerUpEvent) {
      final down = _down;
      _down = null;
      if (down == null || down.pointer != event.pointer) return;
      _onTap(down, event);
    }
  }

  void _onTap(PointerDownEvent down, PointerUpEvent up) {
    final position = down.position;
    final held = up.timeStamp - down.timeStamp;
    if ((up.position - position).distance > kTouchSlop ||
        held >= kLongPressTimeout ||
        !(area?.contains(position) ?? true)) {
      _taps.clear();
      return;
    }
    _taps
      ..removeWhere(
        (tap) =>
            up.timeStamp - tap.time > within ||
            (tap.position - position).distance > radius,
      )
      ..add((position: position, time: down.timeStamp));
    if (_taps.length < count) return;
    _taps.clear();
    open();
  }

  void _reset() {
    _down = null;
    _taps.clear();
  }

  @override
  void stop() {
    _reset();
    super.stop();
  }
}
