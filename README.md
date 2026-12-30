# Inside the Counter

This is the Flutter counter app, the one you get with `flutter create`. It looks the same and works the same, until you tap the DEBUG ribbon in the corner.

The ribbon peels off, the page burns away, and the camera falls into the app. The AppBar is now a building, the texts are standing on the floor, and the floating action button is a platform you can jump on. Every time you land on it, the counter goes up.

[![The counter app turning into a 3D world](docs/demo.gif)](docs/demo.mp4)

Click it for the version with sound, or [try it in your browser](https://diegoveloper.github.io/inside_the_counter/).

It is built with Flutter and [flutter_scene](https://pub.dev/packages/flutter_scene). There are no 3D models in the project, all the geometry is generated from the widgets when you tap the ribbon.

## Running it

You need Flutter 3.50.4 or a newer stable version.

```
git clone https://github.com/diegoveloper/inside_the_counter.git
cd inside_the_counter
flutter pub get
flutter run
```

The shaders are compiled for your Flutter version during the build, so the first one takes longer than usual.

I have run it on macOS, on the Android emulator and in Chrome. To run it on an iPhone, open `ios/Runner.xcworkspace` in Xcode and choose your own team under Signing & Capabilities.

## Controls

Tap the DEBUG ribbon to go in. The intro takes about six seconds, and after that you can move.

| Action | Keyboard | Phone |
| --- | --- | --- |
| Walk | W A S D or arrow keys | Stick on the left |
| Look around | Drag with the mouse | Drag anywhere else |
| Jump | Space | Button on the right |
| Go back to the normal app | Escape | X at the top, or the back button on Android |

## How it works

The counter in `lib/main.dart` is the standard one. The only differences are that it is wrapped in an `InsideTheCounter` widget, and that Flutter's own debug banner is turned off because the project draws its own.

**Reading the app.** When you tap the ribbon, `app_snapshot.dart` walks the element tree and finds the AppBar, the button and the texts. It takes their positions, colors and text styles, plus an image of the whole page. If you change the title or the theme color, the 3D version changes too.

**From flat to solid.** Each text, the plus icon and the button shape are painted to a small image. `extrude.dart` follows the outline of that image with marching squares and builds walls along it, which gives you a solid mesh. The original image is used as the texture for the front and back.

**Matching the two worlds.** The page lies on the ground in 3D, and one logical pixel is always 0.1 units. The camera starts right above it, at the exact height where the page fills the screen. That is why you don't notice the moment the real app is replaced by the scene.

**The transition.** `timeline.dart` describes the animation as plain functions of time: how far the ribbon has peeled, how much of the page has burned, how high the AppBar is. `world.dart` builds the scene and places everything for the current time on every frame.

**Walking around.** `player.dart` is a small first person controller with gravity and jumping. It has no physics engine, just the floor, the edges of the page and the button.

**The counter is real.** The normal app is still running underneath. Landing on the button calls the `onPressed` of the actual `FloatingActionButton`, `setState` runs as usual, and the new number is read back from the widget tree and dropped into the scene. When you press Escape you return to the same app, with the count you left it at.

## Project structure

```
lib/
  main.dart                   the counter app
  inside/
    inside_the_counter.dart   wrapper widget, input, going in and out
    entering_message.dart     shown while the 3D world loads
    app_snapshot.dart         reads the live widget tree
    extrude.dart              turns flat shapes into meshes
    ribbon.dart               the DEBUG ribbon, flat and in 3D
    world.dart                the 3D scene
    timeline.dart             animation timing and camera path
    player.dart               movement and jumping
    touch_controls.dart       stick and buttons for phones
    keyboard_hints.dart       which keys to use, on desktop
    units.dart                pixels to 3D units
```

## License

MIT. See [LICENSE](LICENSE).
