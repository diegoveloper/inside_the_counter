import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:vector_math/vector_math.dart' as vm;

import 'timeline.dart';
import 'units.dart';
import 'world.dart';

/// Walks around the page: WASD, arrows or the touch stick, and drag to look.
class Player {
  Player(this.world, Eye from)
    : _feet = from.position - vm.Vector3(0, Eye.height, 0),
      _yaw = from.yaw,
      _pitch = from.pitch;

  final CounterWorld world;
  vm.Vector3 _feet;
  final _velocity = vm.Vector3.zero();
  double _yaw;
  double _pitch;
  bool _jump = false;
  bool _standing = true;

  /// Where the touch stick points: right is +x, and back is +y.
  Offset stick = Offset.zero;

  static const _speed = 11.0;
  static const _gravity = 26.0;
  static const _jumpSpeed = 12.0;

  void look(Offset delta) {
    _yaw += delta.dx * 0.005;
    _pitch = (_pitch - delta.dy * 0.005).clamp(-1.4, 1.4);
  }

  void jump() => _jump = true;

  /// Moves [dt] seconds. True when the player just landed on the button.
  bool step(double dt) {
    final keys = HardwareKeyboard.instance.logicalKeysPressed;
    double axis(LogicalKeyboardKey a, LogicalKeyboardKey b) =>
        keys.contains(a) || keys.contains(b) ? 1 : 0;
    final ahead =
        axis(LogicalKeyboardKey.keyW, LogicalKeyboardKey.arrowUp) -
        axis(LogicalKeyboardKey.keyS, LogicalKeyboardKey.arrowDown) -
        stick.dy;
    final side =
        axis(LogicalKeyboardKey.keyD, LogicalKeyboardKey.arrowRight) -
        axis(LogicalKeyboardKey.keyA, LogicalKeyboardKey.arrowLeft) +
        stick.dx;
    final move =
        vm.Vector3(math.sin(_yaw), 0, -math.cos(_yaw)) * ahead +
        vm.Vector3(math.cos(_yaw), 0, math.sin(_yaw)) * side;
    if (move.length2 > 1) move.normalize();
    final ease = 1 - math.exp(-12 * dt);
    _velocity
      ..x += (move.x * _speed - _velocity.x) * ease
      ..z += (move.z * _speed - _velocity.z) * ease;

    final size = world.snapshot.size;
    final halfWide = size.width * kUnit / 2 - 0.6;
    final next = _feet + _velocity * dt;
    next
      ..x = next.x.clamp(-halfWide, halfWide)
      ..z = next.z.clamp(world.wallZ + 0.8, size.height * kUnit / 2 - 0.6);
    // The button is a step too tall to walk onto.
    bool over(vm.Vector3 p) =>
        world.fabArea.inflate(0.3).contains(Offset(p.x, p.z));
    if (over(next) && !over(_feet) && _feet.y < world.fabTop - 0.3) {
      next
        ..x = _feet.x
        ..z = _feet.z;
    }

    final floor = over(next) ? world.fabTop : 0.0;
    // The button sinks faster than a fall. Whoever stands on it goes along, or
    // it would come back up to meet them and count as another landing.
    final grounded = _standing && over(next) == over(_feet);
    if (grounded) {
      _velocity.y = _jump ? _jumpSpeed : 0;
      next.y = floor + _velocity.y * dt;
    } else {
      _velocity.y -= _gravity * dt;
      next.y = _feet.y + _velocity.y * dt;
    }
    _jump = false;
    var pressed = false;
    final landed = next.y <= floor;
    if (landed) {
      pressed = over(next) && _velocity.y < -3;
      next.y = floor;
      if (_velocity.y < 0) _velocity.y = 0;
    }
    _standing = _velocity.y <= 0 && (grounded || landed);
    _feet = next;
    return pressed;
  }

  Eye get eye =>
      Eye(_feet + vm.Vector3(0, Eye.height, 0), _yaw, _pitch, fov: Eye.endFov);
}
