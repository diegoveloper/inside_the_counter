import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;

import 'app_snapshot.dart';
import 'extrude.dart';
import 'ribbon.dart';
import 'timeline.dart';
import 'units.dart';

/// The counter app as a place.
class CounterWorld {
  CounterWorld._(this.snapshot);

  final AppSnapshot snapshot;
  final Scene scene = Scene();

  static const appBarHeight = 9.0;
  static const fabHeight = 1.5;
  static const _countScale = 3.2;
  static const _titleScale = 1.7;

  late final RibbonMesh _ribbon;
  late final Node _page;
  late final MeshGeometry _pageMesh;
  late final UnlitMaterial _pageInk;
  late final MeshGeometry _emberMesh;
  late final Float32List _pageColors;
  late final Float32List _emberColors;
  late final Float32List _pageReach;
  late final Node _appBar;
  late final Extruded _title;
  late final Extruded _message;
  late Extruded _count;
  Extruded? _oldCount;
  late final Extruded _fab;
  late final Extruded _plus;
  late final Node _dust;
  final _waves = <(Node, UnlitMaterial)>[];
  late final UnlitMaterial _beam;
  final _ground = PhysicallyBasedMaterial()..metallicFactor = 0;
  final _bar = PhysicallyBasedMaterial()..metallicFactor = 0;
  final _lights = <(PointLight, double, vm.Vector3, double)>[];
  final _sun = DirectionalLight(
    direction: vm.Vector3(-0.35, -1, -0.3),
    castsShadow: true,
    shadowMaxDistance: 130,
  );

  final _guides = Node(name: 'debug paint');
  final _guideInks = <(UnlitMaterial, double)>[];
  final _trim = UnlitMaterial();
  final _gridInks = <(UnlitMaterial, double)>[];

  /// When the button was pressed, and how far that press turns the colors.
  final _presses = <(double, double)>[];
  int _pressCount = 0;

  /// Degrees around the color wheel that each press adds. A full turn in four.
  static const _turns = [75.0, 95.0, 105.0, 85.0];
  static const _waveSpeed = 38.0;
  static const _waveLife = 2.4;
  double _droppedAt = -10;

  /// The platform's bounds on the ground.
  late final ui.Rect fabArea = _ground2(snapshot.fab);

  /// The top of the button once it has risen.
  late final button = vm.Vector3(
    fabArea.center.dx,
    fabHeight,
    fabArea.center.dy,
  );

  Eye dive(double t) => Eye.dive(t, snapshot.size, button);

  /// The far wall: nobody walks past the AppBar.
  late final double wallZ = worldZ(snapshot.appBar.bottom, snapshot.size);

  ui.Rect _ground2(ui.Rect r) => ui.Rect.fromLTRB(
    worldX(r.left, snapshot.size),
    worldZ(r.top, snapshot.size),
    worldX(r.right, snapshot.size),
    worldZ(r.bottom, snapshot.size),
  );

  static Future<CounterWorld> build(AppSnapshot s) async {
    await Scene.initializeStaticResources();
    final world = CounterWorld._(s);
    await world._build();
    return world;
  }

