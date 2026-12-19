import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../../omr/eamcet_omr_engine.dart';
import '../../../../omr/template/sheet_template.dart';

/// Full-size interactive viewer drawing a cleanly cropped/warped OMR sheet
/// image with crisp color-coded rings overlaid directly on each bubble:
/// - **Green**: Correct answer (or cleanly marked bubble when no key is saved)
/// - **Red**: Wrong answer
/// - **Yellow**: Flagged / ambiguous / multiple-marked question row needing check
/// - **Blue** (optional `showMissedKey`): Missed correct key option
class SheetAnswerOverlayView extends StatefulWidget {
  const SheetAnswerOverlayView({
    super.key,
    required this.image,
    required this.template,
    required this.answerByQ,
    required this.keyByQ,
    required this.flaggedQuestions,
    this.multipleQuestions = const {},
    this.refinedCentersByQuestion = const {},
    this.hasAnswerKey = true,
    this.cleanRingsOnly = false,
    this.showMissedKey = true,
    this.onQuestionTapped,
  });

  final ui.Image image;
  final SheetTemplate template;
  final Map<int, List<int>> answerByQ;
  final Map<int, ({Set<int> opts, bool cancelled})> keyByQ;
  final Set<int> flaggedQuestions;
  final Set<int> multipleQuestions;
  final Map<int, List<Point2D>> refinedCentersByQuestion;
  final bool hasAnswerKey;

  /// When true, draws clean vivid circular rings without text glyphs inside the
  /// bubbles (matching the crisp post-scan confirmation sheet style).
  final bool cleanRingsOnly;

  /// When false, hides blue key hints on unchosen bubbles so only Green, Red,
  /// and Yellow rings appear cleanly.
  final bool showMissedKey;

  /// Optional tap handler invoked with the question number tapped on the sheet.
  final ValueChanged<int>? onQuestionTapped;

  /// Resolves bubble centers in [image] pixel coordinates for [qNum], honoring
  /// refined detection centers first and `769 × 1114` EAMCET coordinates next.
  static List<Point2D>? resolveRowImageCenters({
    required int qNum,
    required ui.Image image,
    required SheetTemplate template,
    Map<int, List<Point2D>> refinedCentersByQuestion = const {},
  }) {
    final refined = refinedCentersByQuestion[qNum];
    if (refined != null && refined.isNotEmpty) {
      final refToImgX =
          template.warpedWidth > 0 ? (image.width / template.warpedWidth) : 1.0;
      final refToImgY = template.warpedHeight > 0
          ? (image.height / template.warpedHeight)
          : 1.0;
      return [
        for (final p in refined) Point2D(p.x * refToImgX, p.y * refToImgY),
      ];
    }
    if (image.width == EamcetOmrEngine.frameW &&
        image.height == EamcetOmrEngine.frameH &&
        qNum >= 1 &&
        qNum <= EamcetOmrEngine.maxQuestions) {
      final q = qNum - 1;
      final b = q ~/ 30;
      final r = q % 30;
      return [
        for (var k = 0; k < 4; k++)
          Point2D(
            EamcetOmrEngine.blockXA[b] + EamcetOmrEngine.optionDx * k,
            EamcetOmrEngine.rowYS[r],
          ),
      ];
    }
    return null;
  }

