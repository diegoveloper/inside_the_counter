import 'package:flutter/widgets.dart';

/// Covers the app while the 3D world is being built.
///
/// Only the fade moves, on purpose: building the world keeps the app busy for
/// a moment, and a spinner would freeze halfway. While [visible] it also takes
/// every touch, so the counter cannot change after its picture was taken.
class EnteringMessage extends StatelessWidget {
  const EnteringMessage({super.key, required this.visible});

  final bool visible;

  static const fade = Duration(milliseconds: 250);

  static TextStyle _neon(double size, Color glow, {double spacing = 0}) =>
      TextStyle(
        color: const Color(0xFFFFFFFF),
        fontSize: size,
        height: 1.1,
        fontWeight: FontWeight.w900,
        letterSpacing: spacing,
        decoration: TextDecoration.none,
        shadows: [
          Shadow(color: glow, blurRadius: size * 0.12),
          Shadow(color: glow, blurRadius: size * 0.45),
        ],
      );

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      ignoring: !visible,
      child: AbsorbPointer(
        child: AnimatedOpacity(
          opacity: visible ? 1 : 0,
          duration: fade,
          child: DecoratedBox(
            decoration: const BoxDecoration(
              gradient: RadialGradient(
                radius: 1.1,
                colors: [Color(0xFF2A1463), Color(0xFF05040F)],
              ),
            ),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: FittedBox(
                    child: Semantics(
                      liveRegion: true,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'ENTERING THE',
                            style: _neon(
                              26,
                              const Color(0xFF2FA8FF),
                              spacing: 8,
                            ),
                          ),
                          Text(
                            '3D WORLD',
                            style: _neon(84, const Color(0xFF9A5CFF)),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
