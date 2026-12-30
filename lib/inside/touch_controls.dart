import 'package:flutter/widgets.dart';

/// A stick to walk, a button to jump, and one to leave, for phones.
///
/// Only the controls take touches. The rest of the screen still looks around,
/// so one thumb can walk while the other one turns.
class TouchControls extends StatelessWidget {
  const TouchControls({
    super.key,
    required this.onMove,
    required this.onJump,
    required this.onLeave,
  });

  /// From -1 to 1 on each axis: right is +x, and back is +y.
  final ValueChanged<Offset> onMove;
  final VoidCallback onJump;
  final VoidCallback onLeave;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      minimum: const EdgeInsets.all(24),
      child: Stack(
        children: [
          Align(
            alignment: Alignment.topLeft,
            child: _RoundButton(
              label: 'Leave',
              size: 48,
              icon: _Icon.close,
              onDown: onLeave,
            ),
          ),
          Align(
            alignment: Alignment.bottomLeft,
            child: _Stick(onMove: onMove),
          ),
          Align(
            alignment: Alignment.bottomRight,
            child: _RoundButton(
              label: 'Jump',
              size: 80,
              icon: _Icon.up,
              onDown: onJump,
            ),
          ),
        ],
      ),
    );
  }
}

const _fill = Color(0x26FFFFFF);
const _line = Color(0x80FFFFFF);
const _ink = Color(0xE6FFFFFF);

class _Stick extends StatefulWidget {
  const _Stick({required this.onMove});

  final ValueChanged<Offset> onMove;

  @override
  State<_Stick> createState() => _StickState();
}

class _StickState extends State<_Stick> {
  static const _size = 128.0;
  static const _reach = 42.0;

  /// The finger that holds the stick. Any other one is ignored.
  int? _pointer;
  Offset _value = Offset.zero;

  void _set(Offset value) {
    setState(() => _value = value);
    widget.onMove(value);
  }

  void _follow(PointerEvent e) {
    if (e.pointer != _pointer) return;
    final pull =
        (e.localPosition - const Offset(_size / 2, _size / 2)) / _reach;
    _set(pull.distance > 1 ? pull / pull.distance : pull);
  }

  void _release(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    _set(Offset.zero);
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Walk',
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (e) {
          _pointer ??= e.pointer;
          _follow(e);
        },
        onPointerMove: _follow,
        onPointerUp: _release,
        onPointerCancel: _release,
        child: CustomPaint(
          size: const Size.square(_size),
          painter: _StickPainter(_value * _reach),
        ),
      ),
    );
  }
}

class _StickPainter extends CustomPainter {
  const _StickPainter(this.knob);

  final Offset knob;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    _disc(canvas, center, size.width / 2);
    canvas.drawCircle(center + knob, 26, Paint()..color = _line);
  }

  @override
  bool shouldRepaint(_StickPainter old) => old.knob != knob;
}

enum _Icon { up, close }

class _RoundButton extends StatelessWidget {
  const _RoundButton({
    required this.label,
    required this.size,
    required this.icon,
    required this.onDown,
  });

  final String label;
  final double size;
  final _Icon icon;
  final VoidCallback onDown;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      onTap: onDown,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (_) => onDown(),
        child: CustomPaint(
          size: Size.square(size),
          painter: _ButtonPainter(icon),
        ),
      ),
    );
  }
}

class _ButtonPainter extends CustomPainter {
  const _ButtonPainter(this.icon);

  final _Icon icon;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width * 0.16;
    _disc(canvas, c, size.width / 2);
    final path = switch (icon) {
      _Icon.up =>
        Path()
          ..moveTo(c.dx - r, c.dy + r / 2)
          ..lineTo(c.dx, c.dy - r / 2)
          ..lineTo(c.dx + r, c.dy + r / 2),
      _Icon.close =>
        Path()
          ..moveTo(c.dx - r, c.dy - r)
          ..lineTo(c.dx + r, c.dy + r)
          ..moveTo(c.dx + r, c.dy - r)
          ..lineTo(c.dx - r, c.dy + r),
    };
    canvas.drawPath(
      path,
      Paint()
        ..color = _ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_ButtonPainter old) => old.icon != icon;
}

void _disc(Canvas canvas, Offset center, double radius) => canvas
  ..drawCircle(center, radius, Paint()..color = _fill)
  ..drawCircle(
    center,
    radius - 1,
    Paint()
      ..color = _line
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5,
  );