  /// Maps a tap [localPosition] inside a [viewportSize] canvas back to a
  /// question row on [template], if close to any row.
  static int? hitTestQuestion({
    required Offset localPosition,
    required Size viewportSize,
    required ui.Image image,
    required SheetTemplate template,
    required Matrix4 viewerMatrix,
    Map<int, List<Point2D>> refinedCentersByQuestion = const {},
  }) {
    if (viewportSize.isEmpty) return null;
    final Matrix4 inv;
    try {
      inv = Matrix4.inverted(viewerMatrix);
    } catch (_) {
      return null;
    }
    final scenePt = MatrixUtils.transformPoint(inv, localPosition);

    final imgW = image.width.toDouble();
    final imgH = image.height.toDouble();
    final scaleX = viewportSize.width / imgW;
    final scaleY = viewportSize.height / imgH;
    final fitScale = scaleX < scaleY ? scaleX : scaleY;
    final drawW = imgW * fitScale;
    final drawH = imgH * fitScale;
    final offsetX = (viewportSize.width - drawW) / 2;
    final offsetY = (viewportSize.height - drawH) / 2;

    if (scenePt.dx < offsetX ||
        scenePt.dx > offsetX + drawW ||
        scenePt.dy < offsetY ||
        scenePt.dy > offsetY + drawH) {
      return null;
    }

    final canonToImgX = imgW / template.canonicalWidth;
    final canonToImgY = imgH / template.canonicalHeight;

    final tapImgX = (scenePt.dx - offsetX) / fitScale;
    final tapImgY = (scenePt.dy - offsetY) / fitScale;

    int? bestQ;
    var bestDistY = 12.5 * canonToImgY;
    for (final row in template.questions) {
      if (row.centers.isEmpty) continue;
      final resolved = resolveRowImageCenters(
        qNum: row.questionNumber,
        image: image,
        template: template,
        refinedCentersByQuestion: refinedCentersByQuestion,
      );
      final double minXImg;
      final double maxXImg;
      final double centerYImg;
      if (resolved != null && resolved.isNotEmpty) {
        minXImg = resolved.first.x - 28.0 * (imgW / EamcetOmrEngine.frameW);
        maxXImg = resolved.last.x + 14.0 * (imgW / EamcetOmrEngine.frameW);
        centerYImg = resolved.first.y;
      } else {
        minXImg = (row.labelLeftX - 6.0) * canonToImgX;
        maxXImg = (row.centers.last.x + row.radius + 8.0) * canonToImgX;
        centerYImg = row.centers.first.y * canonToImgY;
      }

      if (tapImgX < minXImg || tapImgX > maxXImg) continue;
      final dy = (tapImgY - centerYImg).abs();
      if (dy <= bestDistY) {
        bestDistY = dy;
        bestQ = row.questionNumber;
      }
    }
    return bestQ;
  }

  @override
  State<SheetAnswerOverlayView> createState() => _SheetAnswerOverlayViewState();
}

class _SheetAnswerOverlayViewState extends State<SheetAnswerOverlayView> {
  final TransformationController _transformController =
      TransformationController();

  @override
  void dispose() {
    _transformController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final viewportSize = Size(constraints.maxWidth, constraints.maxHeight);
        return GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTapUp: widget.onQuestionTapped == null
              ? null
              : (details) {
                  final q = SheetAnswerOverlayView.hitTestQuestion(
                    localPosition: details.localPosition,
                    viewportSize: viewportSize,
                    image: widget.image,
                    template: widget.template,
                    viewerMatrix: _transformController.value,
                    refinedCentersByQuestion:
                        widget.refinedCentersByQuestion,
                  );
                  if (q != null) {
                    widget.onQuestionTapped!(q);
                  }
                },
          child: InteractiveViewer(
            transformationController: _transformController,
            minScale: 0.9,
            maxScale: 8.0,
            child: CustomPaint(
              painter: SheetAnswerOverlayPainter(
                image: widget.image,
                template: widget.template,
                answerByQ: widget.answerByQ,
                keyByQ: widget.keyByQ,
                flaggedQuestions: widget.flaggedQuestions,
                multipleQuestions: widget.multipleQuestions,
                refinedCentersByQuestion: widget.refinedCentersByQuestion,
                hasAnswerKey: widget.hasAnswerKey,
                cleanRingsOnly: widget.cleanRingsOnly,
                showMissedKey: widget.showMissedKey,
              ),
              child: const SizedBox.expand(),
            ),
          ),
        );
      },
    );
  }
}

class SheetAnswerOverlayPainter extends CustomPainter {
  const SheetAnswerOverlayPainter({
    required this.image,
    required this.template,
    required this.answerByQ,
    required this.keyByQ,
    required this.flaggedQuestions,
    this.multipleQuestions = const {},
    this.refinedCentersByQuestion = const {},
    this.hasAnswerKey = true,
    this.cleanRingsOnly = false,
    this.showMissedKey = true,
  });

  final ui.Image image;
  final SheetTemplate template;
  final Map<int, List<int>> answerByQ;
  final Map<int, ({Set<int> opts, bool cancelled})> keyByQ;
  final Set<int> flaggedQuestions;
  final Set<int> multipleQuestions;
  final Map<int, List<Point2D>> refinedCentersByQuestion;
  final bool hasAnswerKey;
  final bool cleanRingsOnly;
  final bool showMissedKey;

  static const Color _greenRing = Color(0xFF16A34A);
  static const Color _redRing = Color(0xFFDC2626);
  static const Color _yellowRing = Color(0xFFEAB308);
  static const Color _blueRing = Color(0xFF2563EB);

