import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;

import 'app_snapshot.dart';
import 'units.dart';

/// Turns a flat shape into a solid one.
///
/// Marching squares traces the outline for the walls, and the shape itself is
/// the texture of the two faces. It works for any glyph, icon, or button.
///
/// The result lies face up with its bottom edge on the X axis, so turning it
/// 90 degrees around X stands it up facing +Z, like a page of a pop-up book.
class Extruded {
  Extruded._(this.node, this._materials);

  final Node node;
  final List<PhysicallyBasedMaterial> _materials;

  static Future<Extruded> build(
    GlyphMask mask, {
    required double depth,
    required String name,
  }) async {
    final texture = await Texture2D.fromImage(mask.image);
    mask.image.dispose();
    final walls = PhysicallyBasedMaterial();
    final faces = PhysicallyBasedMaterial(baseColorTexture: texture)
      ..alphaMode = AlphaMode.mask;
    final node = Node(name: name)
      ..add(Node(mesh: Mesh(_walls(mask, depth), walls)))
      ..add(Node(mesh: Mesh(_faces(mask, depth), faces)));
    return Extruded._(node, [walls, faces]);
  }

  void paint({
    required vm.Vector3 color,
    required vm.Vector3 glow,
    double roughness = 0.35,
  }) {
    for (final m in _materials) {
      m
        ..baseColorFactor = vm.Vector4(color.x, color.y, color.z, 1)
        ..emissiveFactor = vm.Vector4(glow.x, glow.y, glow.z, 1)
        ..metallicFactor = 0
        ..roughnessFactor = roughness;
    }
  }

  /// Mask pixel to model space. The bottom edge lands on z = 0.
  static double _x(GlyphMask m, double px) =>
      (px - m.width / 2) / m.scale * kUnit;
  static double _z(GlyphMask m, double py) =>
      (py - m.height + GlyphMask.margin) / m.scale * kUnit;

  static MeshGeometry _faces(GlyphMask m, double depth) {
    final l = _x(m, 0), r = _x(m, m.width.toDouble());
    final t = _z(m, 0), b = _z(m, m.height.toDouble());
    return MeshGeometry.fromArrays(
      positions: Float32List.fromList([
        for (final y in [0.0, -depth]) ...[l, y, t, r, y, t, r, y, b, l, y, b],
      ]),
      normals: Float32List.fromList([
        for (final n in [1.0, -1.0])
          for (var i = 0; i < 4; i++) ...[0, n, 0],
      ]),
      texCoords: Float32List.fromList([
        for (var i = 0; i < 2; i++) ...[0, 0, 1, 0, 1, 1, 0, 1],
      ]),
      indices: const [0, 3, 1, 1, 3, 2, 4, 5, 7, 5, 6, 7],
    );
  }

  static MeshGeometry _walls(GlyphMask m, double depth) {
    final positions = <double>[];
    final normals = <double>[];
    final indices = <int>[];
    const level = 127.5;
    double at(int x, int y) => m.alpha[y * m.width + x].toDouble();

    // Outward is where the shape fades, which also keeps curves smooth.
    vm.Vector2 outward(double x, double y) {
      final xi = x.round().clamp(1, m.width - 2);
      final yi = y.round().clamp(1, m.height - 2);
      final g = vm.Vector2(
        at(xi - 1, yi) - at(xi + 1, yi),
        at(xi, yi - 1) - at(xi, yi + 1),
      );
      return g.length2 == 0 ? vm.Vector2(0, 0) : g.normalized();
    }

    void wall(vm.Vector2 p, vm.Vector2 q) {
      var n = vm.Vector2(q.y - p.y, p.x - q.x);
      if (n.length2 < 1e-9) return;
      n = n.normalized();
      var a = p, b = q;
      final np = outward(p.x, p.y);
      if (n.dot(np + outward(q.x, q.y)) < 0) {
        n = -n;
        a = q;
        b = p;
      }
      final base = positions.length ~/ 3;
      for (final c in [a, b]) {
        var s = outward(c.x, c.y);
        if (s.dot(n) < 0.3) s = n;
        for (final y in [0.0, -depth]) {
          // Texels are sampled at their centers.
          positions.addAll([_x(m, c.x + 0.5), y, _z(m, c.y + 0.5)]);
          normals.addAll([s.x, 0, s.y]);
        }
      }
      indices.addAll([base, base + 2, base + 1, base + 2, base + 3, base + 1]);
    }

    for (var y = 0; y < m.height - 1; y++) {
      for (var x = 0; x < m.width - 1; x++) {
        final a = at(x, y), b = at(x + 1, y);
        final c = at(x + 1, y + 1), d = at(x, y + 1);
        final hits = <vm.Vector2>[];
        void edge(double v0, double v1, double x0, double y0, bool across) {
          if ((v0 > level) == (v1 > level)) return;
          final t = (level - v0) / (v1 - v0);
          hits.add(vm.Vector2(across ? x0 + t : x0, across ? y0 : y0 + t));
        }

        edge(a, b, x + 0.0, y + 0.0, true);
        edge(b, c, x + 1.0, y + 0.0, false);
        edge(d, c, x + 0.0, y + 1.0, true);
        edge(a, d, x + 0.0, y + 0.0, false);
        if (hits.length == 2) wall(hits[0], hits[1]);
        if (hits.length == 4) {
          wall(hits[0], hits[1]);
          wall(hits[2], hits[3]);
        }
      }
    }
    return MeshGeometry.fromArrays(
      positions: Float32List.fromList(positions),
      normals: Float32List.fromList(normals),
      indices: indices,
    );
  }
}

/// Lying at 0, standing at 1.
vm.Quaternion hinge(double t) =>
    vm.Quaternion.axisAngle(vm.Vector3(1, 0, 0), t * math.pi / 2);
