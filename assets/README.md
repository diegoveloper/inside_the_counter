Keep this folder, even while it is empty. The `flutter_scene` build hook watches
`assets/` for models and materials. When it is missing the hook watches the whole
project instead, `build/` included, and Xcode stops with "Cycle in dependencies
between targets 'Runner' and 'Flutter Assemble'".
