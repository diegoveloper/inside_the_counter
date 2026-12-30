import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;

import 'units.dart';

/// Flutter's DEBUG banner, same numbers as `BannerPainter`.
abstract final class Ribbon {
  static const rect = Rect.fromLTWH(-40, 28, 80, 12);
  static const red = Color(0xA0B71C1C);
  static const _shadow = BoxShadow(color: Color(0x7F000000), blurRadius: 6);

  static void toCorner(Canvas canvas, Size size) => canvas
    ..translate(size.width, 0)
    ..rotate(math.pi / 4);

  static void paintFace(Canvas canvas) {
    canvas.drawRect(rect, Paint()..color = red);
    final text = TextPainter(
      text: const TextSpan(
        text: 'DEBUG',
        style: TextStyle(
          color: Color(0xFFFFFFFF),
          fontSize: 12 * 0.85,
          fontWeight: FontWeight.w900,
          height: 1,
        ),
      ),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
    )..layout(minWidth: rect.width, maxWidth: rect.width);
    text.paint(
      canvas,
      rect.topLeft + Offset(0, (rect.height - text.height) / 2),
    );
    text.dispose();
  }

  /// Whether a tap at [position] is on the ribbon.
  ///
  /// Android keeps the taps on its status bar, which covers most of the ribbon.
  /// So the corner right below the bar, [top] pixels down, counts too.
  static bool hit(Offset position, Size size, {double top = 0}) {
    final below = Rect.fromLTWH(size.width - 56, top, 56, 32);
    if (top > 0 && below.contains(position)) return true;
    final d = position - Offset(size.width, 0);
    final along = (d.dx + d.dy) * math.sqrt1_2;
    final across = (d.dy - d.dx) * math.sqrt1_2;
    return rect.inflate(6).contains(Offset(along, across));
  }

  /// The face over [under], sharp enough to fly right past the camera.
  static Future<ui.Image> face(Color under) {
    const scale = 14.0;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)
      ..scale(scale)
      ..translate(-rect.left, -rect.top)
      ..drawRect(rect, Paint()..color = under)
      // The real one is see-through, and its own shadow darkens it.
      ..drawRect(rect, _shadow.toPaint());
    paintFace(canvas);
    return recorder.endRecording().toImage(
      (rect.width * scale).round(),
      (rect.height * scale).round(),
    );
  }
}

class RibbonPainter extends CustomPainter {
  const RibbonPainter({required this.shadow});

  /// The shadow belongs to the page and stays there; the face peels off.
  final bool shadow;

  @override
  void paint(Canvas canvas, Size size) {
    Ribbon.toCorner(canvas, size);
    if (shadow) {
      canvas.drawRect(Ribbon.rect, Ribbon._shadow.toPaint());
    } else {
      Ribbon.paintFace(canvas);
    }
  }

  @override
  bool? hitTest(Offset position) => false;

  @override
  bool shouldRepaint(RibbonPainter old) => old.shadow != shadow;
}

/// The same ribbon as a strip of mesh that curls like a sticker.
class RibbonMesh {
  RibbonMesh(ui.Image image, Texture2D texture, Size page) {
    final uv = Float32List(_count * 2);
    final front = <int>[];
    final back = <int>[];
    for (var i = 0; i <= _steps; i++) {
      for (var j = 0; j < 2; j++) {
        uv[(i * 2 + j) * 2] = i / _steps;
        uv[(i * 2 + j) * 2 + 1] = j.toDouble();
      }
      if (i == _steps) break;
      final a = i * 2, b = a + 1, c = a + 2, d = a + 3;
      front.addAll([a, b, c, c, b, d]);
      back.addAll([a, c, b, c, d, b]);
    }
    MeshGeometry side(List<int> indices) => MeshGeometry.fromArrays(
      positions: _positions,
      normals: _normals,
      texCoords: uv,
      colors: _colors,
      indices: indices,
      storage: GeometryStorage.updatable,
    );
    curl(0);
    _front = side(front);
    _back = side(back);
    node = Node(name: 'DEBUG ribbon')
      ..frustumCulled = false
      ..add(
        Node(
          mesh: Mesh(
            _front,
            UnlitMaterial(colorTexture: texture)..displayReferred = true,
          ),
        ),
      )
      ..add(
        Node(
          mesh: Mesh(
            _back,
            UnlitMaterial()
              ..displayReferred = true
              ..baseColorFactor = const Color(0xFFE9DDDD).toLinearRgba(),
          ),
        ),
      );
    // The strip is built around its own middle, laid out along +X.
    final middle = Ribbon.rect.center.dy * math.sqrt1_2;
    rest = vm.Vector3(
      worldX(page.width - middle, page),
      0.06,
      worldZ(middle, page),
    );
    node
      ..position = rest
      ..rotation = lying;
    image.dispose();
  }

