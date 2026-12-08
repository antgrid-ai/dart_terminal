import 'package:flutter_test/flutter_test.dart';
import 'package:ghostty_vte_flutter/src/shaping_spans.dart';

void main() {
  group('needsClusterShaping', () {
    test('covers the scripts whose vowel signs take their own cell', () {
      for (final text in <String>[
        'க',
        'ு',
        'क',
        'ा',
        'ক',
        'త',
        'ಕ',
        'ക',
        'ක',
        'ก',
        'က',
        'ក',
        '\u{A98F}', // Javanese KA
        '\u{1B13}', // Balinese KA
        '\u{11013}', // Brahmi KA
      ]) {
        expect(cellNeedsClusterShaping(text), isTrue, reason: text);
      }
    });

    test('leaves Latin, CJK, emoji, box drawing and blanks alone', () {
      for (final text in <String>['a', ' ', '界', '😀', '─', '█', '']) {
        expect(cellNeedsClusterShaping(text), isFalse, reason: text);
      }
    });
  });

  group('shapingSpans', () {
    test('joins a word\'s cells into one span on the engine columns', () {
      // ம ு ட ி வ ு, space, a — as the engine's cells hold them.
      final spans = shapingSpans(
        ['ம', 'ு', 'ட', 'ி', 'வ', 'ு', ' ', 'a'],
        [1, 1, 1, 1, 1, 1, 1, 1],
      );

      expect(spans, hasLength(3));
      expect(spans[0].shaped, isTrue);
      expect(spans[0].text, 'முடிவு');
      expect(spans[0].startOffsetCells, 0);
      expect(spans[0].widthCells, 6);
      expect(spans[1].shaped, isFalse);
      expect(spans[1].text, ' ');
      expect(spans[1].startOffsetCells, 6);
      expect(spans[2].text, 'a');
      expect(spans[2].startOffsetCells, 7);
    });

    test('keeps a cell holding a virama cluster inside the word', () {
      // க் is one cell: the virama has no width and folds into it.
      final spans = shapingSpans(['க்', 'க', 'ு'], [1, 1, 1]);

      expect(spans, hasLength(1));
      expect(spans.single.text, 'க்கு');
      expect(spans.single.widthCells, 3);
    });

    test('counts wide cells before a word in its offset', () {
      final spans = shapingSpans(['界', 'क', 'ा'], [2, 1, 1]);

      expect(spans, hasLength(2));
      expect(spans[0].shaped, isFalse);
      expect(spans[1].shaped, isTrue);
      expect(spans[1].startOffsetCells, 2);
      expect(spans[1].widthCells, 2);
    });

    test('splits two words at the space between them', () {
      final spans = shapingSpans(['क', 'ा', ' ', 'क', 'ी'], [1, 1, 1, 1, 1]);

      expect(spans.map((span) => span.text), ['का', ' ', 'की']);
      expect(spans.map((span) => span.startOffsetCells), [0, 2, 3]);
    });
  });

  group('shapedSpanRoom', () {
    // க ா, space, கீ — two words a space apart.
    const cells = ['க', 'ா', ' ', 'கீ'];
    final spans = shapingSpans(cells, [1, 1, 1, 1]);
    final first = spans[0];
    final last = spans[2];

    test('lends part of the space after a word', () {
      expect(
        shapedSpanRoom(cells, first, blankAfterRun: false),
        shapedSpanRoomCells,
      );
    });

    test('lends nothing when text follows the word directly', () {
      const touching = ['க', 'ா', 'a'];
      expect(
        shapedSpanRoom(
          touching,
          shapingSpans(touching, [1, 1, 1]).first,
          blankAfterRun: true,
        ),
        0,
      );
    });

    test('at the end of the run, follows what comes after the run', () {
      expect(
        shapedSpanRoom(cells, last, blankAfterRun: true),
        shapedSpanRoomCells,
      );
      expect(shapedSpanRoom(cells, last, blankAfterRun: false), 0);
    });

    test('never lends the cursor cell', () {
      expect(
        shapedSpanRoom(
          cells,
          first,
          blankAfterRun: false,
          cursorOffsetCells: 2,
        ),
        0,
      );
      expect(
        shapedSpanRoom(cells, last, blankAfterRun: true, cursorOffsetCells: 4),
        0,
      );
      // A cursor anywhere else leaves the room alone.
      expect(
        shapedSpanRoom(
          cells,
          first,
          blankAfterRun: false,
          cursorOffsetCells: 3,
        ),
        shapedSpanRoomCells,
      );
    });
  });
}
