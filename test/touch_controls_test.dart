import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inside_the_counter/inside/touch_controls.dart';

void main() {
  testWidgets('walks, looks and jumps with different fingers', (tester) async {
    var move = Offset.zero, look = Offset.zero, jumps = 0, leaves = 0;
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Listener(
              behavior: HitTestBehavior.opaque,
              onPointerMove: (e) => look += e.delta,
            ),
            TouchControls(
              onMove: (value) => move = value,
              onJump: () => jumps++,
              onLeave: () => leaves++,
            ),
          ],
        ),
      ),
    );
    final size = tester.view.physicalSize / tester.view.devicePixelRatio;
    final stick = Offset(24 + 64, size.height - 24 - 64);

    final walking = await tester.startGesture(stick, pointer: 1);
    await walking.moveBy(const Offset(0, -200));
    expect(move, const Offset(0, -1));
    expect(look, Offset.zero);

    final looking = await tester.startGesture(
      size.center(Offset.zero),
      pointer: 2,
    );
    await looking.moveBy(const Offset(30, 0));
    expect(look, const Offset(30, 0));
    expect(move, const Offset(0, -1));

    await tester.tapAt(size.bottomRight(const Offset(-64, -64)), pointer: 3);
    expect(jumps, 1);
    expect(move, const Offset(0, -1));

    await walking.up();
    expect(move, Offset.zero);
    await looking.up();

    await tester.tapAt(const Offset(48, 48));
    expect(leaves, 1);
  });
}
