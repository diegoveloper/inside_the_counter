import 'dart:async';

import 'package:flutter/widgets.dart';

/// Which keys do what, for whoever plays with a keyboard.
///
/// The controls fade away after a while. The way out always stays, and works
/// as a button too.
class KeyboardHints extends StatefulWidget {
  const KeyboardHints({super.key, required this.onLeave});

  final VoidCallback onLeave;

  /// How long the controls stay on screen.
  static const time = Duration(seconds: 10);

  @override
  State<KeyboardHints> createState() => _KeyboardHintsState();
}

class _KeyboardHintsState extends State<KeyboardHints> {
  bool _visible = true;
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(KeyboardHints.time, () => setState(() => _visible = false));
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      minimum: const EdgeInsets.all(24),
      child: Stack(
        children: [
          Align(
            alignment: Alignment.topLeft,
            child: Semantics(
              button: true,
              onTap: widget.onLeave,
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: (_) => widget.onLeave(),
                  child: const _Panel(
                    children: [
                      _Hint(keys: ['esc'], label: 'back to 2D'),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            // Dragging over the hints still looks around.
            child: IgnorePointer(
              child: AnimatedOpacity(
                opacity: _visible ? 1 : 0,
                duration: const Duration(milliseconds: 600),
                child: const _Panel(
                  children: [
                    _Hint(keys: ['W', 'A', 'S', 'D'], label: 'move'),
                    _Hint(keys: ['drag'], label: 'look around'),
                    _Hint(keys: ['space'], label: 'jump on the + to count'),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xB3080714),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0x40FFFFFF)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Wrap(
          alignment: WrapAlignment.center,
          spacing: 24,
          runSpacing: 10,
          children: children,
        ),
      ),
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint({required this.keys, required this.label});

  final List<String> keys;
  final String label;

  static const _text = TextStyle(
    color: Color(0xFFFFFFFF),
    fontSize: 15,
    fontWeight: FontWeight.w500,
    decoration: TextDecoration.none,
  );

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final key in keys)
          Container(
            margin: const EdgeInsets.only(right: 4),
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0x26FFFFFF),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: const Color(0x80FFFFFF)),
            ),
            child: Text(key, style: _text),
          ),
        const SizedBox(width: 4),
        Text(label, style: _text),
      ],
    );
  }
}
