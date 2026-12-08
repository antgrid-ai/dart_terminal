import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghostty_vte_flutter/src/glyph_fit.dart';

void main() {
  // The test font draws every glyph as a solid 1em box, so a large font size
  // stands in for a color emoji or symbol-font fallback wider than its cell.
  const canvasSize = Size(120, 60);
  const cellRect = Rect.fromLTWH(40, 20, 10, 20);

  TextPainter glyph(double fontSize) => TextPainter(
    text: TextSpan(
      text: 'M',
      style: TextStyle(
        fontSize: fontSize,
        height: 1,
        color: const Color(0xFFFFFFFF),
      ),
    ),
    textDirection: TextDirection.ltr,
    maxLines: 1,
  )..layout();

  /// The extent of every pixel painted at least half opaque, so anti-aliased
  /// fringes don't count.
  Future<Rect?> paintedBounds(
    WidgetTester tester,
    TextPainter painter, {
    double slack = 0,
    void Function(Canvas, TextPainter, Rect, {double slack}) paint =
        paintGlyphInCells,
    Rect rect = cellRect,
  }) async {
    final recorder = ui.PictureRecorder();
    paint(Canvas(recorder), painter, rect, slack: slack);
    final picture = recorder.endRecording();
    final width = canvasSize.width.toInt();
    // Image work must run outside the test's fake-async zone or it never
    // completes.
    final bytes = (await tester.runAsync(() async {
      final image = await picture.toImage(width, canvasSize.height.toInt());
      final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      image.dispose();
      return bytes;
    }))!;
    picture.dispose();

    Rect? bounds;
    for (var pixel = 0; pixel < bytes.lengthInBytes ~/ 4; pixel++) {
      if (bytes.getUint8((pixel * 4) + 3) >= 128) {
        final dot = Rect.fromLTWH(
          (pixel % width).toDouble(),
          (pixel ~/ width).toDouble(),
          1,
          1,
        );
        bounds = bounds?.expandToInclude(dot) ?? dot;
      }
    }
    return bounds;
  }

  testWidgets('a glyph that fits paints unscaled at the cell origin', (
    tester,
  ) async {
    final bounds = await paintedBounds(tester, glyph(10));

    expect(bounds, isNotNull);
    expect(bounds!.left, cellRect.left);
    expect(bounds.width, 10);
  });

  testWidgets('a glyph within the snapping slack paints unscaled', (
    tester,
  ) async {
    // The font advances 11px but the cell was snapped to 10px: an ordinary
    // glyph, not an oversized one, so it keeps its size like run text does.
    final bounds = await paintedBounds(tester, glyph(11), slack: 1);

    expect(bounds, isNotNull);
    expect(bounds!.left, cellRect.left);
    expect(bounds.width, 11);
  });

  testWidgets('a glyph wider than its cell is scaled to fit and centered', (
    tester,
  ) async {
    final bounds = await paintedBounds(tester, glyph(30));

    expect(bounds, isNotNull);
    expect(bounds!.left, greaterThanOrEqualTo(cellRect.left));
    expect(bounds.right, lessThanOrEqualTo(cellRect.right));
    // Scaled, not clipped: the whole cell width is covered, and the square
    // glyph keeps its aspect ratio about the cell's vertical center.
    expect(bounds.width, closeTo(cellRect.width, 1));
    expect(bounds.height, closeTo(cellRect.width, 1));
    expect(bounds.center.dy, closeTo(cellRect.center.dy, 1));
  });

  group('paintShapedTextInCells', () {
    // Three cells, as a consonant + vowel sign + consonant word holds.
    const cellsRect = Rect.fromLTWH(20, 20, 30, 20);

    TextPainter word(String text) => TextPainter(
      text: TextSpan(
        text: text,
        style: const TextStyle(
          fontSize: 10,
          height: 1,
          color: Color(0xFFFFFFFF),
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();

    testWidgets('a word that fits paints unscaled at the cells origin', (
      tester,
    ) async {
      final bounds = await paintedBounds(
        tester,
        word('MM'),
        paint: paintShapedTextInCells,
        rect: cellsRect,
      );

      expect(bounds, isNotNull);
      expect(bounds!.left, cellsRect.left);
      expect(bounds.width, 20);
      expect(bounds.height, closeTo(10, 1));
    });

    testWidgets('a wider word is narrowed to the cells but keeps its height', (
      tester,
    ) async {
      final bounds = await paintedBounds(
        tester,
        word('MMMMMM'),
        paint: paintShapedTextInCells,
        rect: cellsRect,
      );

      expect(bounds, isNotNull);
      expect(bounds!.left, cellsRect.left);
      expect(bounds.width, closeTo(cellsRect.width, 1));
      expect(bounds.height, closeTo(10, 1));
      expect(bounds.top, closeTo(cellsRect.top, 1));
    });

    testWidgets('a word within its lent room spills unscaled', (tester) async {
      final bounds = await paintedBounds(
        tester,
        word('MMMM'),
        paint: (canvas, painter, rect, {double slack = 0}) =>
            paintShapedTextInCells(canvas, painter, rect, room: 15),
        rect: cellsRect,
      );

      expect(bounds, isNotNull);
      expect(bounds!.left, cellsRect.left);
      expect(bounds.width, 40);
    });

    testWidgets('a word wider than cells and room is narrowed to both', (
      tester,
    ) async {
      final bounds = await paintedBounds(
        tester,
        word('MMMMMM'),
        paint: (canvas, painter, rect, {double slack = 0}) =>
            paintShapedTextInCells(canvas, painter, rect, room: 15),
        rect: cellsRect,
      );

      expect(bounds, isNotNull);
      expect(bounds!.left, cellsRect.left);
      expect(bounds.width, closeTo(cellsRect.width + 15, 1));
      expect(bounds.height, closeTo(10, 1));
    });
  });
}