  @override
  void paint(Canvas canvas, Size size) {
    final imgW = image.width.toDouble();
    final imgH = image.height.toDouble();
    final scaleX = size.width / imgW;
    final scaleY = size.height / imgH;
    final fitScale = scaleX < scaleY ? scaleX : scaleY;
    final drawW = imgW * fitScale;
    final drawH = imgH * fitScale;
    final offsetX = (size.width - drawW) / 2;
    final offsetY = (size.height - drawH) / 2;

    final dst = Rect.fromLTWH(offsetX, offsetY, drawW, drawH);
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, imgW, imgH),
      dst,
      Paint()..filterQuality = FilterQuality.high,
    );

    final canonToImgX = imgW / template.canonicalWidth;
    final canonToImgY = imgH / template.canonicalHeight;

    final r = template.bubbleRadius *
        ((canonToImgX + canonToImgY) * 0.5) *
        fitScale;

    for (final row in template.questions) {
      final qNum = row.questionNumber;
      final chosen = answerByQ[qNum] ?? const [];
      final key = keyByQ[qNum];
      final isFlagged = flaggedQuestions.contains(qNum);
      final isMultiple = multipleQuestions.contains(qNum) || chosen.length > 1;
      final resolved = SheetAnswerOverlayView.resolveRowImageCenters(
        qNum: qNum,
        image: image,
        template: template,
        refinedCentersByQuestion: refinedCentersByQuestion,
      );
      final highlightWholeRowYellow =
          isFlagged && (!isMultiple || chosen.isEmpty);

      for (var optIdx = 0; optIdx < row.centers.length; optIdx++) {
        final double cx;
        final double cy;
        if (resolved != null && optIdx < resolved.length) {
          cx = offsetX + resolved[optIdx].x * fitScale;
          cy = offsetY + resolved[optIdx].y * fitScale;
        } else {
          cx = offsetX + row.centers[optIdx].x * canonToImgX * fitScale;
          cy = offsetY + row.centers[optIdx].y * canonToImgY * fitScale;
        }

        final studentChose = chosen.contains(optIdx);
        final isCorrect = hasAnswerKey &&
            key != null &&
            (key.cancelled || key.opts.contains(optIdx));

        if (!studentChose &&
            !highlightWholeRowYellow &&
            !(showMissedKey && isCorrect)) {
          continue;
        }

        final Color strokeColor;
        final String sym;
        final double ringRadius;

        if (isFlagged && (studentChose || highlightWholeRowYellow)) {
          strokeColor = _yellowRing;
          sym = isMultiple ? '!' : '?';
          ringRadius = r * 1.02;
        } else if (!hasAnswerKey) {
          if (isMultiple) {
            strokeColor = _redRing;
            sym = '✗';
          } else {
            strokeColor = _greenRing;
            sym = '✓';
          }
          ringRadius = r * 0.96;
        } else if (key != null && key.cancelled) {
          strokeColor = _greenRing;
          sym = '✓';
          ringRadius = r * 0.96;
        } else if (studentChose && isCorrect) {
          strokeColor = _greenRing;
          sym = '✓';
          ringRadius = r * 0.96;
        } else if (studentChose && !isCorrect) {
          strokeColor = _redRing;
          sym = '✗';
          ringRadius = r * 0.96;
        } else {
          strokeColor = _blueRing;
          sym = '→';
          ringRadius = r * 0.88;
        }

        final fillPaint = Paint()
          ..color = strokeColor.withValues(alpha: cleanRingsOnly ? 0.16 : 0.30)
          ..style = PaintingStyle.fill;
        final strokePaint = Paint()
          ..color = strokeColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = (r * (cleanRingsOnly ? 0.24 : 0.20)).clamp(1.3, 3.4);

        canvas.drawCircle(Offset(cx, cy), ringRadius, fillPaint);
        canvas.drawCircle(Offset(cx, cy), ringRadius, strokePaint);

        if (!cleanRingsOnly) {
          final tp = TextPainter(
            text: TextSpan(
              text: sym,
              style: TextStyle(
                color: strokeColor,
                fontSize: (r * 0.92).clamp(6.5, 16.0),
                fontWeight: FontWeight.bold,
              ),
            ),
            textDirection: TextDirection.ltr,
          )..layout();
          tp.paint(
            canvas,
            Offset(cx - tp.width / 2, cy - tp.height / 2),
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant SheetAnswerOverlayPainter old) =>
      image != old.image ||
      answerByQ != old.answerByQ ||
      keyByQ != old.keyByQ ||
      flaggedQuestions != old.flaggedQuestions ||
      multipleQuestions != old.multipleQuestions ||
      hasAnswerKey != old.hasAnswerKey ||
      cleanRingsOnly != old.cleanRingsOnly ||
      showMissedKey != old.showMissedKey;
}
