import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_scene/scene.dart';

import 'app_snapshot.dart';
import 'entering_message.dart';
import 'keyboard_hints.dart';
import 'player.dart';
import 'ribbon.dart';
import 'timeline.dart';
import 'touch_controls.dart';
import 'world.dart';

/// Wraps the counter app and hides a way in behind its DEBUG ribbon.
///
/// The app under it is the real one and stays alive the whole time: jumping on
/// the button in 3D calls its own `onPressed`, and the number that falls from
/// the sky is the one it just built. Escape, or the back button on Android,
/// brings the flat app back.
class InsideTheCounter extends StatefulWidget {
  const InsideTheCounter({
    super.key,
    required this.child,
    this.freezeAt,
    this.film,
  });

  final Widget child;

  /// Only for recording. Shows the animation at this exact second instead of
  /// playing it, so a video can be rendered frame by frame. Null in the app.
  final ValueNotifier<double>? freezeAt;

  /// Only for recording. Moves the camera after the landing, in place of the
  /// player, given the scene and the time in seconds. Null in the app.
  final Eye Function(CounterWorld world, double t)? film;

  @override
  State<InsideTheCounter> createState() => InsideTheCounterState();
}

class InsideTheCounterState extends State<InsideTheCounter>
    with WidgetsBindingObserver {
  final _boundary = GlobalKey();
  final _app = GlobalKey();
  final _down = <int, Offset>{};
  CounterWorld? _world;
  Player? _player;
  Eye? _eye;
  double _time = 0;

  /// From the tap on the ribbon until the first frame in 3D.
  bool _entering = false;
  bool _landed = false;

  /// What had focus in the flat app, to give it back on the way out.
  FocusNode? _focus;

  /// Where and when the way back started.
  ({double at, double pose, Eye eye})? _return;
  bool _leaving = false;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    WidgetsBinding.instance.removeObserver(this);
    _world?.scene.dispose();
    super.dispose();
  }

  static bool get _isPhone =>
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;

  /// Android's back button leaves the 3D world before it leaves the app.
  @override
  Future<bool> didPopRoute() async {
    if (_world == null) return false;
    leave();
    return true;
  }

  /// Without this Android closes the app on its own, and never asks.
  void _handleBack(bool handle) {
    if (defaultTargetPlatform == TargetPlatform.android) {
      SystemNavigator.setFrameworkHandlesBack(handle);
    }
  }

  bool _onKey(KeyEvent event) {
    if (_world == null) return false;
    if (event is KeyDownEvent) {
      if (event.logicalKey == LogicalKeyboardKey.space && !_leaving) {
        _player?.jump();
      }
      if (event.logicalKey == LogicalKeyboardKey.escape) leave();
    }
    // Handled, as far as the system is concerned. Flutter still offers the key
    // to whatever has focus, so ExcludeFocus keeps it from the flat app.
    return true;
  }

  Future<void> enter() async {
    if (_entering || _world != null) return;
    setState(() => _entering = true);
    try {
      await _build();
    } catch (_) {
      // Back to the flat app, ready for another try.
      if (mounted) setState(() => _entering = false);
      rethrow;
    }
  }

  Future<void> _build() async {
    // Building blocks the app for a moment. The message has to be fully on
    // screen by then.
    await WidgetsBinding.instance.endOfFrame;
    await Future<void>.delayed(
      EnteringMessage.fade + const Duration(milliseconds: 50),
    );
    if (!mounted) return;
    final ratio = View.of(context).devicePixelRatio;
    final snapshot = await AppSnapshot.take(
      _boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary,
      _app.currentContext! as Element,
      ratio,
    );
    final world = await CounterWorld.build(snapshot);
    if (!mounted) return world.scene.dispose();
    _focus = FocusManager.instance.primaryFocus;
    _handleBack(true);
    setState(() {
      _time = 0;
      _landed = false;
      _return = null;
      _leaving = false;
      _player = null;
      _eye = world.dive(0);
      _world = world;
    });
  }

  /// Everything lies down, the page closes over it, and the ribbon comes back.
  Future<void> leave() async {
    final world = _world;
    if (world == null || _leaving) return;
    setState(() => _leaving = true);
    // The real app went on counting under all this.
    final page = await AppSnapshot.capturePage(
      _boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary,
      View.of(context).devicePixelRatio,
    );
    await world.setPage(page);
    if (_world != world) return;
    _return = (at: _time, pose: _time, eye: _eye!);
  }

  void _close() {
    final world = _world;
    // Not while the scene is in the middle of its own frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _world != world) return;
      setState(() => _world = null);
      _handleBack(false);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        world?.scene.dispose();
        if (_focus?.context?.mounted ?? false) _focus!.requestFocus();
        _focus = null;
      });
    });
  }

  void _tick(Duration _, double dt) {
    final world = _world;
    if (world == null) return;
    if (_entering) setState(() => _entering = false);
    final freeze = widget.freezeAt;
    _time = freeze?.value ?? _time + dt.clamp(0, 1 / 20);
    if (_time >= Timeline.impact && !_landed) {
      _landed = true;
      press();
    }
    final film = widget.film;
    if (_return case final back?) {
      final since = _time - back.at;
      _eye = Return.eye(since, back.eye, world.dive(0));
      world.update(_time, _eye!, pose: Return.pose(since, back.pose));
      if (since >= Return.length) _close();
      return;
    }
    if (film != null && _time >= Timeline.landed) {
      _eye = film(world, _time);
      return world.update(_time, _eye!);
    }
    if (_time >= Timeline.landed) {
      if (_player == null) {
        // Rebuilds too, to bring in the touch controls.
        setState(() => _player = Player(world, world.dive(Timeline.landed)));
      }
      final player = _player!;
      if (player.step(dt.clamp(0, 1 / 20))) press();
      _eye = player.eye;
    } else {
      _eye = world.dive(_time);
    }
    world.update(_time, _eye!);
  }

  /// What landing on the button does: the real app counts one more.
  void press() {
    final world = _world!;
    HapticFeedback.mediumImpact();
    world
      ..pressed(_time)
      ..snapshot.press();
    // The number is ready once the real app has built and laid it out.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_world != world) return;
      final count = AppSnapshot.readCount(_app.currentContext! as Element);
      world.setCount(count, () => _time);
    });
  }

  @override
  Widget build(BuildContext context) {
    final world = _world;
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Listener(
            onPointerDown: (e) => _down[e.pointer] = e.localPosition,
            onPointerUp: (e) {
              final from = _down.remove(e.pointer);
              final size = context.size!;
              final top = MediaQuery.paddingOf(context).top;
              if (from != null &&
                  Ribbon.hit(from, size, top: top) &&
                  Ribbon.hit(e.localPosition, size, top: top)) {
                enter();
              }
            },
            child: Stack(
              fit: StackFit.expand,
              children: [
                RepaintBoundary(
                  key: _boundary,
                  child: CustomPaint(
                    foregroundPainter: const RibbonPainter(shadow: true),
                    child: ExcludeFocus(
                      excluding: world != null,
                      child: KeyedSubtree(key: _app, child: widget.child),
                    ),
                  ),
                ),
                const IgnorePointer(
                  child: CustomPaint(painter: RibbonPainter(shadow: false)),
                ),
              ],
            ),
          ),
          if (world != null)
            Listener(
              behavior: HitTestBehavior.opaque,
              onPointerMove: (e) => _player?.look(e.delta),
              child: SceneView(
                world.scene,
                warmUp: true,
                onTick: _tick,
                cameraBuilder: (_) => _eye!.camera,
              ),
            ),
          if (_player case final player? when world != null && !_leaving)
            if (_isPhone)
              TouchControls(
                onMove: (stick) => player.stick = stick,
                onJump: player.jump,
                onLeave: leave,
              )
            else
              KeyboardHints(onLeave: leave),
          EnteringMessage(visible: _entering),
        ],
      ),
    );
  }
}
