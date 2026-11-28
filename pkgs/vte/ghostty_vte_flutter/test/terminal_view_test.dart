import 'dart:ui' as ui;
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghostty_vte_flutter/ghostty_vte_flutter.dart';

import 'support/native_terminal.dart';

/// Measured rendering metrics derived at runtime from the same [TextStyle]
/// that [buildView] uses (`fontSize: 14, lineHeight: 1.35, fontFamily:
/// 'monospace'`) plus the default padding of `EdgeInsets.all(12)`.
///
/// Prefer calling [_measureTestMetrics] inside each test after pumping the
/// widget so that the values reflect the actual font metrics reported by the
/// Flutter test engine rather than hand-tuned constants.
typedef _TestMetrics = ({int charWidth, int linePixels, int padding});

/// Measures [_TestMetrics] using the font metrics in effect for the current
/// test environment.
///
/// Must be called after at least one [WidgetTester.pumpWidget] so that the
/// font is loaded.
_TestMetrics _measureTestMetrics() {
  const style = TextStyle(
    fontSize: 14,
    fontFamily: 'monospace',
    letterSpacing: 0,
  );
  final painter = TextPainter(
    text: const TextSpan(text: 'M', style: style),
    textDirection: TextDirection.ltr,
  )..layout();
  final charWidth = painter.width.round();
  final linePixels = (14 * 1.35).ceil();
  painter.dispose();
  const padding = 12; // matches the EdgeInsets.all(12) default in buildView()
  return (charWidth: charWidth, linePixels: linePixels, padding: padding);
}

/// Stands in for the web controller, which populates the formatter snapshot but
/// hardcodes a null render snapshot. That is the only configuration in which the
/// painter falls back to the formatter's own cursor, so it is the only way to
/// reach the formatter cursor path from a native test host.
class _FormatterOnlyController extends GhosttyTerminalController {
  @override
  GhosttyTerminalRenderSnapshot? get renderSnapshot => null;
}

/// Stands in for the web controller with a transcript that carries an OSC 8
/// link, which the native formatter never does, so the formatter painter's
/// hyperlink handling can be reached from a native test host.
class _LinkedSnapshotController extends GhosttyTerminalController {
  _LinkedSnapshotController(String formattedVt)
    : _transcript = GhosttyTerminalSnapshot.fromFormattedVt(formattedVt);

  final GhosttyTerminalSnapshot _transcript;

  @override
  GhosttyTerminalRenderSnapshot? get renderSnapshot => null;

  @override
  GhosttyTerminalSnapshot get snapshot => _transcript;
}

bool _isQuietTestLink(String uri) => uri.startsWith('antgrid-path:');