  Future<void> _build() async {
    final s = snapshot;
    final wide = s.size.width * kUnit, deep = s.size.height * kUnit;

    final masks = await Future.wait([
      s.title.rasterize(6),
      s.message.rasterize(6),
      s.count.rasterize(10),
      s.plus.rasterize(10),
      GlyphMask.paint(s.fab.size, 6, (canvas) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Offset.zero & s.fab.size,
            const Radius.circular(16),
          ),
          Paint()..color = const Color(0xFFFFFFFF),
        );
      }),
    ]);
    _title = await Extruded.build(masks[0], depth: 0.35, name: 'Text title');
    _message = await Extruded.build(masks[1], depth: 0.3, name: 'Text message');
    _count = await Extruded.build(masks[2], depth: 0.75, name: 'Text count');
    _plus = await Extruded.build(masks[3], depth: 0.4, name: 'Icon add');
    _fab = await Extruded.build(
      masks[4],
      depth: fabHeight + 0.2,
      name: 'FloatingActionButton',
    );

    // Scaffold: the ground. Its top sits a hair under everything else.
    scene.add(
      Node(
          name: 'Scaffold',
          mesh: Mesh(CuboidGeometry(vm.Vector3(wide, 3, deep)), _ground),
        )
        ..position = vm.Vector3(0, -1.53, 0)
        // The colored lights would show as hot spots on a floor this glossy.
        // It gets its color from what it reflects.
        ..lightChannelMask = 1,
    );

    // AppBar: a building, with its title as the sign on the roof.
    final bar = _ground2(s.appBar);
    _appBar = Node(name: 'AppBar');
    _appBar
      ..add(
        Node(
            mesh: Mesh(
              CuboidGeometry(
                vm.Vector3(bar.width - 0.04, appBarHeight, bar.height - 0.04),
              ),
              _bar,
            ),
          )
          ..position = vm.Vector3(
            bar.center.dx,
            -appBarHeight / 2,
            bar.center.dy,
          ),
      )
      ..add(_title.node);
    scene
      ..add(_appBar)
      ..add(_message.node)
      ..add(_count.node)
      ..add(_fab.node)
      ..add(_plus.node);

    final page = Offset.zero & s.size;
    final texts = s.message.rect.expandToInclude(s.count.rect);
    _guide(page.deflate(1.5));
    _guide(texts.inflate(3));
    _guide(s.message.rect);
    _guide(s.count.rect);
    _guide(s.fab.inflate(5));
    // From the page's edges to the centered column, like `Center` does.
    _guide(
      ui.Rect.fromLTRB(1.5, texts.top - 3, texts.left - 3, texts.bottom + 3),
    );
    _guide(
      ui.Rect.fromLTRB(
        texts.right + 3,
        texts.top - 3,
        s.size.width - 1.5,
        texts.bottom + 3,
      ),
    );
    scene.add(_guides);

    // A faint grid, so walking feels like moving.
    final grid = Node(name: 'grid');
    const cell = 50 * kUnit;
    for (var x = -(wide / 2 ~/ cell) * cell; x < wide / 2; x += cell) {
      grid.add(
        Node(
          mesh: Mesh(
            CuboidGeometry(vm.Vector3(0.05, 0.02, deep)),
            _ink(_gridInks, (x - button.x).abs()),
          ),
        )..position = vm.Vector3(x, 0, 0),
      );
    }
    for (var z = -(deep / 2 ~/ cell) * cell; z < deep / 2; z += cell) {
      grid.add(
        Node(
          mesh: Mesh(
            CuboidGeometry(vm.Vector3(wide, 0.02, 0.05)),
            _ink(_gridInks, (z - button.z).abs()),
          ),
        )..position = vm.Vector3(0, 0, z),
      );
    }
    scene.add(grid);

    // A line of light on the edges of the building.
    for (final y in [-0.06, 0.12 - appBarHeight]) {
      _appBar.add(
        Node(
          mesh: Mesh(CuboidGeometry(vm.Vector3(bar.width, 0.12, 0.12)), _trim),
        )..position = vm.Vector3(bar.center.dx, y, bar.bottom),
      );
    }

    final pageTexture = await Texture2D.fromImage(s.page);
    s.page.dispose();
    _buildPage(wide, deep);
    _pageInk = UnlitMaterial(colorTexture: pageTexture)
      ..displayReferred = true
      ..alphaMode = AlphaMode.blend
      ..renderOrder = 1;
    _page = Node(name: 'the 2D app', mesh: Mesh(_pageMesh, _pageInk))
      ..position = vm.Vector3(0, 0.05, 0)
      ..add(
        Node(
          name: 'embers',
          mesh: Mesh(
            _emberMesh,
            UnlitMaterial()
              ..alphaMode = AlphaMode.blend
              ..blending = MaterialBlending.additive
              ..baseColorFactor = vm.Vector4(0.6, 2.2, 5, 1)
              ..renderOrder = 2,
          ),
        )..position = vm.Vector3(0, 0.005, 0),
      );
    scene.add(_page);

    // Under the ribbon there is light.
    final corner = Node(name: 'light under the ribbon')
      ..position = vm.Vector3(
        worldX(s.size.width - Ribbon.rect.center.dy * math.sqrt1_2, s.size),
        0,
        worldZ(Ribbon.rect.center.dy * math.sqrt1_2, s.size),
      )
      ..rotation = RibbonMesh.lying;
    _beam = UnlitMaterial()
      ..alphaMode = AlphaMode.blend
      ..blending = MaterialBlending.additive
      ..doubleSided = true;
    corner.add(
      Node(
        mesh: Mesh(
          PlaneGeometry(
            width: Ribbon.rect.width * kUnit,
            depth: Ribbon.rect.height * kUnit,
          ),
          UnlitMaterial()..baseColorFactor = vm.Vector4(0.9, 3.2, 6, 1),
        ),
      )..position = vm.Vector3(0, 0.01, 0),
    );
    corner.add(Node(mesh: Mesh(_curtain(), _beam)));
    _appBar.add(corner);

    final face = await Ribbon.face(s.appBarColor);
    _ribbon = RibbonMesh(face, await Texture2D.fromImage(face), s.size);
    scene.add(_ribbon.node);

    _dust = _buildDust(wide, deep);
    scene.add(_dust);

    for (var i = 0; i < 3; i++) {
      final ink = UnlitMaterial()
        ..alphaMode = AlphaMode.blend
        ..blending = MaterialBlending.additive;
      final ring = Node(
        name: 'setState()',
        mesh: Mesh(
          RingGeometry(innerRadius: 0.965, outerRadius: 1, segments: 128),
          ink,
        ),
      )..visible = false;
      scene.add(ring);
      _waves.add((ring, ink));
    }

    _light(vm.Vector3(-7, 6, 9), const Color(0xFF8E6BFF), 170);
    _light(vm.Vector3(-9, 5, wallZ + 6), const Color(0xFF2FA8FF), 150);
    _light(vm.Vector3(10, 5, wallZ + 6), const Color(0xFF9A5CFF), 150);
    _light(
      vm.Vector3(fabArea.center.dx - 3, 5, fabArea.center.dy - 3),
      const Color(0xFFB08CFF),
      70,
    );

    scene
      ..directionalLight = _sun
      ..skybox = Skybox(
        GradientSkySource(
          zenithColor: vm.Vector3(0.002, 0.003, 0.012),
          horizonColor: vm.Vector3(0.03, 0.035, 0.12),
          groundColor: vm.Vector3(0.001, 0.001, 0.006),
          sunColor: vm.Vector3.zero(),
        ),
      )
      ..environmentSettings = (EnvironmentSettings(
        toneMapping: ToneMappingMode.aces,
        bloomEnabled: true,
        bloomThreshold: 1,
        bloomIntensity: 0.12,
        ambientOcclusionEnabled: true,
        ambientOcclusionRadius: 0.8,
        screenSpaceReflectionsEnabled: true,
        screenSpaceReflectionsMaxDistance: 60,
        screenSpaceReflectionsThickness: 3,
        screenSpaceReflectionsStride: 4,
        screenSpaceReflectionsMaxSteps: 240,
        screenSpaceReflectionsBlur: 0.6,
        vignetteEnabled: true,
        vignetteIntensity: 0,
        chromaticAberrationEnabled: true,
        chromaticAberrationIntensity: 0,
      )..skybox = scene.skybox);
    update(0, dive(0));
  }

  static const _across = 54, _along = 108;

  /// The page as a fine grid, so the night can eat it with a ragged edge.
  void _buildPage(double wide, double deep) {
    const count = (_across + 1) * (_along + 1);
    final positions = Float32List(count * 3), normals = Float32List(count * 3);
    final uv = Float32List(count * 2);
    final indices = <int>[];
    _pageColors = Float32List(count * 4)..fillRange(0, count * 4, 1);
    _emberColors = Float32List(count * 4);
    _pageReach = Float32List(count);
    final hole = Ribbon.rect.center.dy * math.sqrt1_2 * kUnit;
    for (var j = 0, v = 0; j <= _along; j++) {
      for (var i = 0; i <= _across; i++, v++) {
        final x = (i / _across - 0.5) * wide, z = (j / _along - 0.5) * deep;
        positions
          ..[v * 3] = x
          ..[v * 3 + 2] = z;
        normals[v * 3 + 1] = 1;
        uv
          ..[v * 2] = i / _across
          ..[v * 2 + 1] = j / _along;
        final dx = x - (wide / 2 - hole), dz = z - (hole - deep / 2);
        final away = math.sqrt(dx * dx + dz * dz);
        final angle = math.atan2(dz, dx);
        _pageReach[v] =
            away +
            math.min(1, away / 12) *
                (math.sin(angle * 9 + away * 0.10) * 1.6 +
                    math.sin(angle * 23 - away * 0.23) * 0.9 +
                    math.sin(x * 1.7 + z * 1.1) * 0.5);
        if (i == _across || j == _along) continue;
        final a = v, b = v + 1, c = v + _across + 1, d = c + 1;
        indices.addAll([a, c, b, b, c, d]);
      }
    }
    MeshGeometry mesh(Float32List colors) => MeshGeometry.fromArrays(
      positions: positions,
      normals: normals,
      texCoords: uv,
      colors: colors,
      indices: indices,
      storage: GeometryStorage.updatable,
    );
    _pageMesh = mesh(_pageColors);
    _emberMesh = mesh(_emberColors);
  }

  void _burn(double amount) {
    final front = amount * 108 - 4;
    for (var v = 0; v < _pageReach.length; v++) {
      final ahead = _pageReach[v] - front;
      _pageColors[v * 4 + 3] = smooth((ahead / 1.6).clamp(0.0, 1.0));
      final glow = amount == 0 ? 0.0 : (1 - (ahead - 1).abs() / 2.6);
      _emberColors
        ..[v * 4] = 1
        ..[v * 4 + 1] = 1
        ..[v * 4 + 2] = 1
        ..[v * 4 + 3] = glow <= 0 ? 0 : glow * glow;
    }
    _pageMesh.updateColors(_pageColors);
    _emberMesh.updateColors(_emberColors);
  }

  /// Sheets of light over the ribbon's hole, soft at the sides and the top.
  static MeshGeometry _curtain() {
    const height = 70.0;
    const across = 12;
    const up = 10;
    final half = Ribbon.rect.width * kUnit / 2;
    final positions = <double>[], colors = <double>[], indices = <int>[];
    for (final turn in [0.0, 0.5, -0.5]) {
      final base = positions.length ~/ 3;
      for (var j = 0; j <= up; j++) {
        for (var i = 0; i <= across; i++) {
          final u = i / across * 2 - 1, v = j / up;
          final x = u * half * (0.9 + v * 0.8);
          positions.addAll([
            x * math.cos(turn),
            v * height,
            x * math.sin(turn),
          ]);
          final side = math.pow(1 - u * u, 2), fade = math.pow(1 - v, 1.7);
          colors.addAll([1, 1, 1, (side * fade).toDouble()]);
          if (i == across || j == up) continue;
          final a = base + j * (across + 1) + i, b = a + across + 1;
          indices.addAll([a, a + 1, b, a + 1, b + 1, b]);
        }
      }
    }
    return MeshGeometry.fromArrays(
      positions: Float32List.fromList(positions),
      normals: Float32List.fromList([
        for (var i = 0; i < positions.length ~/ 3; i++) ...[0, 0, 1],
      ]),
      colors: Float32List.fromList(colors),
      indices: indices,
    );
  }

  UnlitMaterial _ink(List<(UnlitMaterial, double)> inks, double away) {
    final ink = UnlitMaterial();
    inks.add((ink, away));
    return ink;
  }

  /// The cyan guides of debug paint, on the ground.
  void _guide(ui.Rect px) {
    final r = _ground2(px);
    final ink = _ink(_guideInks, (r.center.dy - button.z).abs());
    void line(double x, double z, double w, double d) => _guides.add(
      Node(mesh: Mesh(CuboidGeometry(vm.Vector3(w, 0.05, d)), ink))
        ..position = vm.Vector3(x, 0.01, z),
    );
    const t = 0.07;
    line(r.center.dx, r.top, r.width + t, t);
    line(r.center.dx, r.bottom, r.width + t, t);
    line(r.left, r.center.dy, t, r.height - t);
    line(r.right, r.center.dy, t, r.height - t);
  }

  void _light(vm.Vector3 at, Color color, double power) {
    final light = PointLight(
      color: color.toLinearRgb(),
      range: 45,
      channelMask: 2,
    );
    scene.add(
      Node()
        ..position = at
        ..addComponent(PointLightComponent(light)),
    );
    final away = math.sqrt(
      math.pow(at.x - button.x, 2) + math.pow(at.z - button.z, 2),
    );
    _lights.add((light, power, color.toLinearRgb(), away));
  }

  Node _buildDust(double wide, double deep) {
    final random = math.Random(7);
    final dust = InstancedMesh(
      geometry: CuboidGeometry(vm.Vector3.all(0.07)),
      material: UnlitMaterial()..baseColorFactor = vm.Vector4(0.7, 1.4, 3, 1),
    );
    for (var i = 0; i < 700; i++) {
      dust.addInstance(
        vm.Matrix4.compose(
          vm.Vector3(
            (random.nextDouble() - 0.5) * wide * 2.4,
            math.pow(random.nextDouble(), 1.6) * 46 + 3,
            (random.nextDouble() - 0.5) * deep * 1.7,
          ),
          vm.Quaternion.euler(
            random.nextDouble() * 6,
            random.nextDouble() * 6,
            0,
          ),
          vm.Vector3.all(0.5 + random.nextDouble()),
        ),
      );
    }
    return Node(name: 'dust')..addComponent(InstancedMeshComponent(dust));
  }

  /// Poses everything for [t] seconds after the tap.
  ///
  /// [pose] is the moment of the trip things stand at, when it is not [t].
  void update(double t, Eye eye, {double? pose}) {
    final s = snapshot;
    final at = pose ?? t;
    final night = Timeline.night(at);

    // What `setState()` repaints: each press turns the colors, and they change
    // where its wave has already been.
    double turn(double away) {
      var degrees = 0.0;
      for (final (pressed, by) in _presses) {
        degrees +=
            by * smooth(span((t - pressed) * _waveSpeed - away, -2.0, 5.0));
      }
      return degrees;
    }

    vm.Vector3 dye(vm.Vector3 color, double away) =>
        _turnHue(color, turn(away));
    vm.Vector4 dye4(double r, double g, double b, double a, double away) {
      final c = dye(vm.Vector3(r, g, b), away);
      return vm.Vector4(c.x, c.y, c.z, a);
    }

    final wallAway = (wallZ - button.z).abs();

    // Ribbon: peels, comes loose, and flies past the camera.
    final flight = Timeline.flight(at);
    _ribbon.curl(Timeline.peel(at), flutter: smooth(flight), time: t);
    final f = eye.forward;
    final right = f.cross(eye.camera.up).normalized();
    final close =
        eye.position + f * (13 - 19 * flight) + right * (3.4 - flight);
    _ribbon.node
      ..visible = flight < 1
      ..position = _ribbon.rest + (close - _ribbon.rest) * smooth(flight)
      ..rotation =
          RibbonMesh.lying *
          vm.Quaternion.axisAngle(
            vm.Vector3(1, 0.25, 0.1).normalized(),
            flight * 4.2,
          );

    // The page as pixels, over the page as matter.
    final burn = Timeline.burn(at);
    _page.visible = burn < 1;
    if (_page.visible) _burn(burn);
    _dust
      ..visible = burn > 0.3
      ..rotation = vm.Quaternion.axisAngle(vm.Vector3(0, 1, 0), t * 0.012);

    _beam.baseColorFactor = dye4(
      0.2,
      0.8,
      1.7,
      0.75 * smooth(span(at, 0.4, 2.6)),
      wallAway,
    );

    // Day turns into night.
    _ground
      ..baseColorFactor = _mix(
        s.surface.toLinearRgba(),
        vm.Vector4(0.012, 0.013, 0.035, 1),
        night,
      )
      ..roughnessFactor = 0.9 - 0.72 * night;
    final barColor = s.appBarColor.toLinearRgba();
    _bar
      ..baseColorFactor = _mix(barColor, barColor * 0.55, night)
      ..emissiveFactor = barColor * (0.05 * night)
      ..roughnessFactor = 0.8 - 0.25 * night;
    _guides.visible = night > 0;
    for (final (ink, away) in _guideInks) {
      ink.baseColorFactor = dye4(0.05, 0.75, 1.15, 1, away) * night;
    }
    for (final (ink, away) in _gridInks) {
      ink.baseColorFactor = dye4(0.02, 0.07, 0.2, 1, away) * night;
    }
    _trim.baseColorFactor = _mix(
      barColor,
      dye4(0.9, 1.6, 4, 1, wallAway),
      night,
    );
    _sun
      ..intensity = 2.4 - 2.3 * night
      ..color = vm.Vector3(1 - 0.5 * night, 1 - 0.35 * night, 1);
    for (final (light, power, color, away) in _lights) {
      light
        ..intensity = power * night
        ..color = dye(color, away);
    }
    scene
      ..environmentIntensity = 1 - 0.82 * night
      ..postProcess.vignette.intensity = 0.35 * smooth(burn)
      ..postProcess.chromaticAberration.intensity =
          0.16 *
          math.sin(math.pi * span(t, Timeline.diveStart, Timeline.impact));

    // Everything stands up.
    final rise = Timeline.appBar(at) * appBarHeight;
    _appBar.position = vm.Vector3(0, rise, 0);
    final ink = vm.Vector3(0.012, 0.011, 0.014);
    // Everything `setState()` reaches lights up as the wave goes by.
    final press = _presses.isEmpty ? 100.0 : t - _presses.last.$1;
    double lit(double away) {
      var most = 1.0;
      for (final (pressed, _) in _presses) {
        final since = t - pressed;
        final d = (1 + since * _waveSpeed - away).abs() / 9;
        if (d > 1 || since > _waveLife) continue;
        most = math.max(most, 1 + 2.2 * (1 - d) * (1 - d));
      }
      return most;
    }

    void stand(
      Extruded text,
      ui.Rect rect,
      double up, {
      required double scale,
      required vm.Vector3 color,
      required vm.Vector3 glow,
      double drop = 0,
    }) {
      text.node
        ..position = vm.Vector3(
          worldX(rect.center.dx, s.size),
          drop,
          worldZ(rect.bottom, s.size),
        )
        ..rotation = hinge(up)
        ..scale = vm.Vector3.all(1 + (scale - 1) * up.clamp(0, 1));
      final away = (worldZ(rect.bottom, s.size) - button.z).abs();
      text.paint(
        color: ink + (dye(color, away) - ink) * night,
        glow: dye(glow, away) * (night * lit(away)),
      );
    }

    stand(
      _title,
      s.title.rect,
      Timeline.title(at),
      scale: _titleScale,
      color: vm.Vector3(0.8, 0.85, 1),
      glow: vm.Vector3(0.25, 0.8, 1.7),
    );
    stand(
      _message,
      s.message.rect,
      Timeline.message(at),
      scale: 1,
      color: vm.Vector3(0.8, 0.85, 1),
      glow: vm.Vector3(0.45, 0.6, 1.1),
    );
    final fall = t - _droppedAt;
    stand(
      _count,
      s.count.rect,
      Timeline.count(at),
      scale: _countScale,
      color: vm.Vector3(0.25, 0.12, 0.9),
      glow: vm.Vector3(0.22, 0.10, 1.05),
      drop: fall < 1.2 ? _bounce(math.max(0, fall) / 0.95) * 44 : 0,
    );

    // The old one goes down through the floor to make room.
    final old = _oldCount;
    if (old != null) {
      final sink = span(press, 0.05, 0.55);
      old.node.position = vm.Vector3(
        worldX(s.count.rect.center.dx, s.size),
        -11 * sink * sink,
        worldZ(s.count.rect.bottom, s.size),
      );
      if (sink == 1) {
        scene.remove(old.node);
        _oldCount = null;
      }
    }

    // The button gives under your weight.
    final dip = Timeline.dip(press);
    fabTop = Timeline.fab(at) * fabHeight - dip;
    final fab = s.fabColor.toLinearRgba();
    _fab
      ..node.position = vm.Vector3(
        worldX(s.fab.center.dx, s.size),
        fabTop,
        worldZ(s.fab.bottom, s.size),
      )
      ..paint(
        color: vm.Vector3(fab.x, fab.y, fab.z) * (1 - 0.55 * night),
        glow: vm.Vector3(0.10, 0.05, 0.32) * (night + dip * 2.5),
        roughness: 0.8 - 0.55 * night,
      );
    _plus
      ..node.position = vm.Vector3(
        worldX(s.plus.rect.center.dx, s.size),
        fabTop + 0.01 + 0.14 * Timeline.fab(at),
        worldZ(s.plus.rect.bottom, s.size),
      )
      ..paint(
        color: ink + (vm.Vector3(0.9, 0.95, 1) - ink) * night,
        glow: vm.Vector3(0.7, 1.4, 2.8) * (night * (1 + dip * 2)),
      );

    for (final (i, (ring, ink)) in _waves.indexed) {
      final n = _presses.length - 1 - i;
      final since = n < 0 ? _waveLife : t - _presses[n].$1;
      ring.visible = since >= 0 && since < _waveLife;
      if (!ring.visible) continue;
      final fade = 1 - since / _waveLife;
      ring
        ..position = vm.Vector3(button.x, 0.05 + i * 0.004, button.z)
        ..scale = vm.Vector3.all(1 + since * _waveSpeed);
      ink.baseColorFactor = dye4(1.2, 2.6, 6, fade * fade, 0);
    }
  }

  double fabTop = 0;

  /// The page as the real app shows it now, to come back to.
  Future<void> setPage(ui.Image page) async {
    _pageInk.baseColorTexture = await Texture2D.fromImage(page);
    page.dispose();
  }

  void pressed(double t) =>
      _presses.add((t, _turns[_pressCount++ % _turns.length]));

  static vm.Vector3 _turnHue(vm.Vector3 c, double degrees) {
    final most = math.max(c.x, math.max(c.y, c.z));
    if (most == 0 || degrees % 360 == 0) return c;
    final hsv = HSVColor.fromColor(
      Color.from(
        alpha: 1,
        red: c.x / most,
        green: c.y / most,
        blue: c.z / most,
      ),
    );
    final turned = hsv.withHue((hsv.hue + degrees) % 360).toColor();
    return vm.Vector3(turned.r, turned.g, turned.b) * most;
  }

  /// Swaps the number for the one the real app shows now. It lands from above.
  Future<void> setCount(Glyphs glyphs, double Function() now) async {
    final next = await Extruded.build(
      await glyphs.rasterize(10),
      depth: 0.75,
      name: 'Text count',
    );
    if (_oldCount != null) scene.remove(_oldCount!.node);
    _oldCount = _count;
    scene.add(next.node);
    _count = next;
    _droppedAt = now() + 0.3;
  }

  static double _bounce(double x) {
    if (x >= 1) return 0;
    const land = 0.55;
    if (x < land) return 1 - (x / land) * (x / land);
    final y = (x - land) / (1 - land);
    return 0.14 * 4 * y * (1 - y);
  }

  static vm.Vector4 _mix(vm.Vector4 a, vm.Vector4 b, double t) =>
      a + (b - a) * t;
}