  static const _steps = 72;
  static const _count = (_steps + 1) * 2;
  static final lying = vm.Quaternion.axisAngle(
    vm.Vector3(0, 1, 0),
    -math.pi / 4,
  );

  late final Node node;
  late final vm.Vector3 rest;
  late final MeshGeometry _front;
  late final MeshGeometry _back;
  final _positions = Float32List(_count * 3);
  final _normals = Float32List(_count * 3);
  final _colors = Float32List(_count * 4);
  bool _ready = false;

  /// Peels from the left end. [amount] 0 is flat, 1 is fully off the page.
  void curl(double amount, {double flutter = 0, double time = 0}) {
    final length = Ribbon.rect.width * kUnit;
    final half = Ribbon.rect.height * kUnit / 2;
    final contact = -length / 2 + length * amount;
    const radius = 1.5;
    final maxAngle = math.min(2.1, amount * 9);
    for (var i = 0; i <= _steps; i++) {
      final x = -length / 2 + length * i / _steps;
      final lifted = math.max(0.0, contact - x);
      final angle = math.min(lifted / radius, maxAngle);
      final straight = math.max(0.0, lifted - radius * maxAngle);
      var px = lifted == 0
          ? x
          : contact - radius * math.sin(angle) - straight * math.cos(angle);
      var py = lifted == 0
          ? 0.0
          : radius * (1 - math.cos(angle)) + straight * math.sin(angle);
      var slope = -angle;
      if (flutter > 0) {
        // In the air it opens again and waves like a strip of paper.
        final wave = x * 1.3 - time * 11;
        px = px * (1 - flutter) + x * 0.96 * flutter;
        py = py * (1 - flutter) + math.sin(wave) * 0.55 * flutter;
        slope =
            slope * (1 - flutter) + math.atan(0.7 * math.cos(wave)) * flutter;
      }
      final nx = -math.sin(slope), ny = math.cos(slope);
      // The light is up and to the left, so the bend reads from above.
      final light = (0.62 + 0.38 * (ny.abs() * 0.9 - nx * 0.45)).clamp(
        0.3,
        1.0,
      );
      final shade = lifted == 0 && flutter == 0 ? 1.0 : light;
      for (var j = 0; j < 2; j++) {
        final v = i * 2 + j;
        _positions
          ..[v * 3] = px
          ..[v * 3 + 1] = py
          ..[v * 3 + 2] = j == 0 ? -half : half;
        _normals
          ..[v * 3] = nx
          ..[v * 3 + 1] = ny
          ..[v * 3 + 2] = 0;
        _colors
          ..[v * 4] = shade
          ..[v * 4 + 1] = shade
          ..[v * 4 + 2] = shade
          ..[v * 4 + 3] = 1;
      }
    }
    if (_ready) {
      for (final g in [_front, _back]) {
        g
          ..updatePositions(_positions)
          ..updateNormals(_normals)
          ..updateColors(_colors);
      }
    }
    _ready = true;
  }
}
