import 'dart:ui' as ui;

import 'package:flutter/material.dart';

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
    final refToImgX =
        template.warpedWidth > 0 ? (imgW / template.warpedWidth) : 1.0;
    final refToImgY =
        template.warpedHeight > 0 ? (imgH / template.warpedHeight) : 1.0;

    final tapCanonX = (scenePt.dx - offsetX) / (fitScale * canonToImgX);
    final tapCanonY = (scenePt.dy - offsetY) / (fitScale * canonToImgY);

    int? bestQ;
    var bestDistY = 12.5;
    for (final row in template.questions) {
      if (row.centers.isEmpty) continue;
      final refCenters = refinedCentersByQuestion[row.questionNumber];
      double minXCanon;
      double maxXCanon;
      double centerYCanon;
      if (refCenters != null && refCenters.isNotEmpty) {
        minXCanon = row.labelLeftX - 6.0;
        final lastRefXCanon =
            (refCenters.last.x * refToImgX) / canonToImgX + row.radius + 8.0;
        maxXCanon = lastRefXCanon;
        centerYCanon = (refCenters.first.y * refToImgY) / canonToImgY;
      } else {
        minXCanon = row.labelLeftX - 6.0;
        maxXCanon = row.centers.last.x + row.radius + 8.0;
        centerYCanon = row.centers.first.y;
      }

      if (tapCanonX < minXCanon || tapCanonX > maxXCanon) continue;
      final dy = (tapCanonY - centerYCanon).abs();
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
    final refToImgX =
        template.warpedWidth > 0 ? (imgW / template.warpedWidth) : 1.0;
    final refToImgY =
        template.warpedHeight > 0 ? (imgH / template.warpedHeight) : 1.0;

    final r = template.bubbleRadius *
        ((canonToImgX + canonToImgY) * 0.5) *
        fitScale;

    for (final row in template.questions) {
      final qNum = row.questionNumber;
      final chosen = answerByQ[qNum] ?? const [];
      final key = keyByQ[qNum];
      final isFlagged = flaggedQuestions.contains(qNum);
      final isMultiple = multipleQuestions.contains(qNum) || chosen.length > 1;
      final refCenters = refinedCentersByQuestion[qNum];
      final highlightWholeRowYellow =
          isFlagged && (!isMultiple || chosen.isEmpty);

      for (var optIdx = 0; optIdx < row.centers.length; optIdx++) {
        final double cx;
        final double cy;
        if (refCenters != null && optIdx < refCenters.length) {
          cx = offsetX + refCenters[optIdx].x * refToImgX * fitScale;
          cy = offsetY + refCenters[optIdx].y * refToImgY * fitScale;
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
