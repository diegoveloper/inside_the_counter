import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import 'ribbon.dart';

/// What the real counter looks like right now.
///
/// Nothing here is hard coded: the rects, colors, and text come from walking
/// the live widget tree, so the 3D world always matches the 2D app.
class AppSnapshot {
  AppSnapshot({
    required this.size,
    required this.page,
    required this.appBar,
    required this.fab,
    required this.title,
    required this.message,
    required this.count,
    required this.plus,
    required this.surface,
    required this.appBarColor,
    required this.fabColor,
    required this.press,
  });

  final Size size;

  /// The whole page as pixels, with a hole where the ribbon is.
  final ui.Image page;

  final Rect appBar;
  final Rect fab;
  final Glyphs title;
  final Glyphs message;
  final Glyphs count;
  final Glyphs plus;
  final Color surface;
  final Color appBarColor;
  final Color fabColor;

  /// The real button's own callback.
  final VoidCallback press;

  static Future<AppSnapshot> take(
    RenderRepaintBoundary boundary,
    Element root,
    double pixelRatio,
  ) async {
    final appBar = _find<AppBar>(root)!;
    final fab = _find<FloatingActionButton>(root)!;
    final colors = Theme.of(appBar).colorScheme;
    final bar = _paragraphs(appBar);
    final button = _paragraphs(fab);
    final body = [
      for (final p in _paragraphs(root))
        if (!bar.contains(p) && !button.contains(p)) p,
    ];
    final appBarColor = colors.inversePrimary;
    return AppSnapshot(
      size: boundary.size,
      page: await capturePage(boundary, pixelRatio),
      appBar: _rectOf(appBar.renderObject! as RenderBox),
      fab: _rectOf(fab.renderObject! as RenderBox),
      title: Glyphs.of(bar.first),
      message: Glyphs.of(body[0]),
      count: Glyphs.of(body[1]),
      plus: Glyphs.of(button.first),
      surface: colors.surface,
      appBarColor: appBarColor,
      fabColor: colors.primaryContainer,
      press: () =>
          (_find<FloatingActionButton>(root)!.widget as FloatingActionButton)
              .onPressed!(),
    );
  }

  /// The number as it is now, after a press rebuilt it.
  static Glyphs readCount(Element root) {
    final outside = {
      ..._paragraphs(_find<AppBar>(root)!),
      ..._paragraphs(_find<FloatingActionButton>(root)!),
    };
    return Glyphs.of(
      _paragraphs(root).where((p) => !outside.contains(p)).elementAt(1),
    );
  }

  /// The page alone, with the same hole.
  static Future<ui.Image> capturePage(
    RenderRepaintBoundary boundary,
    double pixelRatio,
  ) async {
    final full = await boundary.toImage(pixelRatio: pixelRatio);
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..drawImage(full, Offset.zero, Paint());
    canvas.scale(pixelRatio);
    Ribbon.toCorner(canvas, boundary.size);
    canvas.drawRect(Ribbon.rect, Paint()..blendMode = BlendMode.clear);
    final image = await recorder.endRecording().toImage(
      full.width,
      full.height,
    );
    full.dispose();
    return image;
  }
}

/// A run of text (or an icon, which is text too) and where it sits.
class Glyphs {
  Glyphs._(this.rect, this._span, this._direction, this._scaler, this._align);

  factory Glyphs.of(RenderParagraph p) =>
      Glyphs._(_rectOf(p), p.text, p.textDirection, p.textScaler, p.textAlign);

  final Rect rect;
  final InlineSpan _span;
  String get text => _span.toPlainText();
  final TextDirection _direction;
  final TextScaler _scaler;
  final TextAlign _align;

  /// White glyphs on transparent, [scale] pixels per logical pixel.
  Future<GlyphMask> rasterize(double scale) async {
    final painter = TextPainter(
      text: _span,
      textDirection: _direction,
      textScaler: _scaler,
      textAlign: _align,
    )..layout(minWidth: rect.width, maxWidth: rect.width + 1);
    return GlyphMask.paint(rect.size, scale, (canvas) {
      canvas.saveLayer(
        null,
        Paint()..colorFilter = const ColorFilter.mode(Colors.white, .srcIn),
      );
      painter.paint(canvas, Offset.zero);
      canvas.restore();
      painter.dispose();
    });
  }
}

/// A white shape on transparent, ready to become a mesh.
class GlyphMask {
  GlyphMask._(this.image, this.alpha, this.width, this.height, this.scale);

  final ui.Image image;
  final Uint8List alpha;
  final int width;
  final int height;
  final double scale;

  /// Leaves a clear margin around [size], so every outline closes.
  static const margin = 2;

  static Future<GlyphMask> paint(
    Size size,
    double scale,
    void Function(Canvas canvas) draw,
  ) async {
    final w = (size.width * scale).ceil() + margin * 2;
    final h = (size.height * scale).ceil() + margin * 2;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)
      ..translate(margin.toDouble(), margin.toDouble())
      ..scale(scale);
    draw(canvas);
    final image = await recorder.endRecording().toImage(w, h);
    final data = (await image.toByteData())!;
    final alpha = Uint8List(w * h);
    for (var i = 0; i < alpha.length; i++) {
      alpha[i] = data.getUint8(i * 4 + 3);
    }
    return GlyphMask._(image, alpha, w, h, scale);
  }
}

Rect _rectOf(RenderBox box) => box.localToGlobal(Offset.zero) & box.size;

Element? _find<T extends Widget>(Element root) {
  Element? found;
  void visit(Element e) {
    if (found != null) return;
    if (e.widget is T) {
      found = e;
    } else {
      e.visitChildren(visit);
    }
  }

  visit(root);
  return found;
}

List<RenderParagraph> _paragraphs(Element root) {
  final found = <RenderParagraph>[];
  void visit(Element e) {
    if (e is RenderObjectElement && e.renderObject is RenderParagraph) {
      found.add(e.renderObject as RenderParagraph);
    }
    e.visitChildren(visit);
  }

  visit(root);
  return found;
}
