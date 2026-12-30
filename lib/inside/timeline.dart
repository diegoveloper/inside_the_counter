import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;

import 'units.dart';

/// The whole trip as a function of time, so any frame can be drawn on its own.
abstract final class Timeline {
  static const peelEnd = 1.45;
  static const diveStart = 1.0;

  /// Feet on the button. It counts, like any other press.
  static const impact = 5.2;

  /// Head up again, and the player takes over.
  static const landed = 6.5;

  static double peel(double t) => _in(span(t, 0.0, peelEnd));
  static double flight(double t) => span(t, peelEnd - 0.1, 3.0);

  /// How far the night has eaten the 2D page, from the ribbon's hole.
  static double burn(double t) {
    final x = span(t, 1.4, 3.0);
    return x * x * (1.6 - 0.6 * x);
  }

  /// Falls under the page, before the burn uncovers anything.
  static double night(double t) => smooth(span(t, 1.0, 1.4));

  /// How much the button gives, [press] seconds after being stepped on.
  static double dip(double press) => press <= 0 || press >= 0.6
      ? 0
      : math.sin(math.pow(press / 0.6, 0.6) * math.pi) * 0.8;
  static double appBar(double t) => smooth(span(t, 2.1, 4.3));
  static double fab(double t) => smooth(span(t, 3.0, 4.6));
  static double message(double t) => _overshoot(span(t, 3.2, 4.7));
  static double count(double t) => _overshoot(span(t, 2.7, 4.5));
  static double title(double t) => _overshoot(span(t, 3.4, 5.0));
}

/// The way back: the same trip in reverse, at its own pace.
abstract final class Return {
  static const length = 4.5;

  /// The camera is home before the page closes, so nothing moves after it.
  static const _home = 3.0;

  /// The moment of the trip that things stand at, [since] seconds after leaving.
  static double pose(double since, double from) {
    const keys = [
      (0.0, Timeline.landed),
      (0.4, 5.6),
      (2.1, 3.0),
      (3.3, 1.45),
      (length, 0.0),
    ];
    for (var i = 1; i < keys.length; i++) {
      final (t0, a) = keys[i - 1];
      final (t1, b) = keys[i];
      if (since < t1) {
        return math.min(from, a + (b - a) * span(since, t0, t1));
      }
    }
    return 0;
  }

  /// From wherever the player was, up to where the page fills the screen.
  static Eye eye(double since, Eye from, Eye top) {
    final p = smooth(smooth(span(since, 0, _home)));
    // The short way around, however much the player has turned.
    final yaw = math.atan2(math.sin(from.yaw), math.cos(from.yaw));
    return Eye(
      from.position + (top.position - from.position) * p,
      yaw * (1 - p),
      from.pitch + (top.pitch - from.pitch) * smooth(span(p, 0, 0.8)),
      roll: math.sin(p * math.pi) * 0.25,
      fov: from.fov + (top.fov - from.fov) * p,
    );
  }
}

/// Where the player's eyes are.
class Eye {
  Eye(this.position, this.yaw, this.pitch, {this.roll = 0, this.fov = 60});

  final vm.Vector3 position;
  final double yaw;
  final double pitch;
  final double roll;
  final double fov;

  static const height = 2.2;
  static const startFov = 50.0;
  static const endFov = 76.0;

  vm.Vector3 get forward => vm.Vector3(
    math.sin(yaw) * math.cos(pitch),
    math.sin(pitch),
    -math.cos(yaw) * math.cos(pitch),
  );

  PerspectiveCamera get camera {
    final f = forward;
    // The derivative of forward by pitch. Unlike world up, it also holds when
    // looking straight down, which is how the whole thing starts.
    final up = vm.Vector3(
      -math.sin(yaw) * math.sin(pitch),
      math.cos(pitch),
      math.cos(yaw) * math.sin(pitch),
    );
    final rolled = vm.Quaternion.axisAngle(f, roll).rotated(up);
    return PerspectiveCamera(
      fovRadiansY: fov * vm.degrees2Radians,
      position: position,
      target: position + f,
      up: rolled,
    );
  }

  /// From above, where the page fills the screen exactly, down to the ground.
  factory Eye.dive(double t, Size page, vm.Vector3 button) {
    final deep = page.height * kUnit;
    final top = deep / 2 / math.tan(startFov / 2 * vm.degrees2Radians);
    final s = span(t, Timeline.diveStart, Timeline.impact);
    // Leaves slowly and arrives at full speed: this is a fall.
    final p = s * s * (1.7 - 0.7 * s);
    final up = smooth(span(t, Timeline.impact + 0.1, Timeline.landed));

    final end =
        button + vm.Vector3(0, height - Timeline.dip(t - Timeline.impact), 0);
    final position = _bezier(
      vm.Vector3(0, top, 0),
      vm.Vector3(-6, top * 0.55, deep * 0.7),
      vm.Vector3(button.x - 2, 26, deep * 0.6),
      end,
      p,
    );
    // The whole page, then the button coming closer, then the horizon.
    final ahead = vm.Vector3(1.8, 11, 0);
    final aim = smooth(span(s, 0.45, 1));
    final near = vm.Vector3(button.x - 3, 0, button.z - 9);
    final look = near * (aim * (1 - up)) + ahead * up;
    final d = look - position;
    final flat = math.sqrt(d.x * d.x + d.z * d.z);
    // Two bumps: the ribbon coming loose, and the landing.
    final kick =
        0.35 * _bump(t, Timeline.peelEnd, 0.35) +
        0.5 * _bump(t, Timeline.impact, 0.45);
    return Eye(
      position +
          vm.Vector3(math.sin(t * 61), math.sin(t * 47), math.sin(t * 53)) *
              kick,
      flat < 1e-3 ? 0 : math.atan2(d.x, -d.z),
      math.atan2(d.y, flat),
      roll: math.sin(p * math.pi) * -0.22,
      fov:
          startFov +
          (endFov - startFov) * smooth(p) +
          14 * math.sin(p * math.pi),
    );
  }
}

double span(double t, double from, double to) =>
    ((t - from) / (to - from)).clamp(0.0, 1.0);
double smooth(double x) => x * x * (3 - 2 * x);
double _in(double x) => x * x * (2.2 - 1.2 * x);
double _overshoot(double x) {
  const c = 1.4;
  final y = x - 1;
  return x == 0 ? 0 : 1 + (c + 1) * y * y * y + c * y * y;
}

double _bump(double t, double at, double width) {
  final x = (t - at) / width;
  return x < 0 || x > 1 ? 0 : (1 - x) * (1 - x);
}

vm.Vector3 _bezier(
  vm.Vector3 a,
  vm.Vector3 b,
  vm.Vector3 c,
  vm.Vector3 d,
  double t,
) {
  final u = 1 - t;
  return a * (u * u * u) +
      b * (3 * u * u * t) +
      c * (3 * u * t * t) +
      d * (t * t * t);
}
