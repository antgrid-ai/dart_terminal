/// Whether [rune] belongs to a script whose letters only come out right when
/// the font shapes neighbouring codepoints together: Brahmic scripts
/// (Devanagari through Sinhala, Tibetan, Myanmar, Khmer, the Southeast Asian
/// and Indonesian scripts, Vedic marks and the supplementary-plane Brahmic
/// blocks) and Thai/Lao.
///
/// The engine gives a spacing vowel sign (U+0BC1 TAMIL VOWEL SIGN U, U+093E
/// DEVANAGARI VOWEL SIGN AA, ...) a cell of its own, apart from the consonant
/// it attaches to. Painted cell by cell, the sign never meets its consonant:
/// the font draws it alone, beside a dotted-circle placeholder, and the
/// consonant without its vowel.
bool needsClusterShaping(int rune) =>
    (rune >= 0x0900 && rune <= 0x0DFF) ||
    (rune >= 0x0E00 && rune <= 0x0EFF) ||
    (rune >= 0x0F00 && rune <= 0x0FFF) ||
    (rune >= 0x1000 && rune <= 0x109F) ||
    (rune >= 0x1780 && rune <= 0x17FF) ||
    // Limbu, Tai Le, New Tai Lue.
    (rune >= 0x1900 && rune <= 0x19DF) ||
    // Buginese, Tai Tham.
    (rune >= 0x1A00 && rune <= 0x1AAF) ||
    // Balinese, Sundanese, Batak, Lepcha.
    (rune >= 0x1B00 && rune <= 0x1C4F) ||
    // Vedic Extensions.
    (rune >= 0x1CD0 && rune <= 0x1CFF) ||
    // Syloti Nagri.
    (rune >= 0xA800 && rune <= 0xA82F) ||
    // Saurashtra, Devanagari Extended.
    (rune >= 0xA880 && rune <= 0xA8FF) ||
    // Javanese, Myanmar Extended-B.
    (rune >= 0xA980 && rune <= 0xA9FF) ||
    // Cham, Myanmar Extended-A, Tai Viet, Meetei Mayek Extensions.
    (rune >= 0xAA00 && rune <= 0xAAFF) ||
    // Meetei Mayek.
    (rune >= 0xABC0 && rune <= 0xABFF) ||
    // Brahmi, Kaithi, Sharada, Grantha, Tirhuta, Modi, Ahom, ...
    (rune >= 0x11000 && rune <= 0x11FFF);

/// Whether the cell holding [text] must be shaped together with its
/// neighbours. Judged by the first codepoint: zero-width joiners and
/// combining marks never start a cell, the engine folds them into the cell
/// before.
bool cellNeedsClusterShaping(String text) =>
    text.isNotEmpty && needsClusterShaping(text.runes.first);

/// A stretch of one run's cells painted as a unit.
final class ShapingSpan {
  const ShapingSpan({
    required this.firstCell,
    required this.cellCount,
    required this.startOffsetCells,
    required this.widthCells,
    required this.text,
    required this.shaped,
  });

  /// Index of the span's first cell in the run's cell list.
  final int firstCell;

  /// How many of the run's cells the span covers.
  final int cellCount;

  /// Columns from the start of the run to the span's first cell.
  final int startOffsetCells;

  /// Columns the span covers.
  final int widthCells;

  /// The span's cells' text, concatenated.
  final String text;

  /// True when [text] must be laid out as one paragraph; false for a single
  /// ordinary cell painted on its own.
  final bool shaped;
}

/// How much of a blank cell after it, in cells, a shaped word wider than its
/// own cells may draw into.
///
/// Fonts draw these scripts far wider than the engine's cell count (a Tamil
/// word often wants half as much again), so such a word is narrowed to fit.
/// Part of a blank cell after it is room it can take instead. A quarter was
/// chosen by eye: half a cell widened the letters more but left Tamil words
/// visibly closer to their neighbours than English words are to theirs.
/// The amount is fixed rather than every blank cell that follows: a word must
/// not change width each time output lands further along the row, which
/// streaming text does constantly.
const double shapedSpanRoomCells = 0.25;

/// The room, in cells, [span] may borrow past its own cells:
/// [shapedSpanRoomCells] when the cell right after it is blank, else none.
///
/// Inside a run every cell holds text (an empty cell always starts a run of
/// its own), so the next cell is blank only as a space. A span that ends the
/// run is followed by a blank cell when [blankAfterRun] says so. The cursor's
/// cell, given as [cursorOffsetCells] columns from the run's start, is never
/// lent: the cursor is drawn over it.
double shapedSpanRoom(
  List<String> cellTexts,
  ShapingSpan span, {
  required bool blankAfterRun,
  int? cursorOffsetCells,
}) {
  final endOffset = span.startOffsetCells + span.widthCells;
  if (cursorOffsetCells == endOffset) return 0;
  final next = span.firstCell + span.cellCount;
  final blank = next < cellTexts.length
      ? cellTexts[next] == ' '
      : blankAfterRun;
  return blank ? shapedSpanRoomCells : 0;
}

/// Splits a run's cells into what to paint: each maximal sequence of
/// neighbouring cells that need shaping (see [cellNeedsClusterShaping])
/// becomes one shaped span, and every other cell is a span of its own.
///
/// A space is not a shaping cell, so a span is at most one word, anchored to
/// the column the engine gave the word's first cell. Whatever width the font's
/// shaped word comes out at, it cannot push the text after it off its
/// engine-assigned column.
List<ShapingSpan> shapingSpans(List<String> cellTexts, List<int> cellWidths) {
  assert(cellTexts.length == cellWidths.length);
  final spans = <ShapingSpan>[];
  var offset = 0;
  var index = 0;
  while (index < cellTexts.length) {
    final start = index;
    final startOffset = offset;
    final shaped = cellNeedsClusterShaping(cellTexts[index]);
    final text = StringBuffer(cellTexts[index]);
    var width = cellWidths[index];
    index++;
    if (shaped) {
      while (index < cellTexts.length &&
          cellNeedsClusterShaping(cellTexts[index])) {
        text.write(cellTexts[index]);
        width += cellWidths[index];
        index++;
      }
    }
    spans.add(
      ShapingSpan(
        firstCell: start,
        cellCount: index - start,
        startOffsetCells: startOffset,
        widthCells: width,
        text: text.toString(),
        shaped: shaped,
      ),
    );
    offset += width;
  }
  return spans;
}