void main() {
  group('GhosttyTerminalView', () {
    late GhosttyTerminalController controller;

    setUp(() {
      controller = GhosttyTerminalController();
    });

    tearDown(() {
      controller.dispose();
    });

    Widget buildView({
      GhosttyTerminalController? terminalController,
      bool autofocus = false,
      bool showHeader = true,
      bool showVerticalScrollbar = false,
      ScrollController? scrollController,
      bool autoFollowOnActivity = false,
      FocusNode? focusNode,
      Color? backgroundColor,
      Color? foregroundColor,
      Color? cursorColor,
      Color? unfocusedCursorColor,
      Color? cursorTextColor,
      bool showCursor = true,
      bool honorNativeCursorColor = false,
      Color? hyperlinkColor,
      Color? selectionColor,
      double? fontSize,
      double? lineHeight,
      double? minimumContrastRatio,
      GhosttyTerminalRendererMode renderer =
          GhosttyTerminalRendererMode.formatter,
      GhosttyTerminalCopyOptions copyOptions =
          const GhosttyTerminalCopyOptions(),
      GhosttyTerminalWordBoundaryPolicy wordBoundaryPolicy =
          const GhosttyTerminalWordBoundaryPolicy(),
      GhosttyTerminalInteractionPolicy interactionPolicy =
          GhosttyTerminalInteractionPolicy.auto,
      bool showSelectionContextMenu = true,
      VoidCallback? onScrollPastTop,
      GhosttyTerminalSelectionController? selectionController,
      GhosttyTerminalSelectionContextMenuButtonItemsBuilder?
      selectionContextMenuButtonItemsBuilder,
      EdgeInsets? padding,
      ValueChanged<GhosttyTerminalSelection?>? onSelectionChanged,
      ValueChanged<GhosttyTerminalSelectionContent<GhosttyTerminalSelection>?>?
      onSelectionContentChanged,
      Future<void> Function(String text)? onCopySelection,
      Future<void> Function(String uri)? onOpenHyperlink,
      bool Function(String uri)? isQuietHyperlink,
      double width = 600,
    }) {
      return MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: width,
            height: 400,
            child: GhosttyTerminalView(
              controller: terminalController ?? controller,
              autofocus: autofocus,
              showHeader: showHeader,
              showVerticalScrollbar: showVerticalScrollbar,
              scrollController: scrollController,
              autoFollowOnActivity: autoFollowOnActivity,
              focusNode: focusNode,
              backgroundColor: backgroundColor ?? const Color(0xFF0A0F14),
              foregroundColor: foregroundColor ?? const Color(0xFFE6EDF3),
              cursorColor: honorNativeCursorColor
                  ? cursorColor
                  : cursorColor ?? const Color(0xFF9AD1C0),
              unfocusedCursorColor: unfocusedCursorColor,
              cursorTextColor: cursorTextColor,
              showCursor: showCursor,
              hyperlinkColor: hyperlinkColor ?? const Color(0xFF61AFEF),
              isQuietHyperlink: isQuietHyperlink,
              selectionColor: selectionColor ?? const Color(0x665DA9FF),
              fontSize: fontSize ?? 14,
              lineHeight: lineHeight ?? 1.35,
              minimumContrastRatio: minimumContrastRatio,
              renderer: renderer,
              copyOptions: copyOptions,
              wordBoundaryPolicy: wordBoundaryPolicy,
              interactionPolicy: interactionPolicy,
              showSelectionContextMenu: showSelectionContextMenu,
              onScrollPastTop: onScrollPastTop,
              selectionController: selectionController,
              selectionContextMenuButtonItemsBuilder:
                  selectionContextMenuButtonItemsBuilder,
              padding: padding ?? const EdgeInsets.all(12),
              onSelectionChanged: onSelectionChanged,
              onSelectionContentChanged: onSelectionContentChanged,
              onCopySelection: onCopySelection,
              onOpenHyperlink: onOpenHyperlink,
            ),
          ),
        ),
      );
    }

    testWidgets('renders and reports a terminal grid', (tester) async {
      await tester.pumpWidget(buildView());
      await tester.pump();

      expect(find.byType(GhosttyTerminalView), findsOneWidget);
      expect(find.byType(CustomPaint), findsWidgets);
      expect(controller.cols, greaterThan(0));
      expect(controller.rows, greaterThan(0));
    });

    testWidgets('can render without the terminal header', (tester) async {
      // Render with header to get the baseline row count.
      await tester.pumpWidget(buildView(showHeader: true));
      await tester.pump();
      final rowsWithHeader = controller.rows;

      // The header sentinel widget should be present when showHeader: true.
      expect(find.byKey(const ValueKey('terminalHeader')), findsOneWidget);

      // Render without header — the extra space should yield more rows.
      await tester.pumpWidget(buildView(showHeader: false));
      await tester.pump();

      // The header sentinel widget must be absent when showHeader: false.
      expect(find.byKey(const ValueKey('terminalHeader')), findsNothing);

      expect(find.byType(GhosttyTerminalView), findsOneWidget);
      expect(controller.cols, greaterThan(0));
      expect(controller.rows, greaterThan(0));
      // Without the header the terminal has more vertical space, so it should
      // expose at least as many rows (strictly more when the header height is
      // large enough to gain a full line).
      expect(controller.rows, greaterThanOrEqualTo(rowsWithHeader));
    });

    testWidgets('renders VT-backed controller output', (tester) async {
      if (!hasNativeTerminal) {
        return;
      }

      controller.appendDebugOutput('hello\r\nsecond line');
      await tester.pumpWidget(buildView());
      await tester.pump();

      expect(controller.lines, ['hello', 'second line']);
      expect(controller.plainText, 'hello\nsecond line');
    });

    testWidgets('exposes native render-state data while the view renders', (
      tester,
    ) async {
      if (!hasNativeTerminal) {
        return;
      }

      controller.appendDebugOutput('\u001b[31mhello\u001b[0m\r\nsecond line');
      await tester.pumpWidget(
        buildView(renderer: GhosttyTerminalRendererMode.renderState),
      );
      await tester.pump();

      expect(find.byType(GhosttyTerminalView), findsOneWidget);
      expect(controller.renderSnapshot, isNotNull);
      expect(controller.snapshot.lines, isNotEmpty);
      expect(controller.snapshot.lines.first.text, contains('hello'));
    });

    testWidgets(
      'keeps painted color output consistent across formatter and renderState',
      (tester) async {
        if (!hasNativeTerminal) {
          return;
        }

        controller.appendDebugOutput('\x1b[31;1mX\x1b[0m');

        await tester.pumpWidget(buildView());
        await tester.pump();

        final formatterStyle =
            controller.snapshot.lines.first.runs.single.style;
        expect(formatterStyle.foreground, isNotNull);

        await tester.pumpWidget(
          buildView(renderer: GhosttyTerminalRendererMode.renderState),
        );
        await tester.pump();

        final renderSnapshot = controller.renderSnapshot;
        expect(renderSnapshot, isNotNull);
        final row = renderSnapshot!.rowsData.first;
        final cell = row.cells.firstWhere((cell) => cell.hasText);
        final renderStyle = cell.style;

        expect(renderStyle.foreground, isNot(const Color(0x00000000)));
        expect(renderStyle.bold, isTrue);
        expect(cell.hasStyling, isTrue);
      },
    );

    testWidgets(
      'formatter and renderState paint comparable colored pixel coverage',
      (tester) async {
        if (!hasNativeTerminal) {
          return;
        }

        controller.appendDebugOutput(
          '\x1b[31;1mCPU\x1b[0m  '
          '\x1b[32mRAM\x1b[0m\r\n'
          'plain text',
        );

        final formatterKey = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: formatterKey,
            child: buildView(
              renderer: GhosttyTerminalRendererMode.formatter,
              backgroundColor: const Color(0xFF0A0F14),
              foregroundColor: const Color(0xFFE6EDF3),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final formatterStats = await _captureTerminalPaintStats(
          tester,
          formatterKey,
        );

        final renderStateKey = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: renderStateKey,
            child: buildView(
              renderer: GhosttyTerminalRendererMode.renderState,
              backgroundColor: const Color(0xFF0A0F14),
              foregroundColor: const Color(0xFFE6EDF3),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final renderStateStats = await _captureTerminalPaintStats(
          tester,
          renderStateKey,
        );

        expect(formatterStats.nonBackgroundPixels, greaterThan(0));
        expect(renderStateStats.nonBackgroundPixels, greaterThan(0));
        expect(formatterStats.redPixels, greaterThan(0));
        expect(renderStateStats.redPixels, greaterThan(0));
        expect(formatterStats.greenPixels, greaterThan(0));
        expect(renderStateStats.greenPixels, greaterThan(0));

        final nonBackgroundRatio =
            renderStateStats.nonBackgroundPixels /
            formatterStats.nonBackgroundPixels;
        final redRatio = renderStateStats.redPixels / formatterStats.redPixels;
        final greenRatio =
            renderStateStats.greenPixels / formatterStats.greenPixels;

        expect(nonBackgroundRatio, inInclusiveRange(0.55, 1.8));
        expect(redRatio, inInclusiveRange(0.4, 2.5));
        expect(greenRatio, inInclusiveRange(0.4, 2.5));
      },
    );

    for (final mode in GhosttyTerminalRendererMode.values) {
      for (final scale in [1.0, 0.83]) {
        for (final offset in [0.0, 0.5]) {
          testWidgets(
            'row backgrounds stay seamless in $mode at scale $scale offset $offset',
            (tester) async {
              const background = Color(0xFF373737);
              controller.appendDebugOutput(
                '\x1b[48;2;55;55;55m${List.filled(12, ' ' * 20).join('\r\n')}',
              );
              final key = GlobalKey();
              await tester.pumpWidget(
                RepaintBoundary(
                  key: key,
                  child: Transform.translate(
                    offset: Offset(offset, offset),
                    child: Transform.scale(
                      scale: scale,
                      alignment: Alignment.topLeft,
                      child: buildView(
                        showHeader: false,
                        showCursor: false,
                        renderer: mode,
                        backgroundColor: const Color(0xFF0A0A0A),
                      ),
                    ),
                  ),
                ),
              );
              await tester.pumpAndSettle();
              final image = await _captureTerminalImageData(tester, key);
              for (var y = 30; y < 150; y++) {
                final startX = mode == GhosttyTerminalRendererMode.renderState
                    ? 3
                    : 30;
                for (var x = startX; x < 100; x++) {
                  expect(
                    _pixelMatchesColor(
                      image,
                      x: x,
                      y: y,
                      color: background,
                      tolerance: 0,
                    ),
                    isTrue,
                    reason: 'Background seam at ($x, $y)',
                  );
                }
              }
            },
            skip: !hasNativeTerminal,
          );
        }
      }
    }

    testWidgets(
      'renderState honors widget default background and foreground colors',
      (tester) async {
        if (!hasNativeTerminal) {
          return;
        }

        const widgetBackground = Color(0xFF112233);
        const widgetForeground = Color(0xFF55E0D0);

        controller.appendDebugOutput('MMMM');

        final key = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: key,
            child: buildView(
              showHeader: false,
              renderer: GhosttyTerminalRendererMode.renderState,
              backgroundColor: widgetBackground,
              foregroundColor: widgetForeground,
            ),
          ),
        );
        await tester.pumpAndSettle();

        final image = await _captureTerminalImageData(tester, key);

        expect(
          _pixelMatchesColor(
            image,
            x: image.width - 20,
            y: image.height ~/ 2,
            color: widgetBackground,
          ),
          isTrue,
        );
        expect(
          _countPixelsNearColor(image, color: widgetForeground, tolerance: 32),
          greaterThan(12),
        );
      },
    );

    testWidgets(
      'renderState keeps explicit native default colors distinct from widget defaults',
      (tester) async {
        if (!hasNativeTerminal) {
          return;
        }

        const widgetBackground = Color(0xFF112233);
        const widgetForeground = Color(0xFF55E0D0);

        await tester.pumpWidget(
          buildView(
            showHeader: false,
            renderer: GhosttyTerminalRendererMode.renderState,
            backgroundColor: widgetBackground,
            foregroundColor: widgetForeground,
          ),
        );
        await tester.pumpAndSettle();

        final nativeRender = controller.renderSnapshot;
        expect(nativeRender, isNotNull);
        final nativeForeground = nativeRender!.foregroundColor;
        final nativeBackground = nativeRender.backgroundColor;

        String rgb(Color color) =>
            '${_colorRed8(color)};${_colorGreen8(color)};${_colorBlue8(color)}';

        controller.appendDebugOutput(
          '\x1b[48;2;${rgb(nativeBackground)}m '
          '\x1b[0m '
          '\x1b[38;2;${rgb(nativeForeground)}m██\x1b[0m',
        );

        final key = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: key,
            child: buildView(
              showHeader: false,
              renderer: GhosttyTerminalRendererMode.renderState,
              backgroundColor: widgetBackground,
              foregroundColor: widgetForeground,
            ),
          ),
        );
        await tester.pumpAndSettle();

        final image = await _captureTerminalImageData(tester, key);
        final (:charWidth, :linePixels, :padding) = _measureTestMetrics();
        final rowCenterY = padding + (linePixels ~/ 2);
        final explicitBackgroundX = padding + (charWidth ~/ 2);

        expect(
          _pixelMatchesColor(
            image,
            x: explicitBackgroundX,
            y: rowCenterY,
            color: nativeBackground,
            tolerance: 8,
          ),
          isTrue,
        );
        expect(
          _pixelMatchesColor(
            image,
            x: explicitBackgroundX,
            y: rowCenterY,
            color: widgetBackground,
            tolerance: 8,
          ),
          isFalse,
        );
        expect(
          _countPixelsNearColor(image, color: nativeForeground, tolerance: 24),
          greaterThan(8),
        );
      },
    );

    for (final style in [1, 2, 3, 4, 5, 6]) {
      testWidgets(
        'cursor style $style becomes hollow on blur and can be hidden',
        (tester) async {
          if (!hasNativeTerminal) {
            markTestSkipped('native VT unavailable');
            return;
          }
          const active = Color(0xFFFF4FD8);
          const inactive = Color(0xFF8090A0);
          const background = Color(0xFF112233);
          controller.appendDebugOutput('\x1b[$style q');
          final focus = FocusNode();
          addTearDown(focus.dispose);
          final key = GlobalKey();
          Widget view({bool showCursor = true}) => RepaintBoundary(
            key: key,
            child: buildView(
              showHeader: false,
              autofocus: true,
              focusNode: focus,
              renderer: GhosttyTerminalRendererMode.renderState,
              backgroundColor: background,
              cursorColor: active,
              unfocusedCursorColor: inactive,
              showCursor: showCursor,
            ),
          );
          await tester.pumpWidget(view());
          await tester.pumpAndSettle();
          expect(focus.hasFocus, isTrue);
          final focusedImage = await _captureTerminalImageData(tester, key);
          expect(
            _countPixelsNearColor(focusedImage, color: active),
            greaterThan(0),
          );
          focus.unfocus();
          await tester.pumpAndSettle();
          expect(focus.hasFocus, isFalse);
          final blurredImage = await _captureTerminalImageData(tester, key);
          final (:charWidth, :linePixels, :padding) = _measureTestMetrics();
          expect(
            _pixelMatchesColor(
              blurredImage,
              x: padding + charWidth ~/ 2,
              y: padding + linePixels ~/ 2,
              color: background,
            ),
            isTrue,
          );
          expect(
            _countPixelsNearColor(blurredImage, color: inactive),
            greaterThan(0),
          );
          expect(_countPixelsNearColor(blurredImage, color: active), 0);
          focus.requestFocus();
          await tester.pumpAndSettle();
          await tester.pumpWidget(view(showCursor: false));
          await tester.pumpAndSettle();
          final hiddenImage = await _captureTerminalImageData(tester, key);
          expect(_countPixelsNearColor(hiddenImage, color: active), 0);
          await tester.pumpWidget(view());
          await tester.pumpAndSettle();
          final restoredImage = await _captureTerminalImageData(tester, key);
          expect(
            _countPixelsNearColor(restoredImage, color: active),
            greaterThan(0),
          );
          controller.appendDebugOutput('\x1b[?25l');
          await tester.pumpAndSettle();
          final guestHiddenImage = await _captureTerminalImageData(tester, key);
          expect(_countPixelsNearColor(guestHiddenImage, color: active), 0);
        },
      );
    }

    testWidgets('renderState honors widget cursor color', (tester) async {
      if (!hasNativeTerminal) {
        return;
      }

      const widgetCursor = Color(0xFFFF4FD8);

      controller.appendDebugOutput('abc');

      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: buildView(
            showHeader: false,
            autofocus: true,
            renderer: GhosttyTerminalRendererMode.renderState,
            backgroundColor: const Color(0xFF112233),
            foregroundColor: const Color(0xFFE6EDF3),
            cursorColor: widgetCursor,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final image = await _captureTerminalImageData(tester, key);
      final (:charWidth, :linePixels, :padding) = _measureTestMetrics();
      final cursorCenterX = padding + (3 * charWidth) + (charWidth ~/ 2);
      final cursorCenterY = padding + (linePixels ~/ 2);

      expect(
        _pixelMatchesColor(
          image,
          x: cursorCenterX,
          y: cursorCenterY,
          color: widgetCursor,
          tolerance: 24,
        ),
        isTrue,
      );
    });

    testWidgets(
      'renderState uses the native cursor color without an override',
      (tester) async {
        if (!hasNativeTerminal) {
          return;
        }

        const nativeCursor = Color(0xFFF04A7F);
        controller.appendDebugOutput('\x1b]12;#f04a7f\x07abc');
        expect(controller.renderSnapshot?.cursor.color, nativeCursor);

        final key = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: key,
            child: buildView(
              showHeader: false,
              autofocus: true,
              renderer: GhosttyTerminalRendererMode.renderState,
              backgroundColor: const Color(0xFF112233),
              honorNativeCursorColor: true,
            ),
          ),
        );
        await tester.pumpAndSettle();

        final image = await _captureTerminalImageData(tester, key);
        final (:charWidth, :linePixels, :padding) = _measureTestMetrics();
        expect(
          _pixelMatchesColor(
            image,
            x: padding + (3 * charWidth) + (charWidth ~/ 2),
            y: padding + (linePixels ~/ 2),
            color: nativeCursor,
            tolerance: 24,
          ),
          isTrue,
        );
      },
    );

    testWidgets('renderState blinks native cursor and styled text', (
      tester,
    ) async {
      if (!hasNativeTerminal) {
        return;
      }

      const blinkColor = Color(0xFF22CC66);
      controller.appendDebugOutput(
        '\x1b[38;2;34;204;102;5mX\x1b[0m'
        '\x1b]12;#22cc66\x07\x1b[1 q',
      );

      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: buildView(
            showHeader: false,
            autofocus: true,
            renderer: GhosttyTerminalRendererMode.renderState,
            backgroundColor: const Color(0xFF000000),
            honorNativeCursorColor: true,
          ),
        ),
      );
      await tester.pump();

      final visible = await _captureTerminalImageData(tester, key);
      final visiblePixels = _countPixelsNearColor(
        visible,
        color: blinkColor,
        tolerance: 40,
      );
      expect(visiblePixels, greaterThan(8));

      await tester.pump(const Duration(milliseconds: 500));
      final hidden = await _captureTerminalImageData(tester, key);
      final hiddenPixels = _countPixelsNearColor(
        hidden,
        color: blinkColor,
        tolerance: 40,
      );
      expect(hiddenPixels, lessThan(visiblePixels));

      controller.appendDebugOutput('activity');
      await tester.pump();
      final hiddenAfterActivity = await _captureTerminalImageData(tester, key);
      expect(
        _countPixelsNearColor(
          hiddenAfterActivity,
          color: blinkColor,
          tolerance: 40,
        ),
        lessThan(visiblePixels),
      );
    });

    testWidgets('renderState paints Kitty RGB placements', (tester) async {
      if (!hasNativeTerminal || !controller.buildInfo.kittyGraphics) {
        return;
      }

      const imageColor = Color(0xFFFF0000);
      controller.appendDebugOutput(
        '\x1b_Ga=T,t=d,f=24,i=8,p=8,s=1,v=1,c=1,r=1;/wAA\x1b\\'
        '\x1b[?25l',
      );
      expect(controller.renderSnapshot?.kittyPlacements, hasLength(1));

      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: buildView(
            showHeader: false,
            renderer: GhosttyTerminalRendererMode.renderState,
            backgroundColor: const Color(0xFF000000),
            padding: EdgeInsets.zero,
          ),
        ),
      );
      final (:charWidth, :linePixels, padding: _) = _measureTestMetrics();
      final image = await _captureDecodedKittyImage(
        tester,
        key,
        expectedColor: imageColor,
        x: charWidth ~/ 2,
        y: linePixels ~/ 2,
      );
      expect(
        _pixelMatchesColor(
          image,
          x: charWidth ~/ 2,
          y: linePixels ~/ 2,
          color: imageColor,
          tolerance: 8,
        ),
        isTrue,
      );
    });

    testWidgets('renderState paints Kitty Unicode virtual placements', (
      tester,
    ) async {
      if (!hasNativeTerminal || !controller.buildInfo.kittyGraphics) {
        return;
      }

      const firstPixelColor = Color(0xFFFF0000);
      const secondPixelColor = Color(0xFF0000FF);
      controller.appendDebugOutput(
        '\x1b_Ga=t,t=d,f=24,i=9,s=2,v=1;/wAAAAD/\x1b\\'
        '\x1b_Ga=p,i=9,p=9,U=1,c=2,r=1\x1b\\'
        '\x1b[38;5;9m'
        '\u{10EEEE}\u0305\u0305'
        '\u{10EEEE}\u0305\u030D'
        '\x1b[39m\x1b[?25l',
      );
      expect(controller.renderSnapshot?.kittyPlacements, hasLength(1));
      expect(
        controller.renderSnapshot?.kittyPlacements.single.isVirtual,
        isTrue,
      );

      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: buildView(
            showHeader: false,
            renderer: GhosttyTerminalRendererMode.renderState,
            backgroundColor: const Color(0xFF000000),
            padding: EdgeInsets.zero,
          ),
        ),
      );
      final (:charWidth, :linePixels, padding: _) = _measureTestMetrics();
      final image = await _captureDecodedKittyImage(
        tester,
        key,
        expectedColor: firstPixelColor,
        x: charWidth ~/ 2,
        y: linePixels ~/ 2,
        tolerance: 12,
      );
      expect(
        _pixelMatchesColor(
          image,
          x: charWidth ~/ 2,
          y: linePixels ~/ 2,
          color: firstPixelColor,
          tolerance: 12,
        ),
        isTrue,
      );
      expect(
        _pixelMatchesColor(
          image,
          x: charWidth + (charWidth ~/ 2),
          y: linePixels ~/ 2,
          color: secondPixelColor,
          tolerance: 12,
        ),
        isTrue,
      );
    });

    testWidgets(
      'renderState paints fractional Kitty virtual tiles across a line wrap',
      (tester) async {
        if (!hasNativeTerminal || !controller.buildInfo.kittyGraphics) {
          return;
        }

        const imageColor = Color(0xFFFF0000);
        final key = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: key,
            child: buildView(
              showHeader: false,
              renderer: GhosttyTerminalRendererMode.renderState,
              backgroundColor: const Color(0xFF000000),
              padding: EdgeInsets.zero,
            ),
          ),
        );

        final (:charWidth, :linePixels, padding: _) = _measureTestMetrics();
        controller.appendDebugOutput(
          '\x1b_Ga=t,t=d,f=24,i=10,s=1,v=1;/wAA\x1b\\'
          '\x1b_Ga=p,i=10,p=10,U=1,c=2,r=1\x1b\\'
          '\x1b[38;5;10m'
          '\x1b[${controller.cols}G'
          '\u{10EEEE}\u0305\u0305'
          '\u{10EEEE}\u0305\u030D'
          '\x1b[39m\x1b[?25l',
        );
        await tester.pump();
        expect(controller.renderSnapshot?.kittyPlacements, hasLength(2));

        final image = await _captureDecodedKittyImage(
          tester,
          key,
          expectedColor: imageColor,
          x: ((controller.cols - 1) * charWidth) + (charWidth ~/ 2),
          y: linePixels ~/ 2,
          tolerance: 12,
        );
        expect(
          _pixelMatchesColor(
            image,
            x: ((controller.cols - 1) * charWidth) + (charWidth ~/ 2),
            y: linePixels ~/ 2,
            color: imageColor,
            tolerance: 12,
          ),
          isTrue,
        );
        expect(
          _pixelMatchesColor(
            image,
            x: charWidth ~/ 2,
            y: linePixels + (linePixels ~/ 2),
            color: imageColor,
            tolerance: 12,
          ),
          isTrue,
        );
      },
    );

    testWidgets('renderState block cursor reveals the character under it', (
      tester,
    ) async {
      if (!hasNativeTerminal) {
        return;
      }

      const widgetCursor = Color(0xFF44D7FF);
      const cursorText = Color(0xFFFF2200);

      // Steady block, then park the cursor back on the 'b'.
      controller.appendDebugOutput('\x1b[2 qabc\x1b[D\x1b[D');

      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: buildView(
            showHeader: false,
            autofocus: true,
            renderer: GhosttyTerminalRendererMode.renderState,
            backgroundColor: const Color(0xFF112233),
            foregroundColor: const Color(0xFFE6EDF3),
            cursorColor: widgetCursor,
            cursorTextColor: cursorText,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final image = await _captureTerminalImageData(tester, key);
      // The glyph is re-drawn on top of the block in the cursor-text color,
      // so those pixels exist only because the cursor stopped hiding it.
      expect(
        _countPixelsNearColor(image, color: cursorText, tolerance: 16),
        greaterThan(0),
      );
    });

    testWidgets('renderState block cursor on a blank cell draws no glyph', (
      tester,
    ) async {
      if (!hasNativeTerminal) {
        return;
      }

      const widgetCursor = Color(0xFF44D7FF);
      const cursorText = Color(0xFFFF2200);

      // Cursor sits past the end of 'abc', on an empty cell.
      controller.appendDebugOutput('\x1b[2 qabc');

      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: buildView(
            showHeader: false,
            autofocus: true,
            renderer: GhosttyTerminalRendererMode.renderState,
            backgroundColor: const Color(0xFF112233),
            foregroundColor: const Color(0xFFE6EDF3),
            cursorColor: widgetCursor,
            cursorTextColor: cursorText,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final image = await _captureTerminalImageData(tester, key);
      expect(_countPixelsNearColor(image, color: cursorText, tolerance: 16), 0);
    });

    testWidgets('formatter block cursor reveals the character under it', (
      tester,
    ) async {
      if (!hasNativeTerminal) {
        return;
      }

      const widgetCursor = Color(0xFF44D7FF);
      const cursorText = Color(0xFFFF2200);

      final webLike = _FormatterOnlyController();
      addTearDown(webLike.dispose);
      // Step back onto the run so the cursor sits on a glyph whatever width
      // the view reflows to; left at the end it would sit on the blank cell
      // after the text. With no engine snapshot the column comes from the
      // formatter's own VT parse.
      webLike.appendDebugOutput('${'X' * 200}\x1b[3D');

      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: buildView(
            terminalController: webLike,
            showHeader: false,
            autofocus: true,
            renderer: GhosttyTerminalRendererMode.formatter,
            backgroundColor: const Color(0xFF112233),
            foregroundColor: const Color(0xFFE6EDF3),
            cursorColor: widgetCursor,
            cursorTextColor: cursorText,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final image = await _captureTerminalImageData(tester, key);
      expect(
        _countPixelsNearColor(image, color: cursorText, tolerance: 16),
        greaterThan(0),
      );
    });

    testWidgets('formatter block cursor on a blank cell draws no glyph', (
      tester,
    ) async {
      if (!hasNativeTerminal) {
        return;
      }

      const widgetCursor = Color(0xFF44D7FF);
      const cursorText = Color(0xFFFF2200);

      final webLike = _FormatterOnlyController();
      addTearDown(webLike.dispose);
      webLike.appendDebugOutput('abc');

      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: buildView(
            terminalController: webLike,
            showHeader: false,
            autofocus: true,
            renderer: GhosttyTerminalRendererMode.formatter,
            backgroundColor: const Color(0xFF112233),
            foregroundColor: const Color(0xFFE6EDF3),
            cursorColor: widgetCursor,
            cursorTextColor: cursorText,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final image = await _captureTerminalImageData(tester, key);
      expect(_countPixelsNearColor(image, color: cursorText, tolerance: 16), 0);
    });

    testWidgets('formatter prefers the native cursor position when available', (
      tester,
    ) async {
      if (!hasNativeTerminal) {
        return;
      }

      const widgetCursor = Color(0xFFFF4FD8);

      controller.appendDebugOutput('abc');

      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: buildView(
            showHeader: false,
            autofocus: true,
            renderer: GhosttyTerminalRendererMode.formatter,
            backgroundColor: const Color(0xFF112233),
            foregroundColor: const Color(0xFFE6EDF3),
            cursorColor: widgetCursor,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final image = await _captureTerminalImageData(tester, key);
      final (:charWidth, :linePixels, :padding) = _measureTestMetrics();
      final cursorCenterX = padding + (3 * charWidth) + (charWidth ~/ 2);
      final cursorCenterY = padding + (linePixels ~/ 2);

      expect(
        _pixelMatchesColor(
          image,
          x: cursorCenterX,
          y: cursorCenterY,
          color: widgetCursor,
          tolerance: 24,
        ),
        isTrue,
      );
    });

    testWidgets('renderState wide-tail cursor covers the full wide cell', (
      tester,
    ) async {
      if (!hasNativeTerminal) {
        return;
      }

      const widgetCursor = Color(0xFFFF44AA);
      controller.appendDebugOutput('界\x1b[D');
      expect(controller.renderSnapshot?.cursor.onWideTail, isTrue);

      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: buildView(
            showHeader: false,
            renderer: GhosttyTerminalRendererMode.renderState,
            backgroundColor: const Color(0xFF112233),
            foregroundColor: const Color(0xFFE6EDF3),
            cursorColor: widgetCursor,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final image = await _captureTerminalImageData(tester, key);
      final (:charWidth, :linePixels, :padding) = _measureTestMetrics();
      final rowCenterY = padding + (linePixels ~/ 2);
      final firstCellCenterX = padding + (charWidth ~/ 2);
      final secondCellCenterX = padding + charWidth + (charWidth ~/ 2);
      final thirdCellCenterX = padding + (2 * charWidth) + (charWidth ~/ 2);

      expect(
        _pixelMatchesColor(
          image,
          x: firstCellCenterX,
          y: rowCenterY,
          color: widgetCursor,
          tolerance: 30,
        ),
        isTrue,
      );
      expect(
        _pixelMatchesColor(
          image,
          x: secondCellCenterX,
          y: rowCenterY,
          color: widgetCursor,
          tolerance: 30,
        ),
        isTrue,
      );
      expect(
        _pixelMatchesColor(
          image,
          x: thirdCellCenterX,
          y: rowCenterY,
          color: widgetCursor,
          tolerance: 30,
        ),
        isFalse,
      );
    });

    testWidgets('renderState underline cursor paints on the bottom row edge', (
      tester,
    ) async {
      if (!hasNativeTerminal) {
        return;
      }

      const widgetCursor = Color(0xFF44D7FF);
      controller.appendDebugOutput('\x1b[4 qA');
      expect(
        controller.renderSnapshot?.cursor.visualStyle,
        GhosttyRenderStateCursorVisualStyle
            .GHOSTTY_RENDER_STATE_CURSOR_VISUAL_STYLE_UNDERLINE,
      );

      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: buildView(
            showHeader: false,
            renderer: GhosttyTerminalRendererMode.renderState,
            backgroundColor: const Color(0xFF112233),
            foregroundColor: const Color(0xFFE6EDF3),
            cursorColor: widgetCursor,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final image = await _captureTerminalImageData(tester, key);
      final (:charWidth, :linePixels, :padding) = _measureTestMetrics();
      final cursorX = padding + (charWidth ~/ 2);
      final cursorY = padding + linePixels - 2;

      expect(
        _pixelMatchesColor(
          image,
          x: cursorX,
          y: cursorY,
          color: widgetCursor,
          tolerance: 30,
        ),
        isTrue,
      );
    });

    testWidgets('renderState bar cursor stays on the leading cell edge', (
      tester,
    ) async {
      if (!hasNativeTerminal) {
        return;
      }

      const widgetCursor = Color(0xFF6EE7B7);
      controller.appendDebugOutput('\x1b[6 qA');
      expect(
        controller.renderSnapshot?.cursor.visualStyle,
        GhosttyRenderStateCursorVisualStyle
            .GHOSTTY_RENDER_STATE_CURSOR_VISUAL_STYLE_BAR,
      );

      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: buildView(
            showHeader: false,
            renderer: GhosttyTerminalRendererMode.renderState,
            backgroundColor: const Color(0xFF112233),
            foregroundColor: const Color(0xFFE6EDF3),
            cursorColor: widgetCursor,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final image = await _captureTerminalImageData(tester, key);
      final (:charWidth, :linePixels, :padding) = _measureTestMetrics();
      final rowCenterY = padding + (linePixels ~/ 2);
      final leadingEdgeX = padding + 1;
      final trailingCellX = padding + charWidth + (charWidth ~/ 2);

      expect(
        _pixelMatchesColor(
          image,
          x: leadingEdgeX,
          y: rowCenterY,
          color: widgetCursor,
          tolerance: 30,
        ),
        isTrue,
      );
      expect(
        _pixelMatchesColor(
          image,
          x: trailingCellX,
          y: rowCenterY,
          color: widgetCursor,
          tolerance: 30,
        ),
        isFalse,
      );
    });

    testWidgets('renderState honors widget hyperlink color', (tester) async {
      if (!hasNativeTerminal) {
        return;
      }

      const widgetHyperlink = Color(0xFFFFA347);
      controller.appendDebugOutput(
        '\x1b]8;;https://example.com\x1b\\\\link\x1b]8;;\x1b\\\\',
      );

      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: buildView(
            showHeader: false,
            renderer: GhosttyTerminalRendererMode.renderState,
            backgroundColor: const Color(0xFF112233),
            foregroundColor: const Color(0xFFE6EDF3),
            hyperlinkColor: widgetHyperlink,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final image = await _captureTerminalImageData(tester, key);
      expect(
        _countPixelsNearColor(image, color: widgetHyperlink, tolerance: 28),
        greaterThan(10),
      );
    });

    group('quiet hyperlinks', () {
      const accent = Color(0xFFFFA347);
      const foreground = Color(0xFFE6EDF3);
      const background = Color(0xFF112233);
      const pathUri = 'antgrid-path:?p=src%2Fa.ts&b=r&k=f';

      String link(String uri, String text) =>
          '\x1b]8;;$uri\x07$text\x1b]8;;\x07';

      // Pointer position over a cell's centre.
      Offset cellCentre(_TestMetrics m, int col, [int row = 0]) => Offset(
        (m.padding + (col * m.charWidth) + (m.charWidth ~/ 2)).toDouble(),
        (m.padding + (row * m.linePixels) + (m.linePixels ~/ 2)).toDouble(),
      );

      // Pixels that differ between two captures within the given cell range.
      int diffCells(
        _TerminalImageData a,
        _TerminalImageData b,
        _TestMetrics m, {
        int row = 0,
        int fromCol = 0,
        int toCol = 40,
      }) => _countDiffPixels(
        a,
        b,
        left: m.padding + (fromCol * m.charWidth),
        top: m.padding + (row * m.linePixels),
        right: m.padding + (toCol * m.charWidth),
        bottom: m.padding + ((row + 1) * m.linePixels),
      );

      Future<GlobalKey> pumpQuietView(
        WidgetTester tester, {
        GlobalKey? key,
        GhosttyTerminalController? terminalController,
        double width = 600,
      }) async {
        final boundaryKey = key ?? GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: boundaryKey,
            child: buildView(
              terminalController: terminalController,
              showHeader: false,
              showCursor: false,
              width: width,
              renderer: GhosttyTerminalRendererMode.renderState,
              backgroundColor: background,
              foregroundColor: foreground,
              hyperlinkColor: accent,
              isQuietHyperlink: _isQuietTestLink,
            ),
          ),
        );
        await tester.pumpAndSettle();
        return boundaryKey;
      }

      Future<TestGesture> startMouse(WidgetTester tester) async {
        final gesture = await tester.createGesture(
          kind: ui.PointerDeviceKind.mouse,
        );
        await gesture.addPointer(location: Offset.zero);
        addTearDown(gesture.removePointer);
        await tester.pump();
        return gesture;
      }

      // Outside the 600x400 view, so moving here leaves its mouse region.
      const outsideView = Offset(700, 500);

      // The explicit underline colour is what tells an underline apart from the
      // test font's solid glyph boxes.
      const underlineColour = '\x1b[58;2;0;255;0m';

      // The accent override applies only to a cell with no foreground of its
      // own, so a link that must show it has to be written in the default
      // colour.
      testWidgets('quiet link keeps the program colour', (tester) async {
        if (!hasNativeTerminal) {
          return;
        }

        controller.appendDebugOutput(
          '${link(pathUri, 'src/a.ts')}\r\n'
          '\x1b[38;2;255;0;0m${link(pathUri, 'src/b.ts')}',
        );

        final key = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: key,
            child: buildView(
              showHeader: false,
              showCursor: false,
              renderer: GhosttyTerminalRendererMode.renderState,
              backgroundColor: background,
              foregroundColor: foreground,
              hyperlinkColor: accent,
              isQuietHyperlink: _isQuietTestLink,
            ),
          ),
        );
        await tester.pumpAndSettle();

        final image = await _captureTerminalImageData(tester, key);
        expect(
          _countPixelsNearColor(image, color: foreground, tolerance: 24),
          greaterThan(10),
        );
        expect(
          _countPixelsNearColor(
            image,
            color: const Color(0xFFFF0000),
            tolerance: 24,
          ),
          greaterThan(0),
        );
        expect(_countPixelsNearColor(image, color: accent, tolerance: 28), 0);
      });

      testWidgets('link without the predicate stays accent', (tester) async {
        if (!hasNativeTerminal) {
          return;
        }

        controller.appendDebugOutput(link(pathUri, 'src/a.ts'));

        final key = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: key,
            child: buildView(
              showHeader: false,
              showCursor: false,
              renderer: GhosttyTerminalRendererMode.renderState,
              backgroundColor: background,
              foregroundColor: foreground,
              hyperlinkColor: accent,
            ),
          ),
        );
        await tester.pumpAndSettle();

        final image = await _captureTerminalImageData(tester, key);
        expect(
          _countPixelsNearColor(image, color: accent, tolerance: 28),
          greaterThan(10),
        );
      });

      // Two mentions of one path carry the same URI, so the hovered URI never
      // changes between them; only the hovered cell says which to underline.
      // Each mention has an explicit underline colour so the underline is
      // distinguishable from the test font's solid glyph boxes.
      testWidgets('hovering a quiet link underlines only that mention', (
        tester,
      ) async {
        if (!hasNativeTerminal) {
          return;
        }

        controller.appendDebugOutput(
          '\x1b[58;2;0;255;0m'
          '${link(pathUri, 'src/a.ts')}    ${link(pathUri, 'src/a.ts')}',
        );

        final key = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: key,
            child: buildView(
              showHeader: false,
              showCursor: false,
              renderer: GhosttyTerminalRendererMode.renderState,
              backgroundColor: background,
              foregroundColor: foreground,
              isQuietHyperlink: _isQuietTestLink,
            ),
          ),
        );
        await tester.pumpAndSettle();

        final (:charWidth, :linePixels, :padding) = _measureTestMetrics();
        Offset at(int col) => Offset(
          (padding + (col * charWidth) + (charWidth ~/ 2)).toDouble(),
          (padding + (linePixels ~/ 2)).toDouble(),
        );
        int diffOver(
          _TerminalImageData a,
          _TerminalImageData b, {
          required int fromCol,
          required int toCol,
        }) => _countDiffPixels(
          a,
          b,
          left: padding + (fromCol * charWidth),
          top: padding,
          right: padding + (toCol * charWidth),
          bottom: padding + linePixels,
        );

        final baseline = await _captureTerminalImageData(tester, key);

        final gesture = await tester.createGesture(
          kind: ui.PointerDeviceKind.mouse,
        );
        await gesture.addPointer(location: Offset.zero);
        addTearDown(gesture.removePointer);
        await tester.pump();

        await gesture.moveTo(at(2));
        await tester.pumpAndSettle();
        final onFirst = await _captureTerminalImageData(tester, key);
        expect(
          diffOver(baseline, onFirst, fromCol: 0, toCol: 8),
          greaterThan(0),
        );
        expect(diffOver(baseline, onFirst, fromCol: 8, toCol: 40), 0);

        await gesture.moveTo(at(14));
        await tester.pumpAndSettle();
        final onSecond = await _captureTerminalImageData(tester, key);
        expect(diffOver(baseline, onSecond, fromCol: 0, toCol: 12), 0);
        expect(
          diffOver(baseline, onSecond, fromCol: 12, toCol: 20),
          greaterThan(0),
        );
      });

      testWidgets('quiet hover underline follows a rejoined path to the next '
          'row', (tester) async {
        if (!hasNativeTerminal) {
          return;
        }

        // The font is only loaded once something has been laid out.
        await tester.pumpWidget(buildView(showHeader: false));
        await tester.pump();
        final (:charWidth, :linePixels, :padding) = _measureTestMetrics();

        // The bridge joins a path onto the next row when the row's block ends
        // within four columns of the right edge. Columns are 20, so the
        // boundary sits at an exclusive end of 16.
        Future<({int upper, int lower, int lowerFromAbove})> hover({
          required int firstRowChars,
        }) async {
          final linked = GhosttyTerminalController();
          addTearDown(linked.dispose);
          linked.appendDebugOutput(
            '\x1b[58;2;0;255;0m'
            '    ${link(pathUri, 'x' * firstRowChars)}\r\n'
            '  ${link(pathUri, 'y' * 9)}',
          );

          final key = GlobalKey();
          await tester.pumpWidget(
            RepaintBoundary(
              key: key,
              child: buildView(
                terminalController: linked,
                showHeader: false,
                showCursor: false,
                // A pixel of slack so float rounding cannot drop the 20th column.
                width: (2 * padding + 20 * charWidth + 1).toDouble(),
                renderer: GhosttyTerminalRendererMode.renderState,
                backgroundColor: background,
                foregroundColor: foreground,
                isQuietHyperlink: _isQuietTestLink,
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(linked.cols, 20);

          Offset at(int col, int row) => Offset(
            (padding + (col * charWidth) + (charWidth ~/ 2)).toDouble(),
            (padding + (row * linePixels) + (linePixels ~/ 2)).toDouble(),
          );
          int diffOver(
            _TerminalImageData a,
            _TerminalImageData b, {
            required int row,
            required int fromCol,
            required int toCol,
          }) => _countDiffPixels(
            a,
            b,
            left: padding + (fromCol * charWidth),
            top: padding + (row * linePixels),
            right: padding + (toCol * charWidth),
            bottom: padding + ((row + 1) * linePixels),
          );

          final baseline = await _captureTerminalImageData(tester, key);
          final gesture = await tester.createGesture(
            kind: ui.PointerDeviceKind.mouse,
          );
          await gesture.addPointer(location: Offset.zero);
          await tester.pump();

          await gesture.moveTo(at(5, 1));
          await tester.pumpAndSettle();
          final onLower = await _captureTerminalImageData(tester, key);

          await gesture.moveTo(at(5, 0));
          await tester.pumpAndSettle();
          final onUpper = await _captureTerminalImageData(tester, key);

          final result = (
            upper: diffOver(
              baseline,
              onLower,
              row: 0,
              fromCol: 4,
              toCol: 4 + firstRowChars,
            ),
            lower: diffOver(baseline, onLower, row: 1, fromCol: 2, toCol: 11),
            lowerFromAbove: diffOver(
              baseline,
              onUpper,
              row: 1,
              fromCol: 2,
              toCol: 11,
            ),
          );
          await gesture.removePointer();
          await tester.pumpWidget(const SizedBox.shrink());
          return result;
        }

        // Exclusive end 20: joined, in both directions.
        final joined = await hover(firstRowChars: 16);
        expect(joined.lower, greaterThan(0));
        expect(joined.upper, greaterThan(0));
        expect(joined.lowerFromAbove, greaterThan(0));

        // Exclusive end 16, exactly cols - 4: still joined.
        final atEdge = await hover(firstRowChars: 12);
        expect(atEdge.lower, greaterThan(0));
        expect(atEdge.upper, greaterThan(0));
        expect(atEdge.lowerFromAbove, greaterThan(0));

        // Exclusive end 15: one short, so the rows are separate links.
        final short = await hover(firstRowChars: 11);
        expect(short.lower, greaterThan(0));
        expect(short.upper, 0);
        expect(short.lowerFromAbove, 0);
      });

      testWidgets('adjacent accent and quiet links do not merge', (
        tester,
      ) async {
        if (!hasNativeTerminal) {
          return;
        }

        const programUri = 'https://example.com/a';
        controller.appendDebugOutput(
          '${link(programUri, 'aaaa')}${link(pathUri, 'bbbb')}\r\n'
          '${link(pathUri, 'bbbb')}${link(programUri, 'aaaa')}',
        );

        final key = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: key,
            child: buildView(
              showHeader: false,
              showCursor: false,
              renderer: GhosttyTerminalRendererMode.renderState,
              backgroundColor: background,
              foregroundColor: foreground,
              hyperlinkColor: accent,
              isQuietHyperlink: _isQuietTestLink,
            ),
          ),
        );
        await tester.pumpAndSettle();

        final (:charWidth, :linePixels, :padding) = _measureTestMetrics();
        final image = await _captureTerminalImageData(tester, key);
        int accentOver({
          required int row,
          required int fromCol,
          required int toCol,
        }) => _countPixelsNearColorIn(
          image,
          color: accent,
          tolerance: 28,
          left: padding + (fromCol * charWidth),
          top: padding + (row * linePixels),
          right: padding + (toCol * charWidth),
          bottom: padding + ((row + 1) * linePixels),
        );

        expect(accentOver(row: 0, fromCol: 0, toCol: 4), greaterThan(10));
        expect(accentOver(row: 0, fromCol: 4, toCol: 8), 0);
        expect(accentOver(row: 1, fromCol: 0, toCol: 4), 0);
        expect(accentOver(row: 1, fromCol: 4, toCol: 8), greaterThan(10));
      });

      testWidgets('formatter path keeps quiet links quiet', (tester) async {
        if (!hasNativeTerminal) {
          return;
        }

        Future<_TerminalImageData> paint({
          bool Function(String uri)? isQuietHyperlink,
        }) async {
          final linked = _LinkedSnapshotController(
            '\x1b]8;;$pathUri\x07src/a.ts\x1b]8;;\x07',
          );
          addTearDown(linked.dispose);
          final key = GlobalKey();
          await tester.pumpWidget(
            RepaintBoundary(
              key: key,
              child: buildView(
                terminalController: linked,
                showHeader: false,
                showCursor: false,
                renderer: GhosttyTerminalRendererMode.formatter,
                backgroundColor: background,
                foregroundColor: foreground,
                hyperlinkColor: accent,
                isQuietHyperlink: isQuietHyperlink,
              ),
            ),
          );
          await tester.pumpAndSettle();
          final image = await _captureTerminalImageData(tester, key);
          await tester.pumpWidget(const SizedBox.shrink());
          return image;
        }

        final quiet = await paint(isQuietHyperlink: _isQuietTestLink);
        expect(_countPixelsNearColor(quiet, color: accent, tolerance: 28), 0);
        expect(
          _countPixelsNearColor(quiet, color: foreground, tolerance: 24),
          greaterThan(10),
        );

        final loud = await paint();
        expect(
          _countPixelsNearColor(loud, color: accent, tolerance: 28),
          greaterThan(10),
        );
      });

      testWidgets('formatter path underlines a hovered quiet link', (
        tester,
      ) async {
        if (!hasNativeTerminal) {
          return;
        }

        final linked = _LinkedSnapshotController(
          '$underlineColour\x1b]8;;$pathUri\x07src/a.ts\x1b]8;;\x07',
        );
        addTearDown(linked.dispose);
        final key = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: key,
            child: buildView(
              terminalController: linked,
              showHeader: false,
              showCursor: false,
              renderer: GhosttyTerminalRendererMode.formatter,
              backgroundColor: background,
              foregroundColor: foreground,
              isQuietHyperlink: _isQuietTestLink,
            ),
          ),
        );
        await tester.pumpAndSettle();

        final m = _measureTestMetrics();
        final baseline = await _captureTerminalImageData(tester, key);

        final mouse = await startMouse(tester);
        await mouse.moveTo(cellCentre(m, 2));
        await tester.pumpAndSettle();
        final hovered = await _captureTerminalImageData(tester, key);
        expect(diffCells(baseline, hovered, m, toCol: 8), greaterThan(0));

        await mouse.moveTo(outsideView);
        await tester.pumpAndSettle();
        final left = await _captureTerminalImageData(tester, key);
        expect(diffCells(baseline, left, m), 0);
      });

      testWidgets('leaving a quiet link removes its underline', (tester) async {
        if (!hasNativeTerminal) {
          return;
        }

        controller.appendDebugOutput(
          '$underlineColour${link(pathUri, 'src/a.ts')}',
        );
        final key = await pumpQuietView(tester);
        final m = _measureTestMetrics();
        final baseline = await _captureTerminalImageData(tester, key);

        final mouse = await startMouse(tester);
        await mouse.moveTo(cellCentre(m, 2));
        await tester.pumpAndSettle();
        final hovered = await _captureTerminalImageData(tester, key);
        expect(diffCells(baseline, hovered, m, toCol: 8), greaterThan(0));

        await mouse.moveTo(outsideView);
        await tester.pumpAndSettle();
        final left = await _captureTerminalImageData(tester, key);
        expect(diffCells(baseline, left, m), 0);
      });

      testWidgets('swapping the controller drops the hovered link', (
        tester,
      ) async {
        if (!hasNativeTerminal) {
          return;
        }

        final output = '$underlineColour${link(pathUri, 'src/a.ts')}';
        final first = GhosttyTerminalController();
        addTearDown(first.dispose);
        first.appendDebugOutput(output);
        final key = await pumpQuietView(tester, terminalController: first);
        final m = _measureTestMetrics();
        final baseline = await _captureTerminalImageData(tester, key);

        final mouse = await startMouse(tester);
        await mouse.moveTo(cellCentre(m, 2));
        await tester.pumpAndSettle();
        final hovered = await _captureTerminalImageData(tester, key);
        expect(diffCells(baseline, hovered, m, toCol: 8), greaterThan(0));

        final second = GhosttyTerminalController();
        addTearDown(second.dispose);
        second.appendDebugOutput(output);
        await pumpQuietView(tester, key: key, terminalController: second);
        final swapped = await _captureTerminalImageData(tester, key);
        expect(diffCells(baseline, swapped, m), 0);
      });

      testWidgets('content rewritten under a still pointer is not underlined', (
        tester,
      ) async {
        if (!hasNativeTerminal) {
          return;
        }

        controller.appendDebugOutput(
          '$underlineColour${link(pathUri, 'src/a.ts')}',
        );
        final key = await pumpQuietView(tester);
        final m = _measureTestMetrics();
        final baseline = await _captureTerminalImageData(tester, key);

        final mouse = await startMouse(tester);
        await mouse.moveTo(cellCentre(m, 2));
        await tester.pumpAndSettle();
        final hovered = await _captureTerminalImageData(tester, key);
        expect(diffCells(baseline, hovered, m, toCol: 8), greaterThan(0));

        // Same text, different link: the pointer has not moved, so only the
        // content tells the view the hovered link is gone.
        controller.appendDebugOutput(
          '\x1b[H$underlineColour'
          '${link('antgrid-path:?p=other&b=r&k=f', 'src/a.ts')}',
        );
        await tester.pumpAndSettle();
        final rewritten = await _captureTerminalImageData(tester, key);

        await mouse.moveTo(outsideView);
        await tester.pumpAndSettle();
        final rewrittenAndLeft = await _captureTerminalImageData(tester, key);
        expect(diffCells(rewritten, rewrittenAndLeft, m), 0);
      });

      testWidgets('hovering a quiet link under mouse reporting underlines it', (
        tester,
      ) async {
        if (!hasNativeTerminal) {
          return;
        }

        // A detected link is an OSC 8 cell to the engine, so a plain click on
        // it opens it even while the program holds the mouse.
        controller.terminal.setMode(VtModes.normalMouse, true);
        controller.terminal.setMode(VtModes.sgrMouse, true);
        controller.appendDebugOutput(
          '$underlineColour${link(pathUri, 'src/a.ts')}',
        );
        final key = await pumpQuietView(tester);
        final m = _measureTestMetrics();
        final baseline = await _captureTerminalImageData(tester, key);

        final mouse = await startMouse(tester);
        await mouse.moveTo(cellCentre(m, 2));
        await tester.pumpAndSettle();
        final hovered = await _captureTerminalImageData(tester, key);
        expect(diffCells(baseline, hovered, m, toCol: 8), greaterThan(0));
      });

      Future<({GlobalKey key, _TestMetrics m})> pumpNarrowLinked(
        WidgetTester tester,
        String output,
      ) async {
        await tester.pumpWidget(buildView(showHeader: false));
        await tester.pump();
        final m = _measureTestMetrics();
        final linked = GhosttyTerminalController();
        addTearDown(linked.dispose);
        linked.appendDebugOutput('$underlineColour$output');
        final key = await pumpQuietView(
          tester,
          terminalController: linked,
          // A pixel of slack so float rounding cannot drop the 20th column.
          width: (2 * m.padding + 20 * m.charWidth + 1).toDouble(),
        );
        expect(linked.cols, 20);
        return (key: key, m: m);
      }

      Future<List<int>> underlinedRowsFrom(
        WidgetTester tester,
        TestGesture mouse,
        GlobalKey key,
        _TestMetrics m, {
        required int hoverRow,
        required int rows,
      }) async {
        final baseline = await _captureTerminalImageData(tester, key);
        await mouse.moveTo(cellCentre(m, 5, hoverRow));
        await tester.pumpAndSettle();
        final hovered = await _captureTerminalImageData(tester, key);
        await mouse.moveTo(outsideView);
        await tester.pumpAndSettle();
        return [
          for (var row = 0; row < rows; row++)
            if (diffCells(baseline, hovered, m, row: row, toCol: 20) > 0) row,
        ];
      }

      // A soft-wrapped line is one logical line, so the line cap never cuts a
      // long path that merely wraps at the window edge.
      testWidgets(
        'quiet hover underline follows a soft-wrapped path to its end',
        (tester) async {
          if (!hasNativeTerminal) {
            return;
          }

          final view = await pumpNarrowLinked(tester, link(pathUri, 'x' * 120));
          final mouse = await startMouse(tester);
          for (final hoverRow in [0, 3, 5]) {
            expect(
              await underlinedRowsFrom(
                tester,
                mouse,
                view.key,
                view.m,
                hoverRow: hoverRow,
                rows: 7,
              ),
              [0, 1, 2, 3, 4, 5],
              reason: 'hovering row $hoverRow',
            );
          }
        },
      );

      testWidgets('quiet hover underline joins at most three hard lines', (
        tester,
      ) async {
        if (!hasNativeTerminal) {
          return;
        }

        // Four full rows of one link split by hard breaks: every row ends at
        // the right edge, so only the line cap stops the join.
        final view = await pumpNarrowLinked(
          tester,
          List<String>.filled(4, link(pathUri, 'x' * 20)).join('\r\n'),
        );
        final mouse = await startMouse(tester);
        expect(
          await underlinedRowsFrom(
            tester,
            mouse,
            view.key,
            view.m,
            hoverRow: 0,
            rows: 5,
          ),
          [0, 1, 2],
        );
        expect(
          await underlinedRowsFrom(
            tester,
            mouse,
            view.key,
            view.m,
            hoverRow: 3,
            rows: 5,
          ),
          [1, 2, 3],
        );
      });

      testWidgets('quiet hover underline counts a soft-wrapped line once '
          'against the hard-line cap', (tester) async {
        if (!hasNativeTerminal) {
          return;
        }

        // Rows 0-1 are one soft-wrapped line; rows 2, 3 and 4 are one hard
        // line each. Three logical lines from row 0 reach row 3, not row 4.
        final view = await pumpNarrowLinked(
          tester,
          [
            link(pathUri, 'x' * 40),
            link(pathUri, 'x' * 20),
            link(pathUri, 'x' * 20),
            link(pathUri, 'x' * 20),
          ].join('\r\n'),
        );
        final mouse = await startMouse(tester);
        expect(
          await underlinedRowsFrom(
            tester,
            mouse,
            view.key,
            view.m,
            hoverRow: 0,
            rows: 6,
          ),
          [0, 1, 2, 3],
        );
        expect(
          await underlinedRowsFrom(
            tester,
            mouse,
            view.key,
            view.m,
            hoverRow: 4,
            rows: 6,
          ),
          [2, 3, 4],
        );
      });

      // The scroll layer moves before the engine does, so for a frame the
      // painted rows and the view's own start line disagree. Alternating
      // quiet and accent lines make any off-by-one swap every row's class.
      testWidgets('scrolling never classes a row against its neighbour', (
        tester,
      ) async {
        if (!hasNativeTerminal) {
          return;
        }

        const programUri = 'https://example.com/a';
        // The accent lines are longer, so the cells past the quiet width tell
        // the two kinds of line apart in the image.
        controller.appendDebugOutput(
          List<String>.generate(
            120,
            (i) =>
                i.isEven ? link(pathUri, 'q' * 6) : link(programUri, 'a' * 12),
          ).join('\r\n'),
        );
        final scrollController = ScrollController();
        addTearDown(scrollController.dispose);
        final key = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: key,
            child: buildView(
              scrollController: scrollController,
              showHeader: false,
              showCursor: false,
              renderer: GhosttyTerminalRendererMode.renderState,
              backgroundColor: background,
              foregroundColor: foreground,
              hyperlinkColor: accent,
              isQuietHyperlink: _isQuietTestLink,
            ),
          ),
        );
        await tester.pumpAndSettle();
        final m = _measureTestMetrics();

        void expectEveryRowClassedByItsOwnLine(_TerminalImageData image) {
          int near(Color color, int row, int fromCol, int toCol) =>
              _countPixelsNearColorIn(
                image,
                color: color,
                tolerance: 28,
                left: m.padding + (fromCol * m.charWidth),
                top: m.padding + (row * m.linePixels),
                right: m.padding + (toCol * m.charWidth),
                bottom: m.padding + ((row + 1) * m.linePixels),
              );
          var accentRows = 0;
          var quietRows = 0;
          for (var row = 0; row < 6; row++) {
            final tailInk =
                near(accent, row, 6, 12) + near(foreground, row, 6, 12);
            if (tailInk > 0) {
              accentRows++;
              expect(near(accent, row, 0, 6), greaterThan(10), reason: '$row');
            } else {
              quietRows++;
              expect(near(accent, row, 0, 6), 0, reason: '$row');
              expect(
                near(foreground, row, 0, 6),
                greaterThan(10),
                reason: '$row',
              );
            }
          }
          expect(accentRows, greaterThan(0));
          expect(quietRows, greaterThan(0));
        }

        // An odd distance, so a row paired with its neighbour's line flips.
        scrollController.jumpTo(3.0 * m.linePixels);
        await tester.pump();
        expectEveryRowClassedByItsOwnLine(
          await _captureTerminalImageData(tester, key),
        );

        await tester.pumpAndSettle();
        expectEveryRowClassedByItsOwnLine(
          await _captureTerminalImageData(tester, key),
        );
      });
    });

    testWidgets('scrollback does not paint the snapshot cursor', (
      tester,
    ) async {
      if (!hasNativeTerminal) {
        return;
      }

      Future<void> expectNoCursorInScrollback(
        GhosttyTerminalRendererMode renderer,
      ) async {
        final scrollController = ScrollController();
        addTearDown(scrollController.dispose);
        const widgetCursor = Color(0xFFFF00FF);
        final key = GlobalKey();

        controller.clear();
        controller.appendDebugOutput(
          List<String>.generate(120, (index) => 'Line $index').join('\r\n'),
        );

        await tester.pumpWidget(
          RepaintBoundary(
            key: key,
            child: buildView(
              showHeader: false,
              renderer: renderer,
              scrollController: scrollController,
              cursorColor: widgetCursor,
            ),
          ),
        );
        await tester.pumpAndSettle();

        scrollController.jumpTo(300);
        await tester.pumpAndSettle();

        final image = await _captureTerminalImageData(tester, key);
        expect(
          _countPixelsNearColor(image, color: widgetCursor, tolerance: 20),
          0,
        );
      }

      await expectNoCursorInScrollback(GhosttyTerminalRendererMode.formatter);
      await expectNoCursorInScrollback(GhosttyTerminalRendererMode.renderState);
    });

    testWidgets('renderState honors widget selection color', (tester) async {
      if (!hasNativeTerminal) {
        return;
      }

      const widgetSelection = Color(0xCCFF6A3D);
      controller.appendDebugOutput('select me');

      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: buildView(
            showHeader: false,
            autofocus: true,
            renderer: GhosttyTerminalRendererMode.renderState,
            backgroundColor: const Color(0xFF112233),
            foregroundColor: const Color(0xFFE6EDF3),
            selectionColor: widgetSelection,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyA);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyA);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();

      final image = await _captureTerminalImageData(tester, key);
      expect(
        _countPixelsNearColor(image, color: widgetSelection, tolerance: 32),
        greaterThan(20),
      );
    });

    testWidgets(
      'renderState selection remains visible over explicit native backgrounds',
      (tester) async {
        if (!hasNativeTerminal) {
          return;
        }

        const widgetSelection = Color(0xCC34D399);
        controller.appendDebugOutput('\x1b[44;97mBLUE\x1b[0m normal');

        final key = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: key,
            child: buildView(
              showHeader: false,
              autofocus: true,
              renderer: GhosttyTerminalRendererMode.renderState,
              backgroundColor: const Color(0xFF112233),
              foregroundColor: const Color(0xFFE6EDF3),
              selectionColor: widgetSelection,
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.keyA);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.keyA);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.pumpAndSettle();

        final image = await _captureTerminalImageData(tester, key);
        expect(
          _countPixelsNearColor(image, color: widgetSelection, tolerance: 32),
          greaterThan(20),
        );
      },
    );

    testWidgets(
      'formatter and renderState paint comparable mixed-width pixel coverage',
      (tester) async {
        if (!hasNativeTerminal) {
          return;
        }

        controller.appendDebugOutput('A🙂界e\u0301Z\r\nwide mix');

        final formatterStats = await _captureModePaintStats(
          tester,
          buildView: buildView,
          renderer: GhosttyTerminalRendererMode.formatter,
        );
        final renderStateStats = await _captureModePaintStats(
          tester,
          buildView: buildView,
          renderer: GhosttyTerminalRendererMode.renderState,
        );

        expect(formatterStats.nonBackgroundPixels, greaterThan(0));
        expect(renderStateStats.nonBackgroundPixels, greaterThan(0));

        final ratio =
            renderStateStats.nonBackgroundPixels /
            formatterStats.nonBackgroundPixels;
        expect(ratio, inInclusiveRange(0.55, 1.9));
      },
    );

    testWidgets(
      'formatter and renderState paint comparable inverse and blue background coverage',
      (tester) async {
        if (!hasNativeTerminal) {
          return;
        }

        controller.appendDebugOutput(
          '\x1b[7;31mINV\x1b[0m '
          '\x1b[44;97mBOX\x1b[0m '
          '\x1b[33mWARN\x1b[0m',
        );

        final formatterStats = await _captureModePaintStats(
          tester,
          buildView: buildView,
          renderer: GhosttyTerminalRendererMode.formatter,
        );
        final renderStateStats = await _captureModePaintStats(
          tester,
          buildView: buildView,
          renderer: GhosttyTerminalRendererMode.renderState,
        );

        expect(formatterStats.bluePixels, greaterThan(0));
        expect(renderStateStats.bluePixels, greaterThan(0));
        expect(formatterStats.redPixels, greaterThan(0));
        expect(renderStateStats.redPixels, greaterThan(0));

        final blueRatio =
            renderStateStats.bluePixels / formatterStats.bluePixels;
        final redRatio = renderStateStats.redPixels / formatterStats.redPixels;
        expect(blueRatio, inInclusiveRange(0.35, 2.8));
        expect(redRatio, inInclusiveRange(0.35, 2.8));
      },
    );

    testWidgets('box drawing borders paint as continuous strokes', (
      tester,
    ) async {
      if (!hasNativeTerminal) {
        return;
      }

      controller.appendDebugOutput('┌────┐\r\n│    │\r\n└────┘');

      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: buildView(
            renderer: GhosttyTerminalRendererMode.renderState,
            backgroundColor: const Color(0xFF0A0F14),
            foregroundColor: const Color(0xFFE6EDF3),
            fontSize: 14,
            lineHeight: 1.35,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final image = await _captureTerminalImageData(tester, key);
      const headerHeight = 28;
      final (:charWidth, :linePixels, :padding) = _measureTestMetrics();
      final topRowY = headerHeight + padding + (linePixels ~/ 2);
      final leftColX = padding + charWidth;
      final firstCellCenterX = padding + charWidth;
      final lastCellCenterX = padding + (5 * charWidth) + charWidth;
      final middleRowY =
          headerHeight + padding + linePixels + (linePixels ~/ 2);
      final bottomRowY =
          headerHeight + padding + (2 * linePixels) + (linePixels ~/ 2);

      expect(
        _countNonBackgroundPixelsInHorizontalSpan(
          image,
          y: topRowY,
          startX: firstCellCenterX,
          endX: lastCellCenterX,
        ),
        greaterThanOrEqualTo(lastCellCenterX - firstCellCenterX - 2),
      );
      expect(
        _countNonBackgroundPixelsInVerticalSpan(
          image,
          x: leftColX,
          startY: topRowY,
          endY: bottomRowY,
        ),
        greaterThanOrEqualTo(bottomRowY - topRowY - 2),
      );
      expect(_pixelIsNonBackground(image, x: leftColX, y: middleRowY), isTrue);
    });

    testWidgets('contrast floor preserves block graphics in mixed text runs', (
      tester,
    ) async {
      controller.appendDebugOutput(
        '\x1b[38;2;30;30;30m▀▄█▌▐▖▗▘▙▚▛▜▝▞▟░▒▓M\x1b[0m',
      );
      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: buildView(
            renderer: GhosttyTerminalRendererMode.renderState,
            showHeader: false,
            showCursor: false,
            backgroundColor: const Color(0xFF0A0A0A),
            minimumContrastRatio: 4.5,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final image = await _captureTerminalImageData(tester, key);
      final (:charWidth, :linePixels, :padding) = _measureTestMetrics();
      // OpenCode's top-half border retains the input background exactly.
      expect(
        _pixelMatchesColor(
          image,
          x: padding + charWidth ~/ 2,
          y: padding + linePixels ~/ 4,
          color: const Color(0xFF1E1E1E),
        ),
        isTrue,
      );
      // Bottom half remains the surrounding terminal background.
      expect(
        _pixelMatchesColor(
          image,
          x: padding + charWidth ~/ 2,
          y: padding + 3 * linePixels ~/ 4,
          color: const Color(0xFF0A0A0A),
        ),
        isTrue,
      );
      // Text in the SAME style run still receives the readability floor.
      final floored = ensureMinimumContrast(
        const Color(0xFF1E1E1E),
        const Color(0xFF0A0A0A),
        4.5,
      );
      var textPixels = 0;
      for (var y = padding; y < padding + linePixels; y++) {
        for (
          var x = padding + 18 * charWidth;
          x < padding + 19 * charWidth;
          x++
        ) {
          if (_pixelMatchesColor(image, x: x, y: y, color: floored)) {
            textPixels++;
          }
        }
      }
      expect(textPixels, greaterThan(0));
    }, skip: !hasNativeTerminal);

    for (final ratio in <double?>[null, 4.5]) {
      for (final explicitForeground in [false, true]) {
        testWidgets(
          'linked block graphics preserve foreground with contrast $ratio and explicit $explicitForeground',
          (tester) async {
            const accent = Color(0xFF303060);
            const explicit = Color(0xFF1E1E1E);
            const background = Color(0xFF0A0A0A);
            controller.appendDebugOutput(
              '\x1b]8;;https://example.com\x1b\\'
              '${explicitForeground ? '\x1b[38;2;30;30;30m' : ''}'
              '▀M\x1b[0m\x1b]8;;\x1b\\',
            );
            final key = GlobalKey();
            await tester.pumpWidget(
              RepaintBoundary(
                key: key,
                child: buildView(
                  renderer: GhosttyTerminalRendererMode.renderState,
                  showHeader: false,
                  showCursor: false,
                  backgroundColor: background,
                  hyperlinkColor: accent,
                  minimumContrastRatio: ratio,
                ),
              ),
            );
            await tester.pumpAndSettle();
            final image = await _captureTerminalImageData(tester, key);
            final (:charWidth, :linePixels, :padding) = _measureTestMetrics();
            final rawForeground = explicitForeground ? explicit : accent;
            expect(
              _pixelMatchesColor(
                image,
                x: padding + charWidth ~/ 2,
                y: padding + linePixels ~/ 4,
                color: rawForeground,
              ),
              isTrue,
            );
            final textForeground = ratio == null
                ? rawForeground
                : ensureMinimumContrast(rawForeground, background, ratio);
            var textPixels = 0;
            for (var y = padding; y < padding + linePixels; y++) {
              for (
                var x = padding + charWidth;
                x < padding + 2 * charWidth;
                x++
              ) {
                if (_pixelMatchesColor(
                  image,
                  x: x,
                  y: y,
                  color: textForeground,
                )) {
                  textPixels++;
                }
              }
            }
            expect(textPixels, greaterThan(0));
          },
          skip: !hasNativeTerminal,
        );
      }
    }

    testWidgets('rounded box corners paint into the expected quadrants', (
      tester,
    ) async {
      if (!hasNativeTerminal) {
        return;
      }

      controller.appendDebugOutput('╭─╮\r\n│ │\r\n╰─╯');

      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: buildView(
            renderer: GhosttyTerminalRendererMode.renderState,
            backgroundColor: const Color(0xFF0A0F14),
            foregroundColor: const Color(0xFFE6EDF3),
            fontSize: 14,
            lineHeight: 1.35,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final image = await _captureTerminalImageData(tester, key);
      const headerHeight = 28;
      final (:charWidth, :linePixels, :padding) = _measureTestMetrics();

      final topRowY = headerHeight + padding + (linePixels ~/ 2);
      final bottomRowY =
          headerHeight + padding + (2 * linePixels) + (linePixels ~/ 2);
      final leftCornerX = padding + 2;
      final rightCornerX = padding + (2 * charWidth) + 4;

      expect(
        _pixelIsNonBackground(image, x: leftCornerX, y: topRowY + 3),
        isTrue,
      );
      expect(
        _pixelIsNonBackground(image, x: leftCornerX, y: topRowY - 3),
        isFalse,
      );
      expect(
        _pixelIsNonBackground(image, x: rightCornerX, y: topRowY + 3),
        isTrue,
      );
      expect(
        _pixelIsNonBackground(image, x: rightCornerX, y: topRowY - 3),
        isFalse,
      );
      expect(
        _pixelIsNonBackground(image, x: leftCornerX, y: bottomRowY - 3),
        isTrue,
      );
      expect(
        _pixelIsNonBackground(image, x: leftCornerX, y: bottomRowY + 3),
        isFalse,
      );
      expect(
        _pixelIsNonBackground(image, x: rightCornerX, y: bottomRowY - 3),
        isTrue,
      );
      expect(
        _pixelIsNonBackground(image, x: rightCornerX, y: bottomRowY + 3),
        isFalse,
      );
    });

    testWidgets('renderState paints common tui symbols with visible coverage', (
      tester,
    ) async {
      if (!hasNativeTerminal) {
        return;
      }

      controller.appendDebugOutput('✓→▼—');

      final formatterStats = await _captureModePaintStats(
        tester,
        buildView: buildView,
        renderer: GhosttyTerminalRendererMode.formatter,
      );
      final renderStateStats = await _captureModePaintStats(
        tester,
        buildView: buildView,
        renderer: GhosttyTerminalRendererMode.renderState,
      );

      expect(formatterStats.nonBackgroundPixels, greaterThan(0));
      expect(renderStateStats.nonBackgroundPixels, greaterThan(0));

      final ratio =
          renderStateStats.nonBackgroundPixels /
          formatterStats.nonBackgroundPixels;
      expect(ratio, inInclusiveRange(0.55, 1.8));
    });

    testWidgets(
      'renderState paints btop braille and symbol glyphs with visible coverage',
      (tester) async {
        if (!hasNativeTerminal) {
          return;
        }

        controller.appendDebugOutput('▲■←↑↓↵°¹²³⁴ ⢰⢸⣀⣿');

        final formatterStats = await _captureModePaintStats(
          tester,
          buildView: buildView,
          renderer: GhosttyTerminalRendererMode.formatter,
        );
        final renderStateStats = await _captureModePaintStats(
          tester,
          buildView: buildView,
          renderer: GhosttyTerminalRendererMode.renderState,
        );

        expect(formatterStats.nonBackgroundPixels, greaterThan(0));
        expect(renderStateStats.nonBackgroundPixels, greaterThan(0));

        final ratio =
            renderStateStats.nonBackgroundPixels /
            formatterStats.nonBackgroundPixels;
        expect(ratio, inInclusiveRange(0.45, 2.2));
      },
    );

    testWidgets(
      'renderState preserves explicit blank cells between separated glyphs',
      (tester) async {
        if (!hasNativeTerminal) {
          return;
        }

        controller.appendDebugOutput('A\x1b[3CB');

        final formatterKey = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: formatterKey,
            child: buildView(
              renderer: GhosttyTerminalRendererMode.formatter,
              backgroundColor: const Color(0xFF0A0F14),
              foregroundColor: const Color(0xFFE6EDF3),
              fontSize: 14,
              lineHeight: 1.35,
            ),
          ),
        );
        await tester.pumpAndSettle();
        final formatterImage = await _captureTerminalImageData(
          tester,
          formatterKey,
        );

        final renderStateKey = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: renderStateKey,
            child: buildView(
              renderer: GhosttyTerminalRendererMode.renderState,
              backgroundColor: const Color(0xFF0A0F14),
              foregroundColor: const Color(0xFFE6EDF3),
              fontSize: 14,
              lineHeight: 1.35,
            ),
          ),
        );
        await tester.pumpAndSettle();
        final renderStateImage = await _captureTerminalImageData(
          tester,
          renderStateKey,
        );

        const headerHeight = 28;
        final (:charWidth, :linePixels, :padding) = _measureTestMetrics();
        final rowCenterY = headerHeight + padding + (linePixels ~/ 2);

        expect(
          _pixelIsNonBackground(
            formatterImage,
            x: padding + (charWidth ~/ 2),
            y: rowCenterY,
          ),
          isTrue,
        );
        expect(
          _pixelIsNonBackground(
            formatterImage,
            x: padding + (4 * charWidth) + (charWidth ~/ 2),
            y: rowCenterY,
          ),
          isTrue,
        );
        expect(
          _pixelIsNonBackground(
            renderStateImage,
            x: padding + (charWidth ~/ 2),
            y: rowCenterY,
          ),
          isTrue,
        );
        expect(
          _pixelIsNonBackground(
            renderStateImage,
            x: padding + (4 * charWidth) + (charWidth ~/ 2),
            y: rowCenterY,
          ),
          isTrue,
        );

        for (final gapCol in <int>[1, 2, 3]) {
          final gapCenterX = padding + (gapCol * charWidth) + (charWidth ~/ 2);
          expect(
            _pixelIsNonBackground(formatterImage, x: gapCenterX, y: rowCenterY),
            isFalse,
          );
          expect(
            _pixelIsNonBackground(
              renderStateImage,
              x: gapCenterX,
              y: rowCenterY,
            ),
            isFalse,
          );
        }
      },
    );

    testWidgets('renderState preserves wide glyph advance before later cells', (
      tester,
    ) async {
      if (!hasNativeTerminal) {
        return;
      }

      controller.appendDebugOutput('界\x1b[2CX');

      final formatterKey = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: formatterKey,
          child: buildView(
            renderer: GhosttyTerminalRendererMode.formatter,
            backgroundColor: const Color(0xFF0A0F14),
            foregroundColor: const Color(0xFFE6EDF3),
            fontSize: 14,
            lineHeight: 1.35,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final formatterImage = await _captureTerminalImageData(
        tester,
        formatterKey,
      );

      final renderStateKey = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: renderStateKey,
          child: buildView(
            renderer: GhosttyTerminalRendererMode.renderState,
            backgroundColor: const Color(0xFF0A0F14),
            foregroundColor: const Color(0xFFE6EDF3),
            fontSize: 14,
            lineHeight: 1.35,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final renderStateImage = await _captureTerminalImageData(
        tester,
        renderStateKey,
      );

      const headerHeight = 28;
      final (:charWidth, :linePixels, :padding) = _measureTestMetrics();
      final rowCenterY = headerHeight + padding + (linePixels ~/ 2);

      expect(
        _pixelIsNonBackground(
          formatterImage,
          x: padding + (charWidth ~/ 2),
          y: rowCenterY,
        ),
        isTrue,
      );
      expect(
        _pixelIsNonBackground(
          renderStateImage,
          x: padding + (charWidth ~/ 2),
          y: rowCenterY,
        ),
        isTrue,
      );

      for (final gapCol in <int>[2, 3]) {
        final gapCenterX = padding + (gapCol * charWidth) + (charWidth ~/ 2);
        expect(
          _pixelIsNonBackground(formatterImage, x: gapCenterX, y: rowCenterY),
          isFalse,
        );
        expect(
          _pixelIsNonBackground(renderStateImage, x: gapCenterX, y: rowCenterY),
          isFalse,
        );
      }

      final trailingGlyphX = padding + (4 * charWidth) + (charWidth ~/ 2);
      expect(
        _pixelIsNonBackground(formatterImage, x: trailingGlyphX, y: rowCenterY),
        isTrue,
      );
      expect(
        _pixelIsNonBackground(
          renderStateImage,
          x: trailingGlyphX,
          y: rowCenterY,
        ),
        isTrue,
      );
    });

    testWidgets('renderState keeps text after an Indic word on its columns', (
      tester,
    ) async {
      if (!hasNativeTerminal) {
        markTestSkipped('needs the native terminal library');
        return;
      }

      // The engine gives each of the three spacing vowel signs its own cell,
      // so the word fills columns 0-5, where Dart's grapheme rules see only
      // three clusters. The space is column 6 and "abc" columns 7-9.
      controller.appendDebugOutput('முடிவு abc');

      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: buildView(
            renderer: GhosttyTerminalRendererMode.renderState,
            backgroundColor: const Color(0xFF0A0F14),
            foregroundColor: const Color(0xFFE6EDF3),
            fontSize: 14,
            lineHeight: 1.35,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final image = await _captureTerminalImageData(tester, key);

      const headerHeight = 28;
      final (:charWidth, :linePixels, :padding) = _measureTestMetrics();
      final rowCenterY = headerHeight + padding + (linePixels ~/ 2);
      bool inked(int col) => _pixelIsNonBackground(
        image,
        x: padding + (col * charWidth) + (charWidth ~/ 2),
        y: rowCenterY,
      );

      // The test font has no Tamil glyphs, so only the Latin letters ink.
      // Re-split by Dart's grapheme rules, the run used to give its three
      // spare cells to "abc", painting them at columns 4, 6 and 8.
      expect(inked(6), isFalse, reason: 'column 6 is the space');
      for (final col in <int>[7, 8, 9]) {
        expect(inked(col), isTrue, reason: 'column $col holds a letter');
      }
      expect(inked(10), isFalse, reason: 'nothing follows "abc"');
    });

    testWidgets(
      'formatter and renderState paint comparable underline coverage',
      (tester) async {
        if (!hasNativeTerminal) {
          return;
        }

        controller.appendDebugOutput('plain \x1b[4;34mblue\x1b[0m');

        final formatterKey = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: formatterKey,
            child: buildView(
              renderer: GhosttyTerminalRendererMode.formatter,
              backgroundColor: const Color(0xFF0A0F14),
              foregroundColor: const Color(0xFFE6EDF3),
              fontSize: 14,
              lineHeight: 1.35,
            ),
          ),
        );
        await tester.pumpAndSettle();
        final formatterImage = await _captureTerminalImageData(
          tester,
          formatterKey,
        );

        final renderStateKey = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: renderStateKey,
            child: buildView(
              renderer: GhosttyTerminalRendererMode.renderState,
              backgroundColor: const Color(0xFF0A0F14),
              foregroundColor: const Color(0xFFE6EDF3),
              fontSize: 14,
              lineHeight: 1.35,
            ),
          ),
        );
        await tester.pumpAndSettle();
        final renderStateImage = await _captureTerminalImageData(
          tester,
          renderStateKey,
        );

        const headerHeight = 28;
        final (:charWidth, :linePixels, :padding) = _measureTestMetrics();
        final underlineY = headerHeight + padding + linePixels - 3;
        final underlineStartX = padding + (6 * charWidth);
        final underlineEndX = padding + (10 * charWidth) - 2;

        final formatterUnderlinePixels =
            _countNonBackgroundPixelsInHorizontalSpan(
              formatterImage,
              y: underlineY,
              startX: underlineStartX,
              endX: underlineEndX,
            );
        final renderStateUnderlinePixels =
            _countNonBackgroundPixelsInHorizontalSpan(
              renderStateImage,
              y: underlineY,
              startX: underlineStartX,
              endX: underlineEndX,
            );

        expect(formatterUnderlinePixels, greaterThan(0));
        expect(renderStateUnderlinePixels, greaterThan(0));

        final underlineRatio =
            renderStateUnderlinePixels / formatterUnderlinePixels;
        expect(underlineRatio, inInclusiveRange(0.45, 1.9));
      },
    );

    testWidgets(
      'formatter and renderState paint comparable selection coverage over custom glyphs',
      (tester) async {
        if (!hasNativeTerminal) {
          return;
        }

        controller.appendDebugOutput('╭─╮\r\n│✓│\r\n╰─╯');

        Future<_TerminalPaintStats> captureSelectedStats(
          GhosttyTerminalRendererMode renderer,
        ) async {
          final key = GlobalKey();
          await tester.pumpWidget(
            RepaintBoundary(
              key: key,
              child: buildView(
                autofocus: true,
                renderer: renderer,
                backgroundColor: const Color(0xFF0A0F14),
                foregroundColor: const Color(0xFFE6EDF3),
                fontSize: 14,
                lineHeight: 1.35,
              ),
            ),
          );
          await tester.pumpAndSettle();

          await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
          await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
          await tester.sendKeyDownEvent(LogicalKeyboardKey.keyA);
          await tester.sendKeyUpEvent(LogicalKeyboardKey.keyA);
          await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
          await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
          await tester.pumpAndSettle();

          return _captureTerminalPaintStats(tester, key);
        }

        final formatterStats = await captureSelectedStats(
          GhosttyTerminalRendererMode.formatter,
        );
        final renderStateStats = await captureSelectedStats(
          GhosttyTerminalRendererMode.renderState,
        );

        expect(formatterStats.bluePixels, greaterThan(0));
        expect(renderStateStats.bluePixels, greaterThan(0));

        final blueRatio =
            renderStateStats.bluePixels / formatterStats.bluePixels;
        final nonBackgroundRatio =
            renderStateStats.nonBackgroundPixels /
            formatterStats.nonBackgroundPixels;

        expect(blueRatio, inInclusiveRange(0.4, 2.5));
        expect(nonBackgroundRatio, inInclusiveRange(0.55, 1.9));
      },
    );

    testWidgets('updates when controller notifies', (tester) async {
      if (!hasNativeTerminal) {
        return;
      }

      GhosttyTerminalSelectionContent<GhosttyTerminalSelection>? currentContent;

      await tester.pumpWidget(
        buildView(
          showHeader: false,
          autofocus: true,
          onSelectionContentChanged: (c) => currentContent = c,
        ),
      );

      final initialRevision = controller.revision;
      controller.appendDebugOutput('new output');
      await tester.pump();

      expect(controller.revision, greaterThan(initialRevision));
      expect(controller.lines.single, 'new output');

      // Verify the rendered widget tree reflects the new content by selecting
      // the word at the first visible row via triple-tap.
      const firstRowTarget = Offset(30, 24);
      await tester.tapAt(firstRowTarget);
      await tester.pump(const Duration(milliseconds: 40));
      await tester.tapAt(firstRowTarget);
      await tester.pump(const Duration(milliseconds: 40));
      await tester.tapAt(firstRowTarget);
      await tester.pumpAndSettle();

      expect(currentContent, isNotNull);
      // The rendered first row contains the newly appended text.
      expect(currentContent?.text, anyOf(equals('new'), equals('output')));
    });

    testWidgets('autofocus requests focus on build', (tester) async {
      final focusNode = FocusNode();
      addTearDown(focusNode.dispose);

      await tester.pumpWidget(buildView(autofocus: true, focusNode: focusNode));
      await tester.pumpAndSettle();

      expect(focusNode.hasFocus, isTrue);
    });

    testWidgets('pointer down claims focus from a sibling text field', (
      tester,
    ) async {
      final terminalFocusNode = FocusNode();
      final editorFocusNode = FocusNode();
      addTearDown(terminalFocusNode.dispose);
      addTearDown(editorFocusNode.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                SizedBox(
                  width: 320,
                  height: 56,
                  child: TextField(focusNode: editorFocusNode),
                ),
                SizedBox(
                  width: 600,
                  height: 320,
                  child: GhosttyTerminalView(
                    controller: controller,
                    focusNode: terminalFocusNode,
                    interactionPolicy:
                        GhosttyTerminalInteractionPolicy.terminalMouseFirst,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump();

      editorFocusNode.requestFocus();
      await tester.pump();
      expect(editorFocusNode.hasFocus, isTrue);

      final gesture = await tester.createGesture(
        kind: ui.PointerDeviceKind.touch,
      );
      await gesture.down(tester.getCenter(find.byType(GhosttyTerminalView)));
      await tester.pump();

      expect(terminalFocusNode.hasFocus, isTrue);
      expect(editorFocusNode.hasFocus, isFalse);

      await gesture.up();
      await tester.pump(const Duration(milliseconds: 50));
    });

    testWidgets('switches controllers correctly', (tester) async {
      if (!hasNativeTerminal) {
        return;
      }

      final controller2 = GhosttyTerminalController();
      addTearDown(controller2.dispose);

      controller.appendDebugOutput('from controller 1');
      await tester.pumpWidget(buildView());
      await tester.pump();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 600,
              height: 400,
              child: GhosttyTerminalView(controller: controller2),
            ),
          ),
        ),
      );

      controller2.appendDebugOutput('from controller 2');
      await tester.pump();

      expect(controller2.lines.single, 'from controller 2');
    });

    testWidgets('applies custom styling props', (tester) async {
      await tester.pumpWidget(
        buildView(
          backgroundColor: const Color(0xFF000000),
          foregroundColor: const Color(0xFFFFFFFF),
          fontSize: 18,
          lineHeight: 1.5,
          padding: const EdgeInsets.all(24),
        ),
      );

      expect(find.byType(GhosttyTerminalView), findsOneWidget);
    });

    testWidgets('cell width scale changes the reported grid columns', (
      tester,
    ) async {
      final defaultController = GhosttyTerminalController();
      addTearDown(defaultController.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 600,
              height: 400,
              child: GhosttyTerminalView(controller: defaultController),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final defaultCols = defaultController.cols;

      final scaledController = GhosttyTerminalController();
      addTearDown(scaledController.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 600,
              height: 400,
              child: GhosttyTerminalView(
                controller: scaledController,
                fontFamily: 'monospace',
                cellWidthScale: 1.25,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(scaledController.cols, lessThan(defaultCols));
    });

    testWidgets('handles many lines without overflow', (tester) async {
      if (!hasNativeTerminal) {
        return;
      }

      final manyLines = List.generate(200, (i) => 'Line $i').join('\r\n');
      controller.appendDebugOutput(manyLines);

      await tester.pumpWidget(buildView());
      await tester.pump();

      expect(controller.lineCount, 200);
      expect(controller.lines.first, 'Line 0');
      expect(controller.lines.last, 'Line 199');
    });

    testWidgets('vertical scrollbar drag updates the visible transcript', (
      tester,
    ) async {
      if (!hasNativeTerminal) {
        return;
      }

      GhosttyTerminalSelectionContent<GhosttyTerminalSelection>? currentContent;
      controller.appendDebugOutput(
        List<String>.generate(120, (index) => 'Line $index').join('\r\n'),
      );

      await tester.pumpWidget(
        buildView(
          showHeader: false,
          showVerticalScrollbar: true,
          autofocus: true,
          onSelectionContentChanged: (content) => currentContent = content,
        ),
      );
      await tester.pumpAndSettle();

      const firstRowTarget = Offset(30, 24);
      await tester.tapAt(firstRowTarget);
      await tester.pump(const Duration(milliseconds: 40));
      await tester.tapAt(firstRowTarget);
      await tester.pump(const Duration(milliseconds: 40));
      await tester.tapAt(firstRowTarget);
      await tester.pumpAndSettle();

      expect(currentContent, isNotNull);
      final liveBottomRowText = currentContent?.text;

      final scrollbar = await tester.startGesture(const Offset(595, 48));
      await scrollbar.moveTo(const Offset(595, 320));
      await scrollbar.up();
      await tester.pumpAndSettle();

      await tester.tapAt(firstRowTarget);
      await tester.pump(const Duration(milliseconds: 40));
      await tester.tapAt(firstRowTarget);
      await tester.pump(const Duration(milliseconds: 40));
      await tester.tapAt(firstRowTarget);
      await tester.pumpAndSettle();

      expect(currentContent, isNotNull);
      expect(currentContent?.text, isNot(liveBottomRowText));
    });

    testWidgets(
      'ancestor NotificationListener receives terminal scroll notifications',
      (tester) async {
        if (!hasNativeTerminal) {
          return;
        }

        final scrollController = ScrollController();
        addTearDown(scrollController.dispose);
        final notifications = <ScrollNotification>[];

        controller.appendDebugOutput(
          List<String>.generate(120, (index) => 'Line $index').join('\r\n'),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: NotificationListener<ScrollNotification>(
                onNotification: (notification) {
                  notifications.add(notification);
                  return false;
                },
                child: SizedBox(
                  width: 600,
                  height: 400,
                  child: GhosttyTerminalView(
                    controller: controller,
                    showHeader: false,
                    scrollController: scrollController,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        scrollController.jumpTo(300);
        await tester.pumpAndSettle();

        expect(notifications, isNotEmpty);
      },
    );

    testWidgets('external ScrollController drives transcript scrolling', (
      tester,
    ) async {
      if (!hasNativeTerminal) {
        return;
      }

      final scrollController = ScrollController();
      addTearDown(scrollController.dispose);
      GhosttyTerminalSelectionContent<GhosttyTerminalSelection>? currentContent;
      controller.appendDebugOutput(
        List<String>.generate(120, (index) => 'Line $index').join('\r\n'),
      );

      await tester.pumpWidget(
        buildView(
          showHeader: false,
          autofocus: true,
          scrollController: scrollController,
          onSelectionContentChanged: (content) => currentContent = content,
        ),
      );
      await tester.pumpAndSettle();

      const firstRowTarget = Offset(30, 24);
      await tester.tapAt(firstRowTarget);
      await tester.pump(const Duration(milliseconds: 40));
      await tester.tapAt(firstRowTarget);
      await tester.pump(const Duration(milliseconds: 40));
      await tester.tapAt(firstRowTarget);
      await tester.pumpAndSettle();
      expect(currentContent, isNotNull);
      final liveBottomRowText = currentContent?.text;

      scrollController.jumpTo(300);
      await tester.pumpAndSettle();

      await tester.tapAt(firstRowTarget);
      await tester.pump(const Duration(milliseconds: 40));
      await tester.tapAt(firstRowTarget);
      await tester.pump(const Duration(milliseconds: 40));
      await tester.tapAt(firstRowTarget);
      await tester.pumpAndSettle();

      expect(currentContent, isNotNull);
      expect(currentContent?.text, isNot(liveBottomRowText));
    });

    testWidgets('completed desktop triple-click does not keep auto-scrolling', (
      tester,
    ) async {
      if (!hasNativeTerminal) {
        return;
      }

      final scrollController = ScrollController();
      addTearDown(scrollController.dispose);
      controller.appendDebugOutput(
        List<String>.generate(120, (index) => 'Line $index').join('\r\n'),
      );

      await tester.pumpWidget(
        buildView(
          showHeader: false,
          autofocus: true,
          scrollController: scrollController,
        ),
      );
      await tester.pumpAndSettle();

      scrollController.jumpTo(300);
      await tester.pumpAndSettle();
      final before = controller.viewportScrollbar!;
      final beforeOffsetFromBottom =
          before.total - before.length - before.offset;

      const firstRowTarget = Offset(30, 24);
      await tester.tapAt(firstRowTarget);
      await tester.pump(const Duration(milliseconds: 40));
      await tester.tapAt(firstRowTarget);
      await tester.pump(const Duration(milliseconds: 40));
      await tester.tapAt(firstRowTarget);
      await tester.pumpAndSettle();

      final after = controller.viewportScrollbar!;
      expect(after.total - after.length - after.offset, beforeOffsetFromBottom);
      expect(scrollController.offset, 300);
    });

    testWidgets('new output cannot overwrite a pending local viewport scroll', (
      tester,
    ) async {
      if (!hasNativeTerminal) {
        return;
      }

      final scrollController = ScrollController();
      addTearDown(scrollController.dispose);
      controller.appendDebugOutput(
        List<String>.generate(120, (index) => 'Line $index').join('\r\n'),
      );

      await tester.pumpWidget(
        buildView(showHeader: false, scrollController: scrollController),
      );
      await tester.pumpAndSettle();

      final observedOffsets = <double>[];
      scrollController.addListener(
        () => observedOffsets.add(scrollController.offset),
      );
      scrollController.jumpTo(300);
      controller.appendDebugOutput('\r\nTail');
      await tester.pumpAndSettle();

      expect(observedOffsets, isNot(contains(0.0)));
      expect(scrollController.offset, 300);
    });

    testWidgets('a trackpad two-finger scroll drives a program holding the '
        'mouse', (tester) async {
      if (!hasNativeTerminal) {
        return;
      }

      final recording = _RecordingTerminalController();
      addTearDown(recording.dispose);
      recording.appendDebugOutput(
        List<String>.generate(120, (index) => 'Line $index').join('\r\n'),
      );
      recording.terminal.setMode(VtModes.normalMouse, true);
      recording.terminal.setMode(VtModes.sgrMouse, true);

      await tester.pumpWidget(
        buildView(
          terminalController: recording,
          showHeader: false,
          autofocus: true,
        ),
      );
      await tester.pumpAndSettle();

      final metrics = _measureTestMetrics();
      final pointer = TestPointer(1, PointerDeviceKind.trackpad);
      await tester.sendEventToBinding(
        pointer.panZoomStart(const Offset(200, 200)),
      );
      await tester.pump();
      for (var step = 1; step <= 4; step++) {
        await tester.sendEventToBinding(
          pointer.panZoomUpdate(
            const Offset(200, 200),
            pan: Offset(0, step * metrics.linePixels.toDouble()),
          ),
        );
        await tester.pump();
      }
      await tester.sendEventToBinding(pointer.panZoomEnd());
      await tester.pumpAndSettle();

      expect(
        recording.mouseEvents.map((event) => event.button),
        contains(GhosttyMouseButton.GHOSTTY_MOUSE_BUTTON_FOUR),
      );
    });

    testWidgets('wheel deltas smaller than a line still scroll', (
      tester,
    ) async {
      if (!hasNativeTerminal) {
        return;
      }

      final scrollController = ScrollController();
      addTearDown(scrollController.dispose);
      controller.appendDebugOutput(
        List<String>.generate(120, (index) => 'Line $index').join('\r\n'),
      );

      await tester.pumpWidget(
        buildView(
          showHeader: false,
          autofocus: true,
          scrollController: scrollController,
        ),
      );
      await tester.pumpAndSettle();

      scrollController.jumpTo(150);
      await tester.pumpAndSettle();
      final before = scrollController.offset;

      final metrics = _measureTestMetrics();
      final subLine = metrics.linePixels / 4;
      final pointer = TestPointer(1, PointerDeviceKind.mouse);
      await tester.sendEventToBinding(pointer.hover(const Offset(200, 200)));
      for (var step = 0; step < 8; step++) {
        await tester.sendEventToBinding(pointer.scroll(Offset(0, -subLine)));
        await tester.pump();
      }
      await tester.pumpAndSettle();

      expect(scrollController.offset, isNot(before));
    });

    testWidgets(
      'new terminal activity snaps the viewport back to the live bottom when enabled',
      (tester) async {
        if (!hasNativeTerminal) {
          return;
        }

        final scrollController = ScrollController();
        addTearDown(scrollController.dispose);
        GhosttyTerminalSelectionContent<GhosttyTerminalSelection>?
        currentContent;

        controller.appendDebugOutput(
          List<String>.generate(120, (index) => 'Line $index').join('\r\n'),
        );

        await tester.pumpWidget(
          buildView(
            showHeader: false,
            autofocus: true,
            scrollController: scrollController,
            autoFollowOnActivity: true,
            onSelectionContentChanged: (c) => currentContent = c,
          ),
        );
        await tester.pumpAndSettle();

        // Probe the visible first row before scrolling — should be near the
        // bottom of the transcript (offset is 0, content runs to "Line 119").
        const firstRowTarget = Offset(30, 24);
        await tester.tapAt(firstRowTarget);
        await tester.pump(const Duration(milliseconds: 40));
        await tester.tapAt(firstRowTarget);
        await tester.pump(const Duration(milliseconds: 40));
        await tester.tapAt(firstRowTarget);
        await tester.pumpAndSettle();
        // The rendered first row at the live bottom must not be "Line 0".
        expect(currentContent?.text, isNot('Line 0'));

        scrollController.jumpTo(300);
        await tester.pumpAndSettle();
        expect(scrollController.offset, greaterThan(0));

        // Triple-tap the first visible row at the scrolled position.
        currentContent = null;
        await tester.tapAt(firstRowTarget);
        await tester.pump(const Duration(milliseconds: 40));
        await tester.tapAt(firstRowTarget);
        await tester.pump(const Duration(milliseconds: 40));
        await tester.tapAt(firstRowTarget);
        await tester.pumpAndSettle();
        // Scrolled up, so the first visible row should be from earlier lines.
        expect(currentContent?.text, isNot('Tail'));

        controller.appendDebugOutput('\r\nTail');
        await tester.pumpAndSettle();

        // Auto-follow snaps back to offset 0.
        expect(scrollController.offset, 0);

        // Probe the rendered first row after snap — should be near the bottom,
        // not "Line 0" which is far up the transcript.
        currentContent = null;
        await tester.tapAt(firstRowTarget);
        await tester.pump(const Duration(milliseconds: 40));
        await tester.tapAt(firstRowTarget);
        await tester.pump(const Duration(milliseconds: 40));
        await tester.tapAt(firstRowTarget);
        await tester.pumpAndSettle();
        expect(currentContent, isNotNull);
        expect(currentContent?.text, isNot('Line 0'));
      },
    );

    testWidgets(
      'new terminal activity does not move the viewport when auto follow is disabled',
      (tester) async {
        if (!hasNativeTerminal) {
          return;
        }

        final scrollController = ScrollController();
        addTearDown(scrollController.dispose);
        GhosttyTerminalSelectionContent<GhosttyTerminalSelection>?
        currentContent;

        controller.appendDebugOutput(
          List<String>.generate(120, (index) => 'Line $index').join('\r\n'),
        );

        await tester.pumpWidget(
          buildView(
            showHeader: false,
            autofocus: true,
            scrollController: scrollController,
            autoFollowOnActivity: false,
            onSelectionContentChanged: (c) => currentContent = c,
          ),
        );
        await tester.pumpAndSettle();

        scrollController.jumpTo(300);
        await tester.pumpAndSettle();
        final preservedOffset = scrollController.offset;
        expect(preservedOffset, greaterThan(0));

        // Probe the first visible row at the scrolled position.
        const firstRowTarget = Offset(30, 24);
        await tester.tapAt(firstRowTarget);
        await tester.pump(const Duration(milliseconds: 40));
        await tester.tapAt(firstRowTarget);
        await tester.pump(const Duration(milliseconds: 40));
        await tester.tapAt(firstRowTarget);
        await tester.pumpAndSettle();
        // Scrolled up — first row is not the live-bottom tail.
        expect(currentContent?.text, isNot('Tail'));
        final scrolledRowText = currentContent?.text;

        controller.appendDebugOutput('\r\nTail');
        await tester.pumpAndSettle();

        // Without auto-follow the same transcript row stays visible. Since the
        // Flutter scroll layer measures from the live bottom, its coordinate
        // grows when a new row is appended below that held viewport.
        final bar = controller.viewportScrollbar!;
        final expectedOffset =
            (bar.total - bar.length - bar.offset) *
            _measureTestMetrics().linePixels;
        expect(scrollController.offset, expectedOffset);
        expect(scrollController.offset, greaterThan(preservedOffset));

        // The rendered first row must still show the same content as before the
        // new output arrived — the viewport did not move.
        currentContent = null;
        await tester.tapAt(firstRowTarget);
        await tester.pump(const Duration(milliseconds: 40));
        await tester.tapAt(firstRowTarget);
        await tester.pump(const Duration(milliseconds: 40));
        await tester.tapAt(firstRowTarget);
        await tester.pumpAndSettle();
        expect(currentContent, isNotNull);
        expect(currentContent?.text, scrolledRowText);
      },
    );

    testWidgets(
      'keyboard input jumps back to the live bottom even when auto follow is disabled',
      (tester) async {
        if (!hasNativeTerminal) {
          return;
        }

        final scrollController = ScrollController();
        addTearDown(scrollController.dispose);
        GhosttyTerminalSelectionContent<GhosttyTerminalSelection>?
        currentContent;

        controller.appendDebugOutput(
          List<String>.generate(120, (index) => 'Line $index').join('\r\n'),
        );

        await tester.pumpWidget(
          buildView(
            showHeader: false,
            autofocus: true,
            scrollController: scrollController,
            autoFollowOnActivity: false,
            onSelectionContentChanged: (c) => currentContent = c,
          ),
        );
        await tester.pumpAndSettle();

        scrollController.jumpTo(300);
        await tester.pumpAndSettle();
        expect(scrollController.offset, greaterThan(0));

        // Probe the rendered first row at the scrolled position — should be
        // somewhere in the middle of the transcript (e.g. a mid-range "Line N").
        const firstRowTarget = Offset(30, 24);
        await tester.tapAt(firstRowTarget);
        await tester.pump(const Duration(milliseconds: 40));
        await tester.tapAt(firstRowTarget);
        await tester.pump(const Duration(milliseconds: 40));
        await tester.tapAt(firstRowTarget);
        await tester.pumpAndSettle();
        expect(currentContent?.text, isNot('Line 119'));

        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();

        // Keyboard input snaps back to the live bottom.
        expect(scrollController.offset, 0);

        // The rendered first row must now show content from near the bottom of
        // the transcript — not from far-up "Line 0".
        currentContent = null;
        await tester.tapAt(firstRowTarget);
        await tester.pump(const Duration(milliseconds: 40));
        await tester.tapAt(firstRowTarget);
        await tester.pump(const Duration(milliseconds: 40));
        await tester.tapAt(firstRowTarget);
        await tester.pumpAndSettle();
        expect(currentContent, isNotNull);
        expect(currentContent?.text, isNot('Line 0'));
      },
    );

    testWidgets('handles empty lines and explicit line starts', (tester) async {
      if (!hasNativeTerminal) {
        return;
      }

      controller.appendDebugOutput('line1\r\n\r\n\r\nline4');

      await tester.pumpWidget(buildView());
      await tester.pump();

      expect(controller.lines, ['line1', '', '', 'line4']);
    });

    testWidgets('select-all and escape expose selection callbacks', (
      tester,
    ) async {
      if (!hasNativeTerminal) {
        return;
      }

      GhosttyTerminalSelection? currentSelection;
      GhosttyTerminalSelectionContent<GhosttyTerminalSelection>? currentContent;
      controller.appendDebugOutput('hello  \r\nsecond line');

      await tester.pumpWidget(
        buildView(
          autofocus: true,
          onSelectionChanged: (selection) => currentSelection = selection,
          onSelectionContentChanged: (content) => currentContent = content,
        ),
      );
      await tester.pumpAndSettle();

      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyA);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyA);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();

      expect(currentSelection, isNotNull);
      expect(currentContent?.text, 'hello\nsecond line');

      await tester.sendKeyDownEvent(LogicalKeyboardKey.escape);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.escape);
      await tester.pump();

      expect(currentSelection, isNull);
      expect(currentContent, isNull);
    });

    testWidgets(
      'a wheel scroll clamped at the top reports it, and one that moves does not',
      (tester) async {
        if (!hasNativeTerminal) {
          return;
        }

        // The hook a host needs when the engine's transcript is not the whole
        // transcript: without it the terminal simply stops at its first line
        // and the rest is unreachable by the gesture that should reach it.
        var pastTop = 0;
        // Several screens, so there is real scrollback to walk up through
        // before the top is reached.
        controller.appendDebugOutput(
          List<String>.generate(120, (index) => 'Line $index').join('\r\n'),
        );

        await tester.pumpWidget(
          buildView(
            showHeader: false,
            autofocus: true,
            onScrollPastTop: () => pastTop++,
          ),
        );
        await tester.pumpAndSettle();

        final metrics = _measureTestMetrics();
        final pointer = TestPointer(1, PointerDeviceKind.mouse);
        await tester.sendEventToBinding(pointer.hover(const Offset(200, 200)));

        await tester.sendEventToBinding(
          pointer.scroll(Offset(0, -metrics.linePixels * 3)),
        );
        await tester.pumpAndSettle();
        expect(
          pastTop,
          0,
          reason:
              'a scroll that actually moved the transcript is not the '
              'user asking for content this view does not hold',
        );

        // Far above the first line the engine holds.
        for (var step = 0; step < 60; step++) {
          await tester.sendEventToBinding(
            pointer.scroll(Offset(0, -metrics.linePixels * 4)),
          );
          await tester.pump();
        }
        await tester.pumpAndSettle();
        expect(pastTop, greaterThan(0));

        // Scrolling back down is never a request for more history.
        final atTop = pastTop;
        await tester.sendEventToBinding(
          pointer.scroll(Offset(0, metrics.linePixels * 4)),
        );
        await tester.pumpAndSettle();
        expect(pastTop, atTop);
      },
    );

    testWidgets(
      'a key the terminal declines moves neither the viewport nor the selection',
      (tester) async {
        if (!hasNativeTerminal) {
          return;
        }

        // The static-transcript host: a view over an engine with no transport,
        // so every key is declined. Page Up is the first key such a reader
        // presses, and following it to the live bottom returns them to the
        // exact place they were scrolling away from.
        controller.appendDebugOutput(
          List<String>.generate(120, (index) => 'Line $index').join('\r\n'),
        );

        await tester.pumpWidget(buildView(showHeader: false, autofocus: true));
        await tester.pumpAndSettle();

        final metrics = _measureTestMetrics();
        final pointer = TestPointer(1, PointerDeviceKind.mouse);
        await tester.sendEventToBinding(pointer.hover(const Offset(200, 200)));
        await tester.sendEventToBinding(
          pointer.scroll(Offset(0, -metrics.linePixels * 6)),
        );
        await tester.pumpAndSettle();
        final scrolledOffset = controller.viewportScrollbar?.offset;
        expect(scrolledOffset, isNotNull);

        await tester.sendKeyDownEvent(LogicalKeyboardKey.pageUp);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.pageUp);
        await tester.pumpAndSettle();
        expect(controller.viewportScrollbar?.offset, scrolledOffset);

        // The same key, once something is listening, still does what typing
        // into a live terminal has always done.
        controller.attachExternalTransport(writeBytes: (_) => true);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.pageUp);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.pageUp);
        await tester.pumpAndSettle();
        expect(controller.viewportScrollbar?.offset, isNot(scrolledOffset));
      },
    );

    testWidgets('selectionController clears a live selection', (tester) async {
      if (!hasNativeTerminal) {
        return;
      }

      // The host case: a screen replaced wholesale under anchors the user set
      // against the previous screen. Nothing the view can see distinguishes
      // that write from ordinary output, so the host says so, and everything
      // resolved from those anchors has to go with it.
      final selectionController = GhosttyTerminalSelectionController();
      GhosttyTerminalSelection? currentSelection;
      GhosttyTerminalSelectionContent<GhosttyTerminalSelection>? currentContent;
      controller.appendDebugOutput('hello  \r\nsecond line');

      await tester.pumpWidget(
        buildView(
          autofocus: true,
          selectionController: selectionController,
          onSelectionChanged: (selection) => currentSelection = selection,
          onSelectionContentChanged: (content) => currentContent = content,
        ),
      );
      await tester.pumpAndSettle();

      expect(selectionController.hasSelection, isFalse);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyA);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyA);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();

      expect(currentSelection, isNotNull);
      expect(selectionController.hasSelection, isTrue);

      selectionController.clear();
      await tester.pump();

      expect(currentSelection, isNull);
      expect(currentContent, isNull);
      expect(selectionController.hasSelection, isFalse);

      // Idempotent, because a host replacing the screen at frame rate calls it
      // on every replace and cannot be asked to track whether one is live.
      selectionController.clear();
      await tester.pump();
      expect(currentSelection, isNull);
    });

    testWidgets('selectionController detaches with its view', (tester) async {
      if (!hasNativeTerminal) {
        return;
      }

      final selectionController = GhosttyTerminalSelectionController();
      controller.appendDebugOutput('hello world');

      await tester.pumpWidget(
        buildView(autofocus: true, selectionController: selectionController),
      );
      await tester.pumpAndSettle();
      expect(selectionController.hasSelection, isFalse);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();

      // A handle outliving its view answers for nothing and calls into
      // nothing, rather than reaching a disposed State.
      expect(selectionController.hasSelection, isFalse);
      selectionController.clear();
    });

    testWidgets('double click selects the whole word', (tester) async {
      if (!hasNativeTerminal) {
        return;
      }

      GhosttyTerminalSelection? currentSelection;
      controller.appendDebugOutput('hello world');

      await tester.pumpWidget(
        buildView(
          showHeader: false,
          autofocus: true,
          onSelectionChanged: (selection) => currentSelection = selection,
        ),
      );
      await tester.pumpAndSettle();

      const target = Offset(30, 24);
      await tester.tapAt(target);
      await tester.pump(const Duration(milliseconds: 40));
      await tester.tapAt(target);
      await tester.pumpAndSettle();

      expect(currentSelection, isNotNull);
      expect(controller.snapshot.textForSelection(currentSelection!), 'hello');
    });

    testWidgets(
      'single tap after word selection clears instead of selecting a cell',
      (tester) async {
        if (!hasNativeTerminal) {
          return;
        }

        GhosttyTerminalSelection? currentSelection;
        GhosttyTerminalSelectionContent<GhosttyTerminalSelection>?
        currentContent;
        controller.appendDebugOutput('hello world');

        await tester.pumpWidget(
          buildView(
            showHeader: false,
            autofocus: true,
            onSelectionChanged: (selection) => currentSelection = selection,
            onSelectionContentChanged: (content) => currentContent = content,
          ),
        );
        await tester.pumpAndSettle();

        const wordTarget = Offset(30, 24);
        await tester.tapAt(wordTarget);
        await tester.pump(const Duration(milliseconds: 40));
        await tester.tapAt(wordTarget);
        await tester.pumpAndSettle();

        expect(currentSelection, isNotNull);
        expect(currentContent?.text, 'hello');

        await tester.pump(const Duration(milliseconds: 500));
        await tester.tapAt(const Offset(78, 24));
        await tester.pumpAndSettle();

        expect(currentSelection, isNull);
        expect(currentContent, isNull);
      },
    );

    testWidgets(
      'renderState double click selects words on wrapped visible rows',
      (tester) async {
        if (!hasNativeTerminal) {
          return;
        }

        GhosttyTerminalSelectionContent<GhosttyTerminalSelection>?
        currentContent;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 120,
                height: 160,
                child: GhosttyTerminalView(
                  controller: controller,
                  autofocus: true,
                  showHeader: false,
                  renderer: GhosttyTerminalRendererMode.renderState,
                  onSelectionContentChanged: (content) =>
                      currentContent = content,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        controller.appendDebugOutput('${'a' * (controller.cols - 1)} target');
        await tester.pumpAndSettle();

        const target = Offset(30, 43);
        await tester.tapAt(target);
        await tester.pump(const Duration(milliseconds: 40));
        await tester.tapAt(target);
        await tester.pumpAndSettle();

        expect(currentContent, isNotNull);
        expect(currentContent?.text, 'target');
      },
    );

    testWidgets('renderState taps open visible URLs on wrapped rows', (
      tester,
    ) async {
      if (!hasNativeTerminal) {
        return;
      }

      String? openedUri;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 120,
              height: 160,
              child: GhosttyTerminalView(
                controller: controller,
                autofocus: true,
                showHeader: false,
                renderer: GhosttyTerminalRendererMode.renderState,
                onOpenHyperlink: (uri) async {
                  openedUri = uri;
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      controller.appendDebugOutput(
        '${'a' * (controller.cols - 1)} https://example.com/docs',
      );
      await tester.pumpAndSettle();

      const target = Offset(30, 43);
      await tester.tapAt(target);
      await tester.pumpAndSettle();

      expect(openedUri, 'https://example.com/docs');
    });

    testWidgets('taps open OSC 8 hyperlinks whose text is not a URL', (
      tester,
    ) async {
      if (!hasNativeTerminal) {
        return;
      }

      String? openedUri;

      await tester.pumpWidget(
        buildView(
          showHeader: false,
          autofocus: true,
          onOpenHyperlink: (uri) async {
            openedUri = uri;
          },
        ),
      );
      await tester.pumpAndSettle();

      // Visible text that no URL regex could match, so a hit here can only come
      // from the OSC 8 payload itself.
      const uri = 'https://github.com/antgrid-ai/antgrid/pull/13';
      const label = 'antgrid-ai/antgrid#13';
      controller.appendDebugOutput('\x1b]8;;$uri\x07$label\x1b]8;;\x07');
      await tester.pumpAndSettle();

      final (:charWidth, :linePixels, :padding) = _measureTestMetrics();
      await tester.tapAt(
        Offset(
          (padding + (5 * charWidth) + (charWidth ~/ 2)).toDouble(),
          (padding + (linePixels ~/ 2)).toDouble(),
        ),
      );
      await tester.pumpAndSettle();

      expect(openedUri, uri);
    });

    // Under mouse reporting the program owns the pointer, with one carve-out:
    // cells it marked up as an explicit OSC 8 link. Everything else — bare-URL
    // matches, ordinary cells, non-primary buttons — keeps reaching it, and
    // neither path may leave it holding half a click.
    Future<String?> clickLinkUnderMouseReporting(
      WidgetTester tester,
      _RecordingTerminalController controller, {
      required bool holdShift,
      String output =
          '\x1B]8;;https://github.com/antgrid-ai/antgrid/pull/13\x07'
          'antgrid-ai/antgrid#13\x1B]8;;\x07',
      int col = 5,
      int buttons = kPrimaryButton,
    }) async {
      String? openedUri;
      controller.terminal.setMode(VtModes.normalMouse, true);
      controller.terminal.setMode(VtModes.sgrMouse, true);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 600,
              height: 400,
              child: GhosttyTerminalView(
                controller: controller,
                autofocus: true,
                showHeader: false,
                onOpenHyperlink: (uri) async {
                  openedUri = uri;
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      controller.appendDebugOutput(output);
      await tester.pumpAndSettle();

      final (:charWidth, :linePixels, :padding) = _measureTestMetrics();
      final target = Offset(
        (padding + (col * charWidth) + (charWidth ~/ 2)).toDouble(),
        (padding + (linePixels ~/ 2)).toDouble(),
      );

      if (holdShift) {
        await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      }
      final gesture = await _startMouseGesture(
        tester,
        target,
        buttons: buttons,
      );
      await tester.pump(const Duration(milliseconds: 40));
      await gesture.up();
      await tester.pumpAndSettle();
      if (holdShift) {
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      }
      return openedUri;
    }

    testWidgets('a plain click under mouse reporting opens an OSC 8 link', (
      tester,
    ) async {
      if (!hasNativeTerminal) {
        return;
      }

      final controller = _RecordingTerminalController();
      addTearDown(controller.dispose);

      final opened = await clickLinkUnderMouseReporting(
        tester,
        controller,
        holdShift: false,
      );

      expect(opened, 'https://github.com/antgrid-ai/antgrid/pull/13');
      // Both halves withheld: a release with no press leaves the program
      // tracking a button that is not down.
      final actions = controller.mouseEvents.map((event) => event.action);
      expect(
        actions,
        isNot(contains(GhosttyMouseAction.GHOSTTY_MOUSE_ACTION_PRESS)),
      );
      expect(
        actions,
        isNot(contains(GhosttyMouseAction.GHOSTTY_MOUSE_ACTION_RELEASE)),
      );
    });

    testWidgets('a plain click beside the link still drives the program', (
      tester,
    ) async {
      if (!hasNativeTerminal) {
        return;
      }

      final controller = _RecordingTerminalController();
      addTearDown(controller.dispose);

      final opened = await clickLinkUnderMouseReporting(
        tester,
        controller,
        holdShift: false,
        // Two leading spaces, so column 0 is outside the linked cells.
        output:
            '  \x1B]8;;https://github.com/antgrid-ai/antgrid/pull/13\x07'
            'antgrid-ai/antgrid#13\x1B]8;;\x07',
        col: 0,
      );

      expect(opened, isNull);
      expect(
        controller.mouseEvents.map((event) => event.action),
        contains(GhosttyMouseAction.GHOSTTY_MOUSE_ACTION_PRESS),
      );
    });

    testWidgets('a right click on the link still drives the program', (
      tester,
    ) async {
      if (!hasNativeTerminal) {
        return;
      }

      final controller = _RecordingTerminalController();
      addTearDown(controller.dispose);

      final opened = await clickLinkUnderMouseReporting(
        tester,
        controller,
        holdShift: false,
        buttons: kSecondaryButton,
      );

      expect(opened, isNull);
      expect(
        controller.mouseEvents.map((event) => event.action),
        contains(GhosttyMouseAction.GHOSTTY_MOUSE_ACTION_PRESS),
      );
    });

    testWidgets('a plain click on a bare URL stays with the program', (
      tester,
    ) async {
      if (!hasNativeTerminal) {
        return;
      }

      final controller = _RecordingTerminalController();
      addTearDown(controller.dispose);

      final opened = await clickLinkUnderMouseReporting(
        tester,
        controller,
        holdShift: false,
        // No OSC 8 anywhere: a regex guess about visible text is not grounds
        // for taking a click off a program that asked for the mouse.
        output: 'see https://example.com/docs for more',
        col: 6,
      );

      expect(opened, isNull);
      expect(
        controller.mouseEvents.map((event) => event.action),
        contains(GhosttyMouseAction.GHOSTTY_MOUSE_ACTION_PRESS),
      );
    });

    // The affordance has to agree with the click, or the cell paints as a link
    // and nothing about hovering it says whether that means anything.
    Future<MouseCursor> hoverCursorUnderMouseReporting(
      WidgetTester tester,
      _RecordingTerminalController controller, {
      required String output,
      required int col,
    }) async {
      controller.terminal.setMode(VtModes.normalMouse, true);
      controller.terminal.setMode(VtModes.sgrMouse, true);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 600,
              height: 400,
              child: GhosttyTerminalView(
                controller: controller,
                autofocus: true,
                showHeader: false,
                onOpenHyperlink: (uri) async {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      controller.appendDebugOutput(output);
      await tester.pumpAndSettle();

      final (:charWidth, :linePixels, :padding) = _measureTestMetrics();
      final gesture = await tester.createGesture(
        kind: ui.PointerDeviceKind.mouse,
      );
      await gesture.addPointer(location: Offset.zero);
      addTearDown(gesture.removePointer);
      await tester.pump();
      await gesture.moveTo(
        Offset(
          (padding + (col * charWidth) + (charWidth ~/ 2)).toDouble(),
          (padding + (linePixels ~/ 2)).toDouble(),
        ),
      );
      await tester.pumpAndSettle();

      return tester
          .widget<MouseRegion>(
            find
                .descendant(
                  of: find.byType(GhosttyTerminalView),
                  matching: find.byType(MouseRegion),
                )
                .first,
          )
          .cursor;
    }

    testWidgets('hovering an OSC 8 link under mouse reporting marks it', (
      tester,
    ) async {
      if (!hasNativeTerminal) {
        return;
      }

      final controller = _RecordingTerminalController();
      addTearDown(controller.dispose);

      final cursor = await hoverCursorUnderMouseReporting(
        tester,
        controller,
        output:
            '\x1B]8;;https://github.com/antgrid-ai/antgrid/pull/13\x07'
            'antgrid-ai/antgrid#13\x1B]8;;\x07',
        col: 5,
      );

      expect(cursor, SystemMouseCursors.click);
    });

    testWidgets('hovering a bare URL under mouse reporting does not', (
      tester,
    ) async {
      if (!hasNativeTerminal) {
        return;
      }

      final controller = _RecordingTerminalController();
      addTearDown(controller.dispose);

      // A plain click here goes to the program, so the pointer must not
      // advertise otherwise. Shift is what makes this one reachable.
      final cursor = await hoverCursorUnderMouseReporting(
        tester,
        controller,
        output: 'see https://example.com/docs for more',
        col: 6,
      );

      expect(cursor, SystemMouseCursors.text);
    });

    // The cursor says "a link is here"; only the host can say where it goes.
    testWidgets('onHyperlinkHover reports entering and leaving a link', (
      tester,
    ) async {
      if (!hasNativeTerminal) {
        return;
      }

      final controller = _RecordingTerminalController();
      addTearDown(controller.dispose);
      controller.terminal.setMode(VtModes.normalMouse, true);
      controller.terminal.setMode(VtModes.sgrMouse, true);

      final reported = <String?>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 600,
              height: 400,
              child: GhosttyTerminalView(
                controller: controller,
                autofocus: true,
                showHeader: false,
                onHyperlinkHover: reported.add,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      const uri = 'https://github.com/antgrid-ai/antgrid/pull/13';
      // Two leading spaces, so column 0 is outside the linked cells.
      controller.appendDebugOutput(
        '  \x1B]8;;$uri\x07antgrid-ai/antgrid#13\x1B]8;;\x07',
      );
      await tester.pumpAndSettle();

      final (:charWidth, :linePixels, :padding) = _measureTestMetrics();
      Offset at(int col) => Offset(
        (padding + (col * charWidth) + (charWidth ~/ 2)).toDouble(),
        (padding + (linePixels ~/ 2)).toDouble(),
      );

      final gesture = await tester.createGesture(
        kind: ui.PointerDeviceKind.mouse,
      );
      await gesture.addPointer(location: Offset.zero);
      addTearDown(gesture.removePointer);
      await tester.pump();

      await gesture.moveTo(at(4));
      await tester.pumpAndSettle();
      expect(reported, [uri]);

      // Still inside the same link: a host may rebuild on this callback, so
      // moving across it must stay silent.
      await gesture.moveTo(at(6));
      await tester.pumpAndSettle();
      expect(reported, [uri]);

      await gesture.moveTo(at(0));
      await tester.pumpAndSettle();
      expect(reported, [uri, null]);
    });

    testWidgets('onHyperlinkHover reports null when the pointer leaves', (
      tester,
    ) async {
      if (!hasNativeTerminal) {
        return;
      }

      final controller = _RecordingTerminalController();
      addTearDown(controller.dispose);

      final reported = <String?>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                SizedBox(
                  width: 600,
                  height: 200,
                  child: GhosttyTerminalView(
                    controller: controller,
                    autofocus: true,
                    showHeader: false,
                    onHyperlinkHover: reported.add,
                  ),
                ),
                const SizedBox(width: 600, height: 200),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      const uri = 'https://github.com/antgrid-ai/antgrid/pull/13';
      controller.appendDebugOutput(
        '\x1B]8;;$uri\x07antgrid-ai/antgrid#13\x1B]8;;\x07',
      );
      await tester.pumpAndSettle();

      final (:charWidth, :linePixels, :padding) = _measureTestMetrics();
      final gesture = await tester.createGesture(
        kind: ui.PointerDeviceKind.mouse,
      );
      await gesture.addPointer(location: Offset.zero);
      addTearDown(gesture.removePointer);
      await tester.pump();

      await gesture.moveTo(
        Offset(
          (padding + (5 * charWidth) + (charWidth ~/ 2)).toDouble(),
          (padding + (linePixels ~/ 2)).toDouble(),
        ),
      );
      await tester.pumpAndSettle();
      expect(reported, [uri]);

      // Out of the view entirely, into the sibling below it.
      await gesture.moveTo(const Offset(300, 300));
      await tester.pumpAndSettle();
      expect(reported, [uri, null]);
    });

    testWidgets('onHyperlinkHover clears when the controller is swapped', (
      tester,
    ) async {
      if (!hasNativeTerminal) {
        return;
      }

      final first = _RecordingTerminalController();
      addTearDown(first.dispose);
      final second = _RecordingTerminalController();
      addTearDown(second.dispose);

      final reported = <String?>[];
      Widget build(GhosttyTerminalController controller) => MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 600,
            height: 400,
            child: GhosttyTerminalView(
              controller: controller,
              autofocus: true,
              showHeader: false,
              onHyperlinkHover: reported.add,
            ),
          ),
        ),
      );

      await tester.pumpWidget(build(first));
      await tester.pumpAndSettle();

      const uri = 'https://github.com/antgrid-ai/antgrid/pull/13';
      first.appendDebugOutput(
        '\x1B]8;;$uri\x07antgrid-ai/antgrid#13\x1B]8;;\x07',
      );
      await tester.pumpAndSettle();

      final (:charWidth, :linePixels, :padding) = _measureTestMetrics();
      final gesture = await tester.createGesture(
        kind: ui.PointerDeviceKind.mouse,
      );
      await gesture.addPointer(location: Offset.zero);
      addTearDown(gesture.removePointer);
      await tester.pump();
      await gesture.moveTo(
        Offset(
          (padding + (5 * charWidth) + (charWidth ~/ 2)).toDouble(),
          (padding + (linePixels ~/ 2)).toDouble(),
        ),
      );
      await tester.pumpAndSettle();
      expect(reported, [uri]);

      // The pointer never moves: without the swap reporting for itself, the
      // host is left showing a link from a terminal that is gone.
      await tester.pumpWidget(build(second));
      await tester.pumpAndSettle();
      expect(reported, [uri, null]);
    });

    testWidgets('Shift+click under mouse reporting opens a bare URL too', (
      tester,
    ) async {
      if (!hasNativeTerminal) {
        return;
      }

      final controller = _RecordingTerminalController();
      addTearDown(controller.dispose);

      // What the bypass is still for now that explicit links open on their
      // own: reaching a match the program never marked up.
      final opened = await clickLinkUnderMouseReporting(
        tester,
        controller,
        holdShift: true,
        output: 'see https://example.com/docs for more',
        col: 6,
      );

      expect(opened, 'https://example.com/docs');
    });

    testWidgets('Shift+click under mouse reporting opens the link as well', (
      tester,
    ) async {
      if (!hasNativeTerminal) {
        return;
      }

      final controller = _RecordingTerminalController();
      addTearDown(controller.dispose);

      final opened = await clickLinkUnderMouseReporting(
        tester,
        controller,
        holdShift: true,
      );

      expect(opened, 'https://github.com/antgrid-ai/antgrid/pull/13');
      // Both halves suppressed, not just the press: a release the program was
      // never handed a press for leaves it tracking a button that is not down.
      final actions = controller.mouseEvents.map((event) => event.action);
      expect(
        actions,
        isNot(contains(GhosttyMouseAction.GHOSTTY_MOUSE_ACTION_PRESS)),
      );
      expect(
        actions,
        isNot(contains(GhosttyMouseAction.GHOSTTY_MOUSE_ACTION_RELEASE)),
      );
    });

    // Touch has no modifier to bypass with, so an explicit link has to be
    // reachable by tap alone -- but only an explicit one.
    Future<String?> tapUnderMouseReporting(
      WidgetTester tester,
      _RecordingTerminalController controller, {
      required String output,
      required int col,
    }) async {
      String? openedUri;
      controller.terminal.setMode(VtModes.normalMouse, true);
      controller.terminal.setMode(VtModes.sgrMouse, true);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 600,
              height: 400,
              child: GhosttyTerminalView(
                controller: controller,
                autofocus: true,
                showHeader: false,
                onOpenHyperlink: (uri) async {
                  openedUri = uri;
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      controller.appendDebugOutput(output);
      await tester.pumpAndSettle();

      final (:charWidth, :linePixels, :padding) = _measureTestMetrics();
      await tester.tapAt(
        Offset(
          (padding + (col * charWidth) + (charWidth ~/ 2)).toDouble(),
          (padding + (linePixels ~/ 2)).toDouble(),
        ),
      );
      await tester.pumpAndSettle();
      return openedUri;
    }

    testWidgets('a touch tap on an OSC 8 link opens it under mouse reporting', (
      tester,
    ) async {
      if (!hasNativeTerminal) {
        return;
      }

      final controller = _RecordingTerminalController();
      addTearDown(controller.dispose);

      const uri = 'https://github.com/antgrid-ai/antgrid/pull/13';
      final opened = await tapUnderMouseReporting(
        tester,
        controller,
        output: '\x1b]8;;$uriantgrid-ai/antgrid#13\x1b]8;;',
        col: 5,
      );

      expect(opened, uri);
      // The program must not also see the tap, or it reacts to a stray click
      // while the browser opens.
      expect(controller.mouseEvents, isEmpty);
    });

    testWidgets('a touch tap beside the link still drives the program', (
      tester,
    ) async {
      if (!hasNativeTerminal) {
        return;
      }

      final controller = _RecordingTerminalController();
      addTearDown(controller.dispose);

      const uri = 'https://github.com/antgrid-ai/antgrid/pull/13';
      final opened = await tapUnderMouseReporting(
        tester,
        controller,
        // Two leading spaces, so column 0 is outside the linked cells.
        output: '  \x1b]8;;$uriantgrid-ai/antgrid#13\x1b]8;;',
        col: 0,
      );

      expect(opened, isNull);
      expect(
        controller.mouseEvents.map((event) => event.action),
        contains(GhosttyMouseAction.GHOSTTY_MOUSE_ACTION_PRESS),
      );
    });

    testWidgets('a touch tap on a bare URL stays with the program', (
      tester,
    ) async {
      if (!hasNativeTerminal) {
        return;
      }

      final controller = _RecordingTerminalController();
      addTearDown(controller.dispose);

      // No OSC 8 -- only the bare-URL match over visible text, which is a guess
      // and must not take a click away from a program holding the mouse.
      final opened = await tapUnderMouseReporting(
        tester,
        controller,
        output: 'see https://example.com/docs for more',
        col: 10,
      );

      expect(opened, isNull);
      expect(
        controller.mouseEvents.map((event) => event.action),
        contains(GhosttyMouseAction.GHOSTTY_MOUSE_ACTION_PRESS),
      );
    });

    testWidgets(
      'renderState double click selects wrapped URLs across visible rows',
      (tester) async {
        if (!hasNativeTerminal) {
          return;
        }

        GhosttyTerminalSelectionContent<GhosttyTerminalSelection>?
        currentContent;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 120,
                height: 160,
                child: GhosttyTerminalView(
                  controller: controller,
                  autofocus: true,
                  showHeader: false,
                  renderer: GhosttyTerminalRendererMode.renderState,
                  onSelectionContentChanged: (content) =>
                      currentContent = content,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        controller.appendDebugOutput(
          '${'a' * (controller.cols - 1)} https://example.com/docs',
        );
        await tester.pumpAndSettle();

        const target = Offset(30, 43);
        await tester.tapAt(target);
        await tester.pump(const Duration(milliseconds: 40));
        await tester.tapAt(target);
        await tester.pumpAndSettle();

        expect(currentContent, isNotNull);
        expect(currentContent?.text, 'https://example.com/docs');
      },
    );

    testWidgets(
      'renderState triple click selects the full wrapped logical line',
      (tester) async {
        if (!hasNativeTerminal) {
          return;
        }

        GhosttyTerminalSelectionContent<GhosttyTerminalSelection>?
        currentContent;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 120,
                height: 160,
                child: GhosttyTerminalView(
                  controller: controller,
                  autofocus: true,
                  showHeader: false,
                  renderer: GhosttyTerminalRendererMode.renderState,
                  copyOptions: const GhosttyTerminalCopyOptions(
                    joinWrappedLines: true,
                  ),
                  onSelectionContentChanged: (content) =>
                      currentContent = content,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final wrappedLine = '${'a' * (controller.cols - 1)} target';
        controller.appendDebugOutput(wrappedLine);
        await tester.pumpAndSettle();

        const target = Offset(30, 43);
        await tester.tapAt(target);
        await tester.pump(const Duration(milliseconds: 40));
        await tester.tapAt(target);
        await tester.pump(const Duration(milliseconds: 40));
        await tester.tapAt(target);
        await tester.pumpAndSettle();

        expect(currentContent, isNotNull);
        expect(currentContent?.text, wrappedLine);
      },
    );

    testWidgets('triple click selects the whole line', (tester) async {
      if (!hasNativeTerminal) {
        return;
      }

      GhosttyTerminalSelection? currentSelection;
      controller.appendDebugOutput('hello world\r\nsecond line');

      await tester.pumpWidget(
        buildView(
          showHeader: false,
          autofocus: true,
          onSelectionChanged: (selection) => currentSelection = selection,
        ),
      );
      await tester.pumpAndSettle();

      const target = Offset(30, 24);
      await tester.tapAt(target);
      await tester.pump(const Duration(milliseconds: 40));
      await tester.tapAt(target);
      await tester.pump(const Duration(milliseconds: 40));
      await tester.tapAt(target);
      await tester.pumpAndSettle();

      expect(currentSelection, isNotNull);
      expect(
        controller.snapshot.textForSelection(currentSelection!),
        'hello world',
      );
    });

    testWidgets('double click drag expands selection by words', (tester) async {
      if (!hasNativeTerminal) {
        return;
      }

      GhosttyTerminalSelection? currentSelection;
      controller.appendDebugOutput('hello brave world');

      await tester.pumpWidget(
        buildView(
          showHeader: false,
          autofocus: true,
          onSelectionChanged: (selection) => currentSelection = selection,
        ),
      );
      await tester.pumpAndSettle();

      const start = Offset(30, 24);
      const end = Offset(110, 24);

      await tester.tapAt(start);
      await tester.pump(const Duration(milliseconds: 40));

      final gesture = await _startMouseGesture(tester, start);
      await tester.pump(const Duration(milliseconds: 40));
      await gesture.moveTo(end);
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();

      expect(currentSelection, isNotNull);
      expect(
        controller.snapshot.textForSelection(currentSelection!),
        'hello brave world',
      );
    });

    testWidgets(
      'double click drag keeps word granularity across multiple moves',
      (tester) async {
        if (!hasNativeTerminal) {
          return;
        }

        GhosttyTerminalSelection? currentSelection;
        controller.appendDebugOutput('hello brave new world');

        await tester.pumpWidget(
          buildView(
            showHeader: false,
            autofocus: true,
            onSelectionChanged: (selection) => currentSelection = selection,
          ),
        );
        await tester.pumpAndSettle();

        const start = Offset(30, 24);
        const middle = Offset(84, 24);
        const end = Offset(142, 24);

        await tester.tapAt(start);
        await tester.pump(const Duration(milliseconds: 40));

        final gesture = await _startMouseGesture(tester, start);
        await tester.pump(const Duration(milliseconds: 40));
        await gesture.moveTo(middle);
        await tester.pump();
        await gesture.moveTo(end);
        await tester.pump();
        await gesture.up();
        await tester.pumpAndSettle();

        expect(currentSelection, isNotNull);
        expect(
          controller.snapshot.textForSelection(currentSelection!),
          'hello brave new world',
        );
      },
    );

    testWidgets('triple click drag expands selection by lines', (tester) async {
      if (!hasNativeTerminal) {
        return;
      }

      GhosttyTerminalSelection? currentSelection;
      controller.appendDebugOutput('hello world\r\nsecond line\r\nthird line');

      await tester.pumpWidget(
        buildView(
          showHeader: false,
          autofocus: true,
          onSelectionChanged: (selection) => currentSelection = selection,
        ),
      );
      await tester.pumpAndSettle();

      const start = Offset(30, 24);
      const end = Offset(30, 44);

      await tester.tapAt(start);
      await tester.pump(const Duration(milliseconds: 40));
      await tester.tapAt(start);
      await tester.pump(const Duration(milliseconds: 40));

      final gesture = await _startMouseGesture(tester, start);
      await tester.pump(const Duration(milliseconds: 40));
      await gesture.moveTo(end);
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();

      expect(currentSelection, isNotNull);
      expect(
        controller.snapshot.textForSelection(currentSelection!),
        'hello world\nsecond line',
      );
    });

    testWidgets(
      'triple click drag keeps line granularity across multiple moves',
      (tester) async {
        if (!hasNativeTerminal) {
          return;
        }

        GhosttyTerminalSelection? currentSelection;
        controller.appendDebugOutput(
          'hello world\r\nsecond line\r\nthird line\r\nfourth line',
        );

        await tester.pumpWidget(
          buildView(
            showHeader: false,
            autofocus: true,
            onSelectionChanged: (selection) => currentSelection = selection,
          ),
        );
        await tester.pumpAndSettle();

        const start = Offset(30, 24);
        const middle = Offset(30, 44);
        const end = Offset(30, 64);

        await tester.tapAt(start);
        await tester.pump(const Duration(milliseconds: 40));
        await tester.tapAt(start);
        await tester.pump(const Duration(milliseconds: 40));

        final gesture = await _startMouseGesture(tester, start);
        await tester.pump(const Duration(milliseconds: 40));
        await gesture.moveTo(middle);
        await tester.pump();
        await gesture.moveTo(end);
        await tester.pump();
        await gesture.up();
        await tester.pumpAndSettle();

        expect(currentSelection, isNotNull);
        expect(
          controller.snapshot.textForSelection(currentSelection!),
          'hello world\nsecond line\nthird line',
        );
      },
    );

    testWidgets('shift click extends the existing selection', (tester) async {
      if (!hasNativeTerminal) {
        return;
      }

      GhosttyTerminalSelection? currentSelection;
      controller.appendDebugOutput('hello world');

      await tester.pumpWidget(
        buildView(
          showHeader: false,
          autofocus: true,
          onSelectionChanged: (selection) => currentSelection = selection,
        ),
      );
      await tester.pumpAndSettle();

      final gesture = await _startMouseGesture(tester, const Offset(30, 24));
      await tester.pump();
      await gesture.moveTo(const Offset(50, 24));
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();

      expect(currentSelection, isNotNull);
      expect(controller.snapshot.textForSelection(currentSelection!), 'hell');

      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pump();
      await tester.tapAt(const Offset(78, 24));
      await tester.pumpAndSettle();
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pump();

      expect(currentSelection, isNotNull);
      expect(
        controller.snapshot.textForSelection(currentSelection!),
        'hello world',
      );
    });
  });

  group('GhosttyTerminalSnapshot', () {
    test('word selection respects custom boundary policy', () {
      const snapshot = GhosttyTerminalSnapshot(
        lines: <GhosttyTerminalLine>[
          GhosttyTerminalLine(<GhosttyTerminalRun>[
            GhosttyTerminalRun(text: 'alpha-beta gamma', cells: 16),
          ]),
        ],
        cursor: GhosttyTerminalCursor(row: 0, col: 0),
      );

      final defaultSelection = snapshot.wordSelectionAt(
        const GhosttyTerminalCellPosition(row: 0, col: 5),
      );
      final strictSelection = snapshot.wordSelectionAt(
        const GhosttyTerminalCellPosition(row: 0, col: 5),
        policy: const GhosttyTerminalWordBoundaryPolicy(
          extraWordCharacters: '._/~:@%#?&=+',
        ),
      );

      expect(snapshot.textForSelection(defaultSelection!), 'alpha-beta');
      expect(snapshot.textForSelection(strictSelection!), '-');
    });

    test('line selection and copy options are exposed from the snapshot', () {
      const snapshot = GhosttyTerminalSnapshot(
        lines: <GhosttyTerminalLine>[
          GhosttyTerminalLine(<GhosttyTerminalRun>[
            GhosttyTerminalRun(text: 'hello  ', cells: 7),
          ]),
          GhosttyTerminalLine(<GhosttyTerminalRun>[
            GhosttyTerminalRun(text: 'second', cells: 6),
          ]),
        ],
        cursor: GhosttyTerminalCursor(row: 1, col: 6),
      );

      final selection = snapshot.lineSelectionBetweenRows(0, 1);
      expect(selection, isNotNull);
      expect(snapshot.textForSelection(selection!), 'hello\nsecond');
      expect(
        snapshot.textForSelection(
          selection,
          options: const GhosttyTerminalCopyOptions(trimTrailingSpaces: false),
        ),
        'hello  \nsecond',
      );
      expect(snapshot.selectAllSelection(), selection);
    });

    test('wrapped line copy options join soft-wrapped rows', () {
      const snapshot = GhosttyTerminalSnapshot(
        lines: <GhosttyTerminalLine>[
          GhosttyTerminalLine(<GhosttyTerminalRun>[
            GhosttyTerminalRun(text: 'hello', cells: 5),
          ], wrap: true),
          GhosttyTerminalLine(<GhosttyTerminalRun>[
            GhosttyTerminalRun(text: 'world', cells: 5),
          ], wrapContinuation: true),
          GhosttyTerminalLine(<GhosttyTerminalRun>[
            GhosttyTerminalRun(text: 'tail', cells: 4),
          ]),
        ],
      );

      final selection = snapshot.lineSelectionBetweenRows(0, 2);
      expect(selection, isNotNull);
      expect(snapshot.textForSelection(selection!), 'hello\nworld\ntail');
      expect(
        snapshot.textForSelection(
          selection,
          options: const GhosttyTerminalCopyOptions(joinWrappedLines: true),
        ),
        'helloworld\ntail',
      );
      expect(
        snapshot.textForSelection(
          selection,
          options: const GhosttyTerminalCopyOptions(
            joinWrappedLines: true,
            wrappedLineJoiner: ' ',
          ),
        ),
        'hello world\ntail',
      );
    });

    test(
      'trailing blank cells do not resolve as the last word or hyperlink',
      () {
        const snapshot = GhosttyTerminalSnapshot(
          lines: <GhosttyTerminalLine>[
            GhosttyTerminalLine(<GhosttyTerminalRun>[
              GhosttyTerminalRun(text: 'see https://example.com', cells: 23),
            ]),
          ],
        );

        const trailingBlank = GhosttyTerminalCellPosition(row: 0, col: 30);
        expect(snapshot.hyperlinkAt(trailingBlank), isNull);
        expect(snapshot.wordSelectionAt(trailingBlank), isNull);
      },
    );

    test('wide-tail columns do not break snapshot word selection', () {
      const snapshot = GhosttyTerminalSnapshot(
        lines: <GhosttyTerminalLine>[
          GhosttyTerminalLine(<GhosttyTerminalRun>[
            GhosttyTerminalRun(text: '界', cells: 2),
            GhosttyTerminalRun(text: ' next', cells: 5),
          ]),
        ],
      );

      final selection = snapshot.wordSelectionAt(
        const GhosttyTerminalCellPosition(row: 0, col: 1),
      );

      expect(selection, isNotNull);
      expect(snapshot.textForSelection(selection!), '界');
    });

    testWidgets('renderState selection content joins wrapped visible rows', (
      tester,
    ) async {
      if (!hasNativeTerminal) {
        return;
      }

      final controller = GhosttyTerminalController();
      addTearDown(controller.dispose);
      GhosttyTerminalSelectionContent<GhosttyTerminalSelection>? currentContent;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 120,
              height: 160,
              child: GhosttyTerminalView(
                controller: controller,
                autofocus: true,
                showHeader: false,
                renderer: GhosttyTerminalRendererMode.renderState,
                copyOptions: const GhosttyTerminalCopyOptions(
                  joinWrappedLines: true,
                ),
                onSelectionContentChanged: (content) =>
                    currentContent = content,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      controller.appendDebugOutput('abcdefghijklmnopqrstuvwxyz');
      await tester.pumpAndSettle();

      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyA);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyA);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();

      expect(currentContent, isNotNull);
      expect(currentContent?.text, 'abcdefghijklmnopqrstuvwxyz');
    });
  });

  group('GhosttyTerminalView keyboard handling', () {
    late GhosttyTerminalController controller;

    setUp(() {
      controller = GhosttyTerminalController();
    });

    tearDown(() {
      controller.dispose();
    });

    testWidgets('ignores key events when process not running', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 600,
              height: 400,
              child: GhosttyTerminalView(
                controller: controller,
                autofocus: true,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
      await tester.pump();

      expect(find.byType(GhosttyTerminalView), findsOneWidget);
    });

    testWidgets('key up events are ignored', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 600,
              height: 400,
              child: GhosttyTerminalView(
                controller: controller,
                autofocus: true,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyA);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyA);
      await tester.pump();

      expect(find.byType(GhosttyTerminalView), findsOneWidget);
    });

    testWidgets('backspace is sent without printable text payload', (
      tester,
    ) async {
      final controller = _RecordingTerminalController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 600,
              height: 400,
              child: GhosttyTerminalView(
                controller: controller,
                autofocus: true,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.sendKeyDownEvent(LogicalKeyboardKey.backspace);
      await tester.pump();

      expect(controller.lastKey, GhosttyKey.GHOSTTY_KEY_BACKSPACE);
      expect(controller.lastAction, GhosttyKeyAction.GHOSTTY_KEY_ACTION_PRESS);
      expect(controller.lastUtf8Text, isEmpty);
      expect(controller.lastUnshiftedCodepoint, 0);
    });

    testWidgets(
      'pointer interaction does not forward mouse events by default',
      (tester) async {
        final controller = _RecordingTerminalController();
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 600,
                height: 400,
                child: GhosttyTerminalView(
                  controller: controller,
                  autofocus: true,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final gesture = await tester.startGesture(const Offset(100, 100));
        await tester.pump();
        await gesture.moveTo(const Offset(140, 120));
        await tester.pump();
        await gesture.up();
        await tester.pump(const Duration(milliseconds: 300));

        expect(controller.mouseEvents, isEmpty);
      },
    );

    testWidgets('touch drag scrolls transcript without selecting text', (
      tester,
    ) async {
      if (!hasNativeTerminal) {
        return;
      }

      final scrollController = ScrollController();
      addTearDown(scrollController.dispose);
      GhosttyTerminalSelection? currentSelection;
      controller.appendDebugOutput(
        List<String>.generate(160, (index) => 'Line $index').join('\r\n'),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 600,
              height: 400,
              child: GhosttyTerminalView(
                controller: controller,
                showHeader: false,
                scrollController: scrollController,
                onSelectionChanged: (selection) => currentSelection = selection,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Finger moves DOWN to reveal earlier output (natural scrolling: drag the
      // content down to scroll up into history). Delivered as several frames
      // because a real swipe is many move events, not one jump.
      final gesture = await tester.createGesture(
        kind: ui.PointerDeviceKind.touch,
      );
      await gesture.down(const Offset(300, 80));
      await tester.pump();
      for (var i = 0; i < 8; i++) {
        await gesture.moveBy(const Offset(0, 30));
        await tester.pump();
      }
      await gesture.up();
      await tester.pumpAndSettle();

      expect(scrollController.offset, greaterThan(0));
      expect(currentSelection, isNull);
    });

    testWidgets('touch long press starts terminal selection', (tester) async {
      if (!hasNativeTerminal) {
        return;
      }

      GhosttyTerminalSelectionContent<GhosttyTerminalSelection>? currentContent;
      controller.appendDebugOutput('hello world\r\nsecond line');

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 600,
              height: 400,
              child: GhosttyTerminalView(
                controller: controller,
                showHeader: false,
                onSelectionContentChanged: (content) =>
                    currentContent = content,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.longPressAt(const Offset(30, 24));
      await tester.pumpAndSettle();

      expect(currentContent?.text, startsWith('hello world'));
    });

    testWidgets('touch selection shows an adaptive context menu', (
      tester,
    ) async {
      if (!hasNativeTerminal) {
        return;
      }

      String? copiedText;
      controller.appendDebugOutput('hello world\r\nsecond line');

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 600,
              height: 400,
              child: GhosttyTerminalView(
                controller: controller,
                showHeader: false,
                onCopySelection: (text) async {
                  copiedText = text;
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.longPressAt(const Offset(30, 24));
      await tester.pumpAndSettle();

      expect(find.byType(AdaptiveTextSelectionToolbar), findsOneWidget);
      expect(find.text('Copy'), findsOneWidget);

      await tester.tap(find.text('Copy'));
      await tester.pumpAndSettle();

      expect(copiedText, 'hello world');
      expect(find.byType(AdaptiveTextSelectionToolbar), findsNothing);
    });

    testWidgets('touch selection context menu supports custom actions', (
      tester,
    ) async {
      if (!hasNativeTerminal) {
        return;
      }

      String? actionText;
      GhosttyTerminalSelection? actionSelection;
      controller.appendDebugOutput('hello world\r\nsecond line');

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 600,
              height: 400,
              child: GhosttyTerminalView(
                controller: controller,
                showHeader: false,
                selectionContextMenuButtonItemsBuilder: (details) {
                  return <ContextMenuButtonItem>[
                    ...details.defaultButtonItems,
                    ContextMenuButtonItem(
                      label: 'Explain',
                      onPressed: () {
                        actionText = details.selectedText;
                        actionSelection = details.selection;
                        details.hideToolbar();
                      },
                    ),
                  ];
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.longPressAt(const Offset(30, 24));
      await tester.pumpAndSettle();

      expect(find.text('Copy'), findsOneWidget);
      expect(find.text('Select all'), findsOneWidget);
      expect(find.text('Explain'), findsOneWidget);

      await tester.tap(find.text('Explain'));
      await tester.pumpAndSettle();

      expect(actionText, 'hello world');
      expect(actionSelection, isNotNull);
      expect(find.byType(AdaptiveTextSelectionToolbar), findsNothing);
    });

    testWidgets('controller swap clears touch selection state', (tester) async {
      if (!hasNativeTerminal) {
        return;
      }

      final controller2 = GhosttyTerminalController();
      addTearDown(controller2.dispose);
      final selectionChanges = <GhosttyTerminalSelection?>[];

      controller.appendDebugOutput('hello world\r\nsecond line');
      controller2.appendDebugOutput('replacement controller');

      Widget buildControllerView(GhosttyTerminalController terminalController) {
        return MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 600,
              height: 400,
              child: GhosttyTerminalView(
                controller: terminalController,
                showHeader: false,
                onSelectionChanged: selectionChanges.add,
              ),
            ),
          ),
        );
      }

      await tester.pumpWidget(buildControllerView(controller));
      await tester.pumpAndSettle();

      await tester.longPressAt(const Offset(30, 24));
      await tester.pumpAndSettle();

      expect(selectionChanges, isNotEmpty);
      expect(selectionChanges.last, isNotNull);
      expect(find.byType(AdaptiveTextSelectionToolbar), findsOneWidget);

      await tester.pumpWidget(buildControllerView(controller2));
      await tester.pumpAndSettle();

      expect(selectionChanges.last, isNull);
      expect(find.byType(AdaptiveTextSelectionToolbar), findsNothing);
    });

    testWidgets('touch selection handles can extend the highlight', (
      tester,
    ) async {
      if (!hasNativeTerminal) {
        return;
      }

      GhosttyTerminalSelectionContent<GhosttyTerminalSelection>? currentContent;
      controller.appendDebugOutput('alpha beta\r\nsecond line\r\nthird line');

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 600,
              height: 400,
              child: GhosttyTerminalView(
                controller: controller,
                showHeader: false,
                onSelectionContentChanged: (content) {
                  currentContent = content;
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.longPressAt(const Offset(30, 44));
      await tester.pumpAndSettle();

      expect(currentContent?.text, 'second line');
      final endHandle = find.byKey(
        const ValueKey<String>('ghostty-terminal-selection-end-handle'),
      );
      expect(endHandle, findsOneWidget);

      final gesture = await tester.createGesture(
        kind: ui.PointerDeviceKind.touch,
      );
      await gesture.down(tester.getCenter(endHandle));
      await tester.pump();
      await gesture.moveTo(const Offset(112, 80));
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();

      expect(currentContent?.text, contains('second line'));
      expect(currentContent?.text, contains('third'));
      expect(
        find.byKey(
          const ValueKey<String>('ghostty-terminal-selection-start-handle'),
        ),
        findsOneWidget,
      );
      expect(endHandle, findsOneWidget);
    });

    testWidgets('touch selection handles auto-pan near the viewport edge', (
      tester,
    ) async {
      if (!hasNativeTerminal) {
        return;
      }

      GhosttyTerminalSelectionContent<GhosttyTerminalSelection>? currentContent;
      controller.appendDebugOutput(
        List<String>.generate(180, (index) => 'Line $index').join('\r\n'),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 600,
              height: 400,
              child: GhosttyTerminalView(
                controller: controller,
                showHeader: false,
                onSelectionContentChanged: (content) {
                  currentContent = content;
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.longPressAt(const Offset(30, 382));
      await tester.pumpAndSettle();

      expect(currentContent?.text, 'Line 179');
      final startHandle = find.byKey(
        const ValueKey<String>('ghostty-terminal-selection-start-handle'),
      );
      expect(startHandle, findsOneWidget);

      final gesture = await tester.createGesture(
        kind: ui.PointerDeviceKind.touch,
      );
      await gesture.down(tester.getCenter(startHandle));
      await tester.pump();
      await gesture.moveTo(const Offset(40, 14));
      await tester.pump();
      final textBeforeAutoPan = currentContent?.text;

      await tester.pump(const Duration(milliseconds: 300));

      final beforeLines = textBeforeAutoPan?.split('\n') ?? const <String>[];
      final afterLines = currentContent?.text.split('\n') ?? const <String>[];
      expect(currentContent?.text, isNot(textBeforeAutoPan));
      expect(currentContent?.text, contains('Line 179'));
      expect(afterLines.length, greaterThan(beforeLines.length));

      await gesture.up();
      await tester.pumpAndSettle();
    });

    testWidgets(
      'touch long press at live bottom does not expand to the viewport',
      (tester) async {
        if (!hasNativeTerminal) {
          return;
        }

        final scrollController = ScrollController();
        addTearDown(scrollController.dispose);
        var selectionChanges = 0;
        GhosttyTerminalSelectionContent<GhosttyTerminalSelection>?
        currentContent;

        controller.appendDebugOutput(
          List<String>.generate(160, (index) => 'Line $index').join('\r\n'),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 600,
                height: 400,
                child: GhosttyTerminalView(
                  controller: controller,
                  showHeader: false,
                  scrollController: scrollController,
                  onSelectionChanged: (_) {
                    selectionChanges++;
                  },
                  onSelectionContentChanged: (content) {
                    currentContent = content;
                  },
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(scrollController.offset, 0);

        final gesture = await tester.createGesture(
          kind: ui.PointerDeviceKind.touch,
        );
        await gesture.down(const Offset(30, 382));
        await tester.pump(const Duration(milliseconds: 650));

        expect(currentContent?.text, 'Line 159');
        final changesAfterLongPress = selectionChanges;

        await tester.pump(const Duration(milliseconds: 300));

        expect(scrollController.offset, 0);
        expect(currentContent?.text, 'Line 159');
        expect(selectionChanges, changesAfterLongPress);

        await gesture.up();
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'touch input in auto mode does not forward terminal mouse events',
      (tester) async {
        if (!hasNativeTerminal) {
          return;
        }

        final controller = _RecordingTerminalController();
        addTearDown(controller.dispose);
        controller.terminal.setMode(VtModes.normalMouse, true);
        controller.terminal.setMode(VtModes.sgrMouse, true);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 600,
                height: 400,
                child: GhosttyTerminalView(
                  controller: controller,
                  autofocus: true,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final gesture = await tester.createGesture(
          kind: ui.PointerDeviceKind.touch,
        );
        await gesture.down(const Offset(100, 100));
        await tester.pump();
        await gesture.moveTo(const Offset(140, 120));
        await tester.pump();
        await gesture.up();
        await tester.pump(const Duration(milliseconds: 300));

        expect(controller.mouseEvents, isEmpty);
      },
    );

    testWidgets(
      'pointer interaction forwards Ghostty mouse events when reporting is enabled',
      (tester) async {
        if (!hasNativeTerminal) {
          return;
        }

        final controller = _RecordingTerminalController();
        addTearDown(controller.dispose);
        controller.appendDebugOutput('hello world');
        controller.terminal.setMode(VtModes.normalMouse, true);
        controller.terminal.setMode(VtModes.sgrMouse, true);

        GhosttyTerminalSelection? currentSelection;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 600,
                height: 400,
                child: GhosttyTerminalView(
                  controller: controller,
                  autofocus: true,
                  onSelectionChanged: (selection) {
                    currentSelection = selection;
                  },
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final gesture = await _startMouseGesture(
          tester,
          const Offset(100, 100),
        );
        await tester.pump();
        await gesture.moveTo(const Offset(140, 120));
        await tester.pump();
        await gesture.up();
        await tester.pump(const Duration(milliseconds: 300));

        expect(controller.mouseEvents, isNotEmpty);
        expect(
          controller.mouseEvents.map((event) => event.action),
          contains(GhosttyMouseAction.GHOSTTY_MOUSE_ACTION_PRESS),
        );
        expect(
          controller.mouseEvents.map((event) => event.action),
          contains(GhosttyMouseAction.GHOSTTY_MOUSE_ACTION_MOTION),
        );
        expect(
          controller.mouseEvents.map((event) => event.action),
          contains(GhosttyMouseAction.GHOSTTY_MOUSE_ACTION_RELEASE),
        );
        expect(controller.mouseEvents.first.size.screenWidth, greaterThan(0));
        expect(
          controller.mouseEvents.first.button,
          GhosttyMouseButton.GHOSTTY_MOUSE_BUTTON_LEFT,
        );
        expect(currentSelection, isNull);
      },
    );

    testWidgets('release names the button that was pressed, not "none"', (
      tester,
    ) async {
      if (!hasNativeTerminal) {
        return;
      }

      final controller = _RecordingTerminalController();
      addTearDown(controller.dispose);
      controller.terminal.setMode(VtModes.normalMouse, true);
      controller.terminal.setMode(VtModes.sgrMouse, true);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 600,
              height: 400,
              child: GhosttyTerminalView(
                controller: controller,
                autofocus: true,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final gesture = await tester.createGesture(
        kind: ui.PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      await gesture.down(const Offset(100, 100));
      await tester.pump();
      await gesture.up();
      await tester.pump(const Duration(milliseconds: 300));

      final buttons = controller.mouseEvents
          .where(
            (event) =>
                event.action == GhosttyMouseAction.GHOSTTY_MOUSE_ACTION_PRESS ||
                event.action == GhosttyMouseAction.GHOSTTY_MOUSE_ACTION_RELEASE,
          )
          .map((event) => event.button)
          .toList();

      expect(buttons, <GhosttyMouseButton?>[
        GhosttyMouseButton.GHOSTTY_MOUSE_BUTTON_RIGHT,
        GhosttyMouseButton.GHOSTTY_MOUSE_BUTTON_RIGHT,
      ]);
    });

    testWidgets('SGR release encodes the pressed button, not button 3', (
      tester,
    ) async {
      if (!hasNativeTerminal) {
        return;
      }

      final controller = GhosttyTerminalController();
      addTearDown(controller.dispose);
      final written = <int>[];
      controller.attachExternalTransport(
        writeBytes: (bytes) {
          written.addAll(bytes);
          return true;
        },
      );
      controller.terminal.setMode(VtModes.normalMouse, true);
      controller.terminal.setMode(VtModes.sgrMouse, true);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 600,
              height: 400,
              child: GhosttyTerminalView(
                controller: controller,
                autofocus: true,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final gesture = await _startMouseGesture(tester, const Offset(100, 100));
      await tester.pump();
      await gesture.up();
      await tester.pump(const Duration(milliseconds: 300));

      final encoded = String.fromCharCodes(written);
      final press = RegExp(r'\x1b\[<(\d+);(\d+);(\d+)M').firstMatch(encoded);
      final release = RegExp(r'\x1b\[<(\d+);(\d+);(\d+)m').firstMatch(encoded);
      expect(press, isNotNull, reason: 'no SGR press in $written');
      expect(release, isNotNull, reason: 'no SGR release in $written');
      // Button 3 is SGR's "something was released, no idea what" — a TUI
      // matching a click on button 0 never sees the press complete.
      expect(release!.group(1), '0');
      expect(release.group(2), press!.group(2));
      expect(release.group(3), press.group(3));
    });

    testWidgets(
      'scroll wheel forwards Ghostty mouse buttons four and five when reporting is enabled',
      (tester) async {
        if (!hasNativeTerminal) {
          return;
        }

        final controller = _RecordingTerminalController();
        addTearDown(controller.dispose);
        controller.terminal.setMode(VtModes.normalMouse, true);
        controller.terminal.setMode(VtModes.sgrMouse, true);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 600,
                height: 400,
                child: GhosttyTerminalView(
                  controller: controller,
                  autofocus: true,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final pointer = TestPointer(1, ui.PointerDeviceKind.mouse);
        await tester.sendEventToBinding(pointer.hover(const Offset(120, 120)));
        await tester.pump();

        await tester.sendEventToBinding(pointer.scroll(const Offset(0, -32)));
        await tester.pump();

        await tester.sendEventToBinding(pointer.scroll(const Offset(0, 32)));
        await tester.pump();

        final pressEvents = controller.mouseEvents
            .where(
              (event) =>
                  event.action == GhosttyMouseAction.GHOSTTY_MOUSE_ACTION_PRESS,
            )
            .toList(growable: false);
        final releaseEvents = controller.mouseEvents
            .where(
              (event) =>
                  event.action ==
                  GhosttyMouseAction.GHOSTTY_MOUSE_ACTION_RELEASE,
            )
            .toList(growable: false);

        expect(pressEvents, hasLength(2));
        expect(releaseEvents, hasLength(2));
        expect(pressEvents.map((event) => event.button), <GhosttyMouseButton?>[
          GhosttyMouseButton.GHOSTTY_MOUSE_BUTTON_FOUR,
          GhosttyMouseButton.GHOSTTY_MOUSE_BUTTON_FIVE,
        ]);
        expect(
          releaseEvents.map((event) => event.button),
          <GhosttyMouseButton?>[
            GhosttyMouseButton.GHOSTTY_MOUSE_BUTTON_FOUR,
            GhosttyMouseButton.GHOSTTY_MOUSE_BUTTON_FIVE,
          ],
        );
      },
    );

    testWidgets(
      'selectionFirst policy keeps selection active even when terminal mouse reporting is enabled',
      (tester) async {
        if (!hasNativeTerminal) {
          return;
        }

        final controller = _RecordingTerminalController();
        addTearDown(controller.dispose);
        controller.appendDebugOutput('hello world');
        controller.terminal.setMode(VtModes.normalMouse, true);
        controller.terminal.setMode(VtModes.sgrMouse, true);

        GhosttyTerminalSelection? currentSelection;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 600,
                height: 400,
                child: GhosttyTerminalView(
                  controller: controller,
                  autofocus: true,
                  interactionPolicy:
                      GhosttyTerminalInteractionPolicy.selectionFirst,
                  onSelectionChanged: (selection) {
                    currentSelection = selection;
                  },
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final gesture = await _startMouseGesture(
          tester,
          const Offset(100, 100),
        );
        await tester.pump();
        await gesture.moveTo(const Offset(180, 100));
        await tester.pump();
        await gesture.up();
        await tester.pump(const Duration(milliseconds: 300));

        expect(controller.mouseEvents, isEmpty);
        expect(currentSelection, isNotNull);
      },
    );

    testWidgets(
      'touch tap forwards a left click (press + release) to the TUI',
      (tester) async {
        final controller = _RecordingTerminalController();
        addTearDown(controller.dispose);

        GhosttyTerminalSelection? currentSelection;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 600,
                height: 400,
                child: GhosttyTerminalView(
                  controller: controller,
                  autofocus: true,
                  interactionPolicy:
                      GhosttyTerminalInteractionPolicy.terminalMouseFirst,
                  onSelectionChanged: (selection) {
                    currentSelection = selection;
                  },
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // A tap = down + up with no movement. The PRESS is deferred to pointer
        // up so a swipe can scroll instead — a completed tap emits a click.
        final gesture = await tester.createGesture(
          kind: ui.PointerDeviceKind.touch,
        );
        await gesture.down(const Offset(100, 100));
        await tester.pump();
        await gesture.up();
        await tester.pump(const Duration(milliseconds: 300));

        expect(
          controller.mouseEvents.map((event) => event.action),
          containsAllInOrder(<GhosttyMouseAction>[
            GhosttyMouseAction.GHOSTTY_MOUSE_ACTION_PRESS,
            GhosttyMouseAction.GHOSTTY_MOUSE_ACTION_RELEASE,
          ]),
        );
        expect(
          controller.mouseEvents.first.button,
          GhosttyMouseButton.GHOSTTY_MOUSE_BUTTON_LEFT,
        );
        expect(currentSelection, isNull);
      },
    );

    testWidgets(
      'touch swipe forwards scroll-wheel events (not a click-drag) to the TUI',
      (tester) async {
        final controller = _RecordingTerminalController();
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 600,
                height: 400,
                child: GhosttyTerminalView(
                  controller: controller,
                  autofocus: true,
                  interactionPolicy:
                      GhosttyTerminalInteractionPolicy.terminalMouseFirst,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Swipe down by more than one line: expect wheel-up (button 4), the
        // history-scroll direction, and NO left-button drag. Delivered as
        // several frames (a real swipe is many move events, not one jump): wheel
        // forwarding waits for the in-arena vertical claimer to win, which
        // resolves after the first past-slop move — the out-of-arena Listener
        // sees that move before the claimer does within the same event.
        final gesture = await tester.createGesture(
          kind: ui.PointerDeviceKind.touch,
        );
        await gesture.down(const Offset(100, 100));
        await tester.pump();
        for (var i = 0; i < 8; i++) {
          await gesture.moveBy(const Offset(0, 10));
          await tester.pump();
        }
        await gesture.up();
        await tester.pump(const Duration(milliseconds: 300));

        expect(controller.mouseEvents, isNotEmpty);
        final buttons = controller.mouseEvents
            .map((event) => event.button)
            .toSet();
        expect(buttons, contains(GhosttyMouseButton.GHOSTTY_MOUSE_BUTTON_FOUR));
        expect(
          buttons,
          isNot(contains(GhosttyMouseButton.GHOSTTY_MOUSE_BUTTON_LEFT)),
        );
      },
    );

    testWidgets(
      'touch cancel forwards nothing (deferred press was never sent)',
      (tester) async {
        final controller = _RecordingTerminalController();
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 600,
                height: 400,
                child: GhosttyTerminalView(
                  controller: controller,
                  autofocus: true,
                  interactionPolicy:
                      GhosttyTerminalInteractionPolicy.terminalMouseFirst,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final gesture = await tester.createGesture(
          kind: ui.PointerDeviceKind.touch,
        );
        await gesture.down(const Offset(100, 100));
        await tester.pump();
        await gesture.cancel();
        await tester.pump(const Duration(milliseconds: 300));

        // No press fired on down, so a cancel has nothing to release — a
        // never-completed tap must not leave a stuck button in the TUI.
        expect(controller.mouseEvents, isEmpty);
      },
    );

    testWidgets('shifted underscore and plus are written as printable text', (
      tester,
    ) async {
      if (!hasNativeTerminal) {
        return;
      }

      final controller = _InteractiveEchoTerminalController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 600,
              height: 400,
              child: GhosttyTerminalView(
                controller: controller,
                autofocus: true,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(
        LogicalKeyboardKey.minus,
        physicalKey: PhysicalKeyboardKey.minus,
      );
      await tester.sendKeyEvent(
        LogicalKeyboardKey.equal,
        physicalKey: PhysicalKeyboardKey.equal,
      );
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pump();

      expect(controller.snapshot.lines.single.text, 'abc_+');
      expect(
        controller.snapshot.cursor,
        const GhosttyTerminalCursor(row: 0, col: 5),
      );
    });

    testWidgets(
      'backspace in the terminal area erases and the next key overwrites it',
      (tester) async {
        if (!hasNativeTerminal) {
          return;
        }

        final controller = _InteractiveEchoTerminalController();
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 600,
                height: 400,
                child: GhosttyTerminalView(
                  controller: controller,
                  autofocus: true,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.sendKeyDownEvent(LogicalKeyboardKey.backspace);
        await tester.pump();

        expect(
          controller.snapshot.cursor,
          const GhosttyTerminalCursor(row: 0, col: 2),
        );
        expect(controller.snapshot.lines.single.text, 'ab ');

        await tester.sendKeyEvent(LogicalKeyboardKey.keyD);
        await tester.pump();

        expect(
          controller.snapshot.cursor,
          const GhosttyTerminalCursor(row: 0, col: 3),
        );
        expect(controller.snapshot.lines.single.text, 'abd');
      },
    );
  });

  group('GhosttyTerminalController', () {
    late GhosttyTerminalController controller;

    setUp(() {
      controller = GhosttyTerminalController();
    });

    tearDown(() {
      controller.dispose();
    });

    test('initial state', () {
      expect(controller.title, 'Terminal');
      expect(controller.isRunning, isFalse);
      expect(controller.lines, ['']);
      expect(controller.lineCount, 1);
      expect(controller.revision, 0);
      expect(controller.cols, 80);
      expect(controller.rows, 24);
    });

    test('appendDebugOutput increments revision and creates VT state', () {
      if (!hasNativeTerminal) {
        return;
      }

      expect(controller.revision, 0);
      controller.appendDebugOutput('hello');
      expect(controller.revision, 1);
      expect(controller.terminal.cols, 80);
      expect(controller.terminal.rows, 24);
    });

    test('line feed preserves the current column in VT mode', () {
      if (!hasNativeTerminal) {
        return;
      }

      controller.appendDebugOutput('a\nb\nc');

      expect(controller.lines, ['a', ' b', '  c']);
      expect(controller.plainText, 'a\n b\n  c');
    });

    test('carriage return overwrites the current line', () {
      if (!hasNativeTerminal) {
        return;
      }

      controller.appendDebugOutput('hello\rworld');

      expect(controller.lines, ['world']);
    });

    test('backspace moves the cursor left without truncating the tail', () {
      if (!hasNativeTerminal) {
        return;
      }

      controller.appendDebugOutput('abc\b\bd');

      expect(controller.lines, ['adc']);
    });

    test('shell erase echo clears the cell and leaves the cursor there', () {
      if (!hasNativeTerminal) {
        return;
      }

      controller.appendDebugOutput('abc\b \b');

      expect(controller.lines, ['ab']);
      expect(
        controller.snapshot.cursor,
        const GhosttyTerminalCursor(row: 0, col: 2),
      );
    });

    test('clear resets lines', () {
      if (!hasNativeTerminal) {
        return;
      }

      controller.appendDebugOutput('some\r\ntext');
      expect(controller.lineCount, 2);

      controller.clear();
      expect(controller.lines, ['']);
      expect(controller.lineCount, 1);
    });

    test('resize updates the live terminal grid', () {
      if (!hasNativeTerminal) {
        return;
      }

      controller.resize(cols: 132, rows: 40);

      expect(controller.cols, 132);
      expect(controller.rows, 40);
      expect(controller.terminal.cols, 132);
      expect(controller.terminal.rows, 40);
    });

    test('OSC title commands are parsed', () {
      if (!hasNativeTerminal) {
        return;
      }

      controller.appendDebugOutput('\x1b]0;My Title\x07');
      expect(controller.title, 'My Title');

      controller.appendDebugOutput('\x1b]2;Another Title\x07');
      expect(controller.title, 'Another Title');

      controller.appendDebugOutput('\x1b]0;ST Title\x1b\\');
      expect(controller.title, 'ST Title');
    });

    test('plain formatting strips CSI while VT formatting preserves it', () {
      if (!hasNativeTerminal) {
        return;
      }

      controller.appendDebugOutput('\x1b[31;1mred bold\x1b[0m normal');

      expect(controller.lines.single, 'red bold normal');
      final vtOutput = controller.formatTerminal(
        emit: GhosttyFormatterFormat.GHOSTTY_FORMATTER_FORMAT_VT,
        trim: false,
      );
      expect(vtOutput, contains('red bold'));
      expect(vtOutput, contains('\x1b['));
    });

    test('styled snapshot keeps ANSI colors, emphasis, and cursor info', () {
      if (!hasNativeTerminal) {
        return;
      }

      controller.appendDebugOutput(
        '\x1b[31;1mred\x1b[0m normal\r\nplain \x1b[4;34mblue\x1b[0m',
      );

      final snapshot = controller.snapshot;
      expect(snapshot.cursor, isNotNull);
      expect(snapshot.lines, hasLength(2));

      final firstLine = snapshot.lines[0].runs;
      expect(firstLine[0].text, 'red');
      expect(firstLine[0].style.bold, isTrue);
      expect(
        firstLine[0].style.foreground,
        const GhosttyTerminalColor.palette(1),
      );
      expect(firstLine[1].text, ' normal');

      final secondLine = snapshot.lines[1].runs;
      expect(secondLine[0].text, 'plain ');
      expect(secondLine[1].text, 'blue');
      expect(secondLine[1].style.underline, isNotNull);
      expect(
        secondLine[1].style.foreground,
        const GhosttyTerminalColor.palette(4),
      );
    });

    test('snapshot selection extracts multi-line text ranges', () {
      if (!hasNativeTerminal) {
        return;
      }

      controller.appendDebugOutput('alpha\r\nbravo\r\ncharlie');

      final text = controller.snapshot.textForSelection(
        const GhosttyTerminalSelection(
          base: GhosttyTerminalCellPosition(row: 0, col: 2),
          extent: GhosttyTerminalCellPosition(row: 1, col: 2),
        ),
      );

      expect(text, 'pha\nbra');
    });

    test(
      'snapshot hyperlink lookup and word selection detect visible URLs',
      () {
        if (!hasNativeTerminal) {
          return;
        }

        controller.appendDebugOutput('see https://example.com/docs now');

        final snapshot = controller.snapshot;
        expect(
          snapshot.hyperlinkAt(
            const GhosttyTerminalCellPosition(row: 0, col: 8),
          ),
          'https://example.com/docs',
        );

        final selection = snapshot.wordSelectionAt(
          const GhosttyTerminalCellPosition(row: 0, col: 12),
        );
        expect(selection, isNotNull);
        expect(
          snapshot.textForSelection(selection!),
          'https://example.com/docs',
        );
      },
    );

    test('maxLines truncates old lines from formatted snapshots', () {
      if (!hasNativeTerminal) {
        return;
      }

      final small = GhosttyTerminalController(maxLines: 5);
      addTearDown(small.dispose);

      small.appendDebugOutput('1\r\n2\r\n3\r\n4\r\n5\r\n6\r\n7\r\n8');
      expect(small.lineCount, 5);
      expect(small.lines.first, '4');
      expect(small.lines.last, '8');
    });

    test('notifyListeners called on appendDebugOutput and clear', () {
      if (!hasNativeTerminal) {
        return;
      }

      var notifications = 0;
      controller.addListener(() => notifications++);

      controller.appendDebugOutput('test');
      controller.clear();

      expect(notifications, 2);
    });

    test('write, writeBytes, and sendKey return false when not running', () {
      expect(controller.write('hello'), isFalse);
      expect(controller.writeBytes([0x68, 0x69]), isFalse);
      expect(controller.sendKey(key: GhosttyKey.GHOSTTY_KEY_ENTER), isFalse);
    });

    test(
      'carriage return plus line feed starts the next line at column zero',
      () {
        if (!hasNativeTerminal) {
          return;
        }

        controller.appendDebugOutput('hello\r\nworld');

        expect(controller.lines, ['hello', 'world']);
      },
    );

    test('interactive shell backspace rewrites the prompt line', () async {
      if (!hasNativeTerminal) {
        return;
      }

      if (!(Platform.isLinux || Platform.isMacOS)) {
        return;
      }

      final shellController = GhosttyTerminalController(
        defaultShell: '/bin/bash',
      );
      addTearDown(shellController.dispose);

      await shellController.start(
        shell: '/bin/bash',
        arguments: const <String>['--noprofile', '--norc', '-i'],
      );
      await Future<void>.delayed(const Duration(milliseconds: 300));

      expect(shellController.write("PS1='> '\n"), isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 300));

      expect(shellController.write('abc'), isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 120));

      expect(
        shellController.sendKey(key: GhosttyKey.GHOSTTY_KEY_BACKSPACE),
        isTrue,
      );
      await Future<void>.delayed(const Duration(milliseconds: 120));

      expect(shellController.write('d'), isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 180));

      expect(_lastNonEmptyLine(shellController.lines), endsWith('abd'));
    });

    test('interactive clean zsh handles arrow editing and backspace', () async {
      if (!hasNativeTerminal) {
        return;
      }

      if (!(Platform.isLinux || Platform.isMacOS)) {
        return;
      }

      final shellController = GhosttyTerminalController(defaultShell: 'zsh');
      addTearDown(shellController.dispose);

      try {
        await shellController.start(
          shell: 'zsh',
          arguments: const <String>['-f', '-i'],
        );
      } on ProcessException {
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 300));

      expect(
        shellController.write(
          "PROMPT='%# '\n"
          "RPROMPT=\n"
          "unsetopt TRANSIENT_RPROMPT\n",
        ),
        isTrue,
      );
      await Future<void>.delayed(const Duration(milliseconds: 300));

      expect(shellController.write('ac'), isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 120));

      expect(
        shellController.sendKey(key: GhosttyKey.GHOSTTY_KEY_ARROW_LEFT),
        isTrue,
      );
      await Future<void>.delayed(const Duration(milliseconds: 120));

      expect(shellController.write('b'), isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 120));

      expect(
        shellController.sendKey(key: GhosttyKey.GHOSTTY_KEY_ARROW_RIGHT),
        isTrue,
      );
      await Future<void>.delayed(const Duration(milliseconds: 120));

      expect(
        shellController.sendKey(key: GhosttyKey.GHOSTTY_KEY_BACKSPACE),
        isTrue,
      );
      await Future<void>.delayed(const Duration(milliseconds: 120));

      expect(shellController.write('c'), isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 180));

      expect(_lastNonEmptyLine(shellController.lines), endsWith('abc'));
    });

    test('interactive clean zsh handles editing with a right prompt', () async {
      if (!hasNativeTerminal) {
        return;
      }

      if (!(Platform.isLinux || Platform.isMacOS)) {
        return;
      }

      final shellController = GhosttyTerminalController(defaultShell: 'zsh');
      addTearDown(shellController.dispose);

      try {
        await shellController.start(
          shell: 'zsh',
          arguments: const <String>['-f', '-i'],
        );
      } on ProcessException {
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 300));

      expect(
        shellController.write(
          "PROMPT='%# '\n"
          "RPROMPT='R'\n"
          "unsetopt TRANSIENT_RPROMPT\n",
        ),
        isTrue,
      );
      await Future<void>.delayed(const Duration(milliseconds: 300));

      expect(shellController.write('ac'), isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 120));

      expect(
        shellController.sendKey(key: GhosttyKey.GHOSTTY_KEY_ARROW_LEFT),
        isTrue,
      );
      await Future<void>.delayed(const Duration(milliseconds: 120));

      expect(shellController.write('b'), isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 120));

      expect(
        shellController.sendKey(key: GhosttyKey.GHOSTTY_KEY_ARROW_RIGHT),
        isTrue,
      );
      await Future<void>.delayed(const Duration(milliseconds: 120));

      expect(
        shellController.sendKey(key: GhosttyKey.GHOSTTY_KEY_BACKSPACE),
        isTrue,
      );
      await Future<void>.delayed(const Duration(milliseconds: 120));

      expect(shellController.write('c'), isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 180));

      final line = _lastNonEmptyLine(shellController.lines);
      expect(line, contains('% abc'));
    });
  });

  group('decodeHexBytes', () {
    test('empty string returns empty bytes', () {
      expect(decodeHexBytes(''), isEmpty);
    });

    test('whitespace only returns empty bytes', () {
      expect(decodeHexBytes('   '), isEmpty);
    });

    test('single byte', () {
      expect(decodeHexBytes('1b'), [0x1b]);
    });

    test('multiple bytes', () {
      expect(decodeHexBytes('1b 5b 41'), [0x1b, 0x5b, 0x41]);
    });

    test('handles extra whitespace', () {
      expect(decodeHexBytes('  0a   0d  '), [0x0a, 0x0d]);
    });
  });
}

Future<TestGesture> _startMouseGesture(
  WidgetTester tester,
  Offset offset, {
  int buttons = kPrimaryButton,
}) async {
  final gesture = await tester.createGesture(
    kind: ui.PointerDeviceKind.mouse,
    buttons: buttons,
  );
  await gesture.down(offset);
  return gesture;
}

class _RecordingTerminalController extends GhosttyTerminalController {
  GhosttyKey? lastKey;
  GhosttyKeyAction? lastAction;
  String lastUtf8Text = '';
  int lastUnshiftedCodepoint = 0;
  final List<_RecordedMouseEvent> mouseEvents = <_RecordedMouseEvent>[];

  @override
  bool sendKey({
    required GhosttyKey key,
    GhosttyKeyAction action = GhosttyKeyAction.GHOSTTY_KEY_ACTION_PRESS,
    int mods = 0,
    int consumedMods = 0,
    bool composing = false,
    String utf8Text = '',
    int unshiftedCodepoint = 0,
  }) {
    lastKey = key;
    lastAction = action;
    lastUtf8Text = utf8Text;
    lastUnshiftedCodepoint = unshiftedCodepoint;
    return true;
  }

  @override
  bool sendMouse({
    required GhosttyMouseAction action,
    GhosttyMouseButton? button,
    int mods = 0,
    required VtMousePosition position,
    required VtMouseEncoderSize size,
    GhosttyMouseTrackingMode? trackingMode,
    GhosttyMouseFormat? format,
    bool? anyButtonPressed,
    bool? trackLastCell,
  }) {
    mouseEvents.add(
      _RecordedMouseEvent(
        action: action,
        button: button,
        position: position,
        size: size,
        mods: mods,
      ),
    );
    return true;
  }
}

class _RecordedMouseEvent {
  const _RecordedMouseEvent({
    required this.action,
    required this.button,
    required this.position,
    required this.size,
    required this.mods,
  });

  final GhosttyMouseAction action;
  final GhosttyMouseButton? button;
  final VtMousePosition position;
  final VtMouseEncoderSize size;
  final int mods;
}

class _InteractiveEchoTerminalController extends GhosttyTerminalController {
  _InteractiveEchoTerminalController() : super() {
    appendDebugOutput('abc');
  }

  @override
  bool sendKey({
    required GhosttyKey key,
    GhosttyKeyAction action = GhosttyKeyAction.GHOSTTY_KEY_ACTION_PRESS,
    int mods = 0,
    int consumedMods = 0,
    bool composing = false,
    String utf8Text = '',
    int unshiftedCodepoint = 0,
  }) {
    if (action == GhosttyKeyAction.GHOSTTY_KEY_ACTION_PRESS &&
        key == GhosttyKey.GHOSTTY_KEY_BACKSPACE) {
      appendDebugOutput('\b \b');
      return true;
    }
    return false;
  }

  @override
  bool write(String text, {bool sanitizePaste = false}) {
    appendDebugOutput(text);
    return true;
  }
}

List<int> decodeHexBytes(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) {
    return const <int>[];
  }
  return trimmed
      .split(RegExp(r'\s+'))
      .where((part) => part.isNotEmpty)
      .map((part) => int.parse(part, radix: 16))
      .toList(growable: false);
}

String _lastNonEmptyLine(List<String> lines) {
  return lines
      .lastWhere(
        (line) => line.trim().isNotEmpty,
        orElse: () => lines.isEmpty ? '' : lines.last,
      )
      .trimRight();
}

Future<_TerminalPaintStats> _captureTerminalPaintStats(
  WidgetTester tester,
  GlobalKey key,
) async {
  final image = await _captureTerminalImageData(tester, key);
  return _measureTerminalPaintStats(image.rgba);
}

Future<_TerminalImageData> _captureDecodedKittyImage(
  WidgetTester tester,
  GlobalKey key, {
  required Color expectedColor,
  required int x,
  required int y,
  int tolerance = 8,
}) async {
  for (var attempt = 0; attempt < 100; attempt++) {
    await tester.pump();
    final image = await _captureTerminalImageData(tester, key);
    if (_pixelMatchesColor(
      image,
      x: x,
      y: y,
      color: expectedColor,
      tolerance: tolerance,
    )) {
      return image;
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
  }
  throw StateError('Kitty image decode did not produce the expected pixels');
}

Future<_TerminalImageData> _captureTerminalImageData(
  WidgetTester tester,
  GlobalKey key,
) async {
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  // Must run outside the fake-async zone: `toByteData` completes on real async
  // work, and awaiting that inside the zone wedges the test after its body has
  // already finished, which then poisons every later test in the file.
  final data = await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    try {
      final byteData = await image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      );
      return _TerminalImageData(
        width: image.width,
        height: image.height,
        rgba: byteData!.buffer.asUint8List(),
      );
    } finally {
      image.dispose();
    }
  });
  return data!;
}

Future<_TerminalPaintStats> _captureModePaintStats(
  WidgetTester tester, {
  required Widget Function({
    bool autofocus,
    FocusNode? focusNode,
    Color? backgroundColor,
    Color? foregroundColor,
    double? fontSize,
    double? lineHeight,
    GhosttyTerminalRendererMode renderer,
    GhosttyTerminalCopyOptions copyOptions,
    GhosttyTerminalWordBoundaryPolicy wordBoundaryPolicy,
    EdgeInsets? padding,
    ValueChanged<GhosttyTerminalSelection?>? onSelectionChanged,
    ValueChanged<GhosttyTerminalSelectionContent<GhosttyTerminalSelection>?>?
    onSelectionContentChanged,
    Future<void> Function(String uri)? onOpenHyperlink,
  })
  buildView,
  required GhosttyTerminalRendererMode renderer,
}) async {
  final key = GlobalKey();
  await tester.pumpWidget(
    RepaintBoundary(
      key: key,
      child: buildView(
        renderer: renderer,
        backgroundColor: const Color(0xFF0A0F14),
        foregroundColor: const Color(0xFFE6EDF3),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return _captureTerminalPaintStats(tester, key);
}

_TerminalPaintStats _measureTerminalPaintStats(Uint8List rgba) {
  const backgroundR = 0x0A;
  const backgroundG = 0x0F;
  const backgroundB = 0x14;

  var nonBackgroundPixels = 0;
  var redPixels = 0;
  var greenPixels = 0;
  var bluePixels = 0;
  for (var index = 0; index + 3 < rgba.length; index += 4) {
    final r = rgba[index];
    final g = rgba[index + 1];
    final b = rgba[index + 2];
    final a = rgba[index + 3];
    if (a == 0) {
      continue;
    }
    final dr = (r - backgroundR).abs();
    final dg = (g - backgroundG).abs();
    final db = (b - backgroundB).abs();
    if (dr > 10 || dg > 10 || db > 10) {
      nonBackgroundPixels++;
    }
    if (r > 150 && r > g + 20 && r > b + 20) {
      redPixels++;
    }
    if (g > 120 && g > r + 10 && g > b + 10) {
      greenPixels++;
    }
    if (b > 120 && b > r + 10 && b > g + 10) {
      bluePixels++;
    }
  }
  return _TerminalPaintStats(
    nonBackgroundPixels: nonBackgroundPixels,
    redPixels: redPixels,
    greenPixels: greenPixels,
    bluePixels: bluePixels,
  );
}

final class _TerminalPaintStats {
  const _TerminalPaintStats({
    required this.nonBackgroundPixels,
    required this.redPixels,
    required this.greenPixels,
    required this.bluePixels,
  });

  final int nonBackgroundPixels;
  final int redPixels;
  final int greenPixels;
  final int bluePixels;
}

final class _TerminalImageData {
  const _TerminalImageData({
    required this.width,
    required this.height,
    required this.rgba,
  });

  final int width;
  final int height;
  final Uint8List rgba;
}

bool _pixelIsNonBackground(
  _TerminalImageData image, {
  required int x,
  required int y,
}) {
  if (x < 0 || x >= image.width || y < 0 || y >= image.height) {
    return false;
  }

  final index = ((y * image.width) + x) * 4;
  final r = image.rgba[index];
  final g = image.rgba[index + 1];
  final b = image.rgba[index + 2];
  final a = image.rgba[index + 3];
  if (a == 0) {
    return false;
  }

  return (r - 0x0A).abs() > 10 ||
      (g - 0x0F).abs() > 10 ||
      (b - 0x14).abs() > 10;
}

bool _pixelMatchesColor(
  _TerminalImageData image, {
  required int x,
  required int y,
  required Color color,
  int tolerance = 4,
}) {
  if (x < 0 || x >= image.width || y < 0 || y >= image.height) {
    return false;
  }

  final index = ((y * image.width) + x) * 4;
  final r = image.rgba[index];
  final g = image.rgba[index + 1];
  final b = image.rgba[index + 2];
  final a = image.rgba[index + 3];
  if (a == 0) {
    return false;
  }

  return (r - _colorRed8(color)).abs() <= tolerance &&
      (g - _colorGreen8(color)).abs() <= tolerance &&
      (b - _colorBlue8(color)).abs() <= tolerance;
}

int _countPixelsNearColor(
  _TerminalImageData image, {
  required Color color,
  int tolerance = 24,
}) {
  var count = 0;
  for (var index = 0; index + 3 < image.rgba.length; index += 4) {
    final r = image.rgba[index];
    final g = image.rgba[index + 1];
    final b = image.rgba[index + 2];
    final a = image.rgba[index + 3];
    if (a == 0) {
      continue;
    }
    if ((r - _colorRed8(color)).abs() <= tolerance &&
        (g - _colorGreen8(color)).abs() <= tolerance &&
        (b - _colorBlue8(color)).abs() <= tolerance) {
      count++;
    }
  }
  return count;
}

int _colorRed8(Color color) => (color.toARGB32() >> 16) & 0xFF;

int _colorGreen8(Color color) => (color.toARGB32() >> 8) & 0xFF;

int _colorBlue8(Color color) => color.toARGB32() & 0xFF;

int _countNonBackgroundPixelsInHorizontalSpan(
  _TerminalImageData image, {
  required int y,
  required int startX,
  required int endX,
}) {
  var count = 0;
  for (var x = startX; x <= endX; x++) {
    if (_pixelIsNonBackground(image, x: x, y: y)) {
      count++;
    }
  }
  return count;
}

int _countNonBackgroundPixelsInVerticalSpan(
  _TerminalImageData image, {
  required int x,
  required int startY,
  required int endY,
}) {
  var count = 0;
  for (var y = startY; y <= endY; y++) {
    if (_pixelIsNonBackground(image, x: x, y: y)) {
      count++;
    }
  }
  return count;
}

/// Pixels that differ between two captures of the same size inside the given
/// rectangle, in image pixels.
int _countDiffPixels(
  _TerminalImageData a,
  _TerminalImageData b, {
  required int left,
  required int top,
  required int right,
  required int bottom,
}) {
  var count = 0;
  for (var y = top; y < bottom && y < a.height; y++) {
    for (var x = left; x < right && x < a.width; x++) {
      final index = ((y * a.width) + x) * 4;
      if (a.rgba[index] != b.rgba[index] ||
          a.rgba[index + 1] != b.rgba[index + 1] ||
          a.rgba[index + 2] != b.rgba[index + 2] ||
          a.rgba[index + 3] != b.rgba[index + 3]) {
        count++;
      }
    }
  }
  return count;
}

int _countPixelsNearColorIn(
  _TerminalImageData image, {
  required Color color,
  required int left,
  required int top,
  required int right,
  required int bottom,
  int tolerance = 24,
}) {
  var count = 0;
  for (var y = top; y < bottom && y < image.height; y++) {
    for (var x = left; x < right && x < image.width; x++) {
      if (_pixelMatchesColor(
        image,
        x: x,
        y: y,
        color: color,
        tolerance: tolerance,
      )) {
        count++;
      }
    }
  }
  return count;
}
