import 'package:flutter/painting.dart';

/// Whether a glyph [glyphWidth] wide fits the [cellsWidth] of its cells.
///
/// [slack] is how far the font's natural advance may exceed the cells: cells
/// are snapped to whole pixels (and scaled by `cellWidthScale`) while glyphs
/// keep the font's advance, so an ordinary glyph can measure a little wider
/// than its cells without being oversized. Text painted as a single run
/// overflows by the same amount, so such a glyph must not be shrunk.
bool glyphFitsCells(double glyphWidth, double cellsWidth, {double slack = 0}) =>
    glyphWidth <= cellsWidth + slack;

/// Paints [painter]'s single grapheme into [cellRect], the cells the engine
/// gave it.
///
/// The engine owns column widths, so a glyph may not paint wider than its
/// cells. One that fits (see [glyphFitsCells] for [slack]) sits left-aligned
/// on the row baseline, exactly where a single-run paint would put it. One
/// that does not — a color emoji or an oversized symbol-font fallback standing
/// in for a glyph the terminal font lacks — is scaled down to the cells' width
/// and centered in them, as Ghostty constrains glyphs. Left to overflow, it
/// would cover its neighbours and be cut in half wherever a clip met it, such
/// as the content edge in column 0.
void paintGlyphInCells(
  Canvas canvas,
  TextPainter painter,
  Rect cellRect, {
  double slack = 0,
}) {
  if (glyphFitsCells(painter.width, cellRect.width, slack: slack)) {
    painter.paint(canvas, cellRect.topLeft);
    return;
  }
  canvas.save();
  canvas.translate(cellRect.center.dx, cellRect.center.dy);
  final scale = cellRect.width / painter.width;
  canvas.scale(scale, scale);
  painter.paint(canvas, Offset(-painter.width / 2, -painter.height / 2));
  canvas.restore();
}

/// Paints [painter]'s shaped word into [cellsRect], the cells the engine gave
/// its codepoints.
///
/// Shaped script rarely matches the engine's count: a consonant with its
/// vowel sign is one glyph to the font and two cells to the engine. Text that
/// fits (within [slack]) sits left-aligned on the row baseline like any run.
/// Wider text first spills up to [room] pixels past the cells, into blank
/// space the caller lends it; beyond that it is narrowed horizontally only,
/// keeping its height so it stays the same size as the text around it.
/// Scaling both ways, as [paintGlyphInCells] does for one oversized symbol,
/// would shrink a long word to a sliver.
void paintShapedTextInCells(
  Canvas canvas,
  TextPainter painter,
  Rect cellsRect, {
  double slack = 0,
  double room = 0,
}) {
  final available = cellsRect.width + room;
  if (glyphFitsCells(painter.width, available, slack: slack)) {
    painter.paint(canvas, cellsRect.topLeft);
    return;
  }
  canvas.save();
  canvas.translate(cellsRect.left, cellsRect.top);
  canvas.scale(available / painter.width, 1);
  painter.paint(canvas, Offset.zero);
  canvas.restore();
}
