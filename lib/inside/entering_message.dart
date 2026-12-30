import 'package:flutter/widgets.dart';

/// Says that the tap worked while the 3D world is being built.
///
/// It does not move on purpose: building the world keeps the app busy for a
/// moment, and a spinner would freeze halfway. It also takes every touch, so
/// the counter cannot change after its picture was taken.
class EnteringMessage extends StatelessWidget {
  const EnteringMessage({super.key});

  @override
  Widget build(BuildContext context) {
    return AbsorbPointer(
      child: Align(
        alignment: const Alignment(0, 0.6),
        child: Semantics(
          liveRegion: true,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: const Color(0xE6120F24),
              borderRadius: BorderRadius.circular(24),
            ),
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 24, vertical: 14),
              child: Text(
                'Entering the 3D world...',
                style: TextStyle(
                  color: Color(0xFFFFFFFF),
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                  decoration: TextDecoration.none,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
