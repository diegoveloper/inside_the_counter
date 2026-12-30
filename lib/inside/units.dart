import 'dart:ui';

/// World units per logical pixel: the 56 px button is a 5.6 unit platform.
const kUnit = 0.1;

/// The page lies on the ground, seen from above. Its center is the origin, its
/// right is +X, and its bottom is +Z.
double worldX(double px, Size page) => (px - page.width / 2) * kUnit;
double worldZ(double py, Size page) => (py - page.height / 2) * kUnit;
