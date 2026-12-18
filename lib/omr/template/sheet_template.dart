import 'dart:convert';
import 'dart:math' as math;

import '../../core/constants/app_constants.dart';
import '../../core/layout/sheet_layout.dart';
import 'nri_160_data.dart';

/// 2D point in canonical or scaled pixel coordinates. Pure Dart, no Flutter imports.
class Point2D {
  const Point2D(this.x, this.y);

  final double x;
  final double y;

  Point2D operator +(Point2D other) => Point2D(x + other.x, y + other.y);
  Point2D operator -(Point2D other) => Point2D(x - other.x, y - other.y);
  Point2D scale(double s) => Point2D(x * s, y * s);

  double distanceTo(Point2D other) {
    final dx = x - other.x;
    final dy = y - other.y;
    return math.sqrt(dx * dx + dy * dy);
  }

  @override
  String toString() => 'Point2D(${x.toStringAsFixed(2)}, ${y.toStringAsFixed(2)})';
}

/// Axis-aligned rectangle in canonical (or scaled) pixel coordinates.
class Rect2D {
  const Rect2D(this.left, this.top, this.width, this.height);

  factory Rect2D.fromLTRB(double left, double top, double right, double bottom) {
    return Rect2D(left, top, right - left, bottom - top);
  }

  final double left;
  final double top;
  final double width;
  final double height;

  double get right => left + width;
  double get bottom => top + height;
  double get aspectRatio => width / height;

  Rect2D scaled(double s) => Rect2D(left * s, top * s, width * s, height * s);

  Map<String, double> toJson() => {
        'left': left,
        'top': top,
        'width': width,
        'height': height,
      };

  static Rect2D fromJson(Map<String, dynamic> m) {
    if (m.containsKey('right') && m.containsKey('bottom')) {
      return Rect2D.fromLTRB(
        (m['left'] as num).toDouble(),
        (m['top'] as num).toDouble(),
        (m['right'] as num).toDouble(),
        (m['bottom'] as num).toDouble(),
      );
    }
    return Rect2D(
      (m['left'] as num).toDouble(),
      (m['top'] as num).toDouble(),
      (m['width'] as num).toDouble(),
      (m['height'] as num).toDouble(),
    );
  }
}

/// One question row inside a [BlockTemplate], in canonical (scale=1) coordinates.
class TemplateQuestion {
  const TemplateQuestion({
    required this.questionNumber,
    required this.blockIndex,
    required this.rowIndex,
    required this.centers,
    required this.radius,
    required this.labelLeftX,
  });

  final int questionNumber;
  final int blockIndex;
  final int rowIndex;
  final List<Point2D> centers;
  final double radius;
  final double labelLeftX;
}

/// One vertical column block of questions on the sheet.
class BlockTemplate {
  const BlockTemplate({
    required this.index,
    required this.questions,
    required this.boundsCanon,
  });

  final int index;
  final List<TemplateQuestion> questions;

  /// Canonical bounding box enclosing the bubble area of this block
  /// (excluding the question-number label column on the left).
  final Rect2D boundsCanon;
}

/// Optional set bubble definition (A..D) in canonical coordinates.
class TemplateSetBubble {
  const TemplateSetBubble({
    required this.setIndex,
    required this.label,
    required this.center,
    required this.radius,
  });

  final int setIndex;
  final String label;
  final Point2D center;
  final double radius;
}

/// Canonical sheet geometry template (832 × 1172 base, multiplied by [scale]).
///
/// Pure Dart with zero Flutter imports so it can be run directly in tests and
/// background isolates.
class SheetTemplate {
  SheetTemplate({
    required this.id,
    required this.canonicalWidth,
    required this.canonicalHeight,
    required this.scale,
    required this.border,
    required this.bubbleRadius,
    required this.questionCount,
    required this.optionCount,
    required this.optionLabels,
    required this.ruleLinesY,
    required this.verificationRuleLinesY,
    required this.headerTextRect,
    required this.codeRect,
    required this.blocks,
    this.setBubbles = const [],
    this.codeType = SheetCodeType.qr,
  }) : questions = [
          for (final b in blocks) ...b.questions,
        ]..sort((a, b) => a.questionNumber.compareTo(b.questionNumber));

  final String id;
  final double canonicalWidth;
  final double canonicalHeight;
  final double scale;
  final Rect2D border;
  final double bubbleRadius;
  final int questionCount;
  final int optionCount;
  final List<String> optionLabels;
  final List<double> ruleLinesY;
  final List<double> verificationRuleLinesY;
  final Rect2D headerTextRect;
  final Rect2D codeRect;
  final List<BlockTemplate> blocks;
  final List<TemplateQuestion> questions;
  final List<TemplateSetBubble> setBubbles;
  final SheetCodeType codeType;

  int get warpedWidth => (canonicalWidth * scale).round();
  int get warpedHeight => (canonicalHeight * scale).round();
  double get scaledBubbleRadius => bubbleRadius * scale;
  double get borderAspectRatio => border.width / border.height;

  /// Canonical outer A4 paper bounds (`210 × 297 mm` corresponding to the
  /// printed border `10..200 × 10..286 mm`). Used when contour detection
  /// locks onto the physical white paper sheet boundary against a dark desk
  /// or monitor instead of the hairline inner border.
  Rect2D get outerPaperRect => Rect2D.fromLTRB(
        border.left - border.width * (10.0 / 190.0),
        border.top - border.height * (10.0 / 276.0),
        border.right + border.width * (10.0 / 190.0),
        border.bottom + border.height * (11.0 / 276.0),
      );

  /// Returns the question index helper matching `block = (q-1) ~/ 30, row = (q-1) % 30`
  /// on standard 30-row blocks (and generally the matching block for any layout).
  TemplateQuestion? questionByNumber(int q) {
    if (q < 1 || q > questions.length) return null;
    final direct = questions[q - 1];
    if (direct.questionNumber == q) return direct;
    for (final item in questions) {
      if (item.questionNumber == q) return item;
    }
    return null;
  }

  /// Measured canonical template for the 160-question NRI sheet (`832 × 1172`).
  factory SheetTemplate.nri160({double scale = 2.5}) {
    return SheetTemplate.fromJsonString(nri160TemplateJson, scale: scale);
  }

  factory SheetTemplate.fromJsonString(String jsonStr, {double? scale}) {
    final map = jsonDecode(jsonStr) as Map<String, dynamic>;
    return SheetTemplate.fromJson(map, scale: scale);
  }

  factory SheetTemplate.fromJson(Map<String, dynamic> json, {double? scale}) {
    final s = scale ?? (json['defaultScale'] as num?)?.toDouble() ?? 2.5;
    final canonicalW = (json['canonicalWidth'] as num).toDouble();
    final canonicalH = (json['canonicalHeight'] as num).toDouble();
    final border = Rect2D.fromJson(json['border'] as Map<String, dynamic>);
    final bubbleR = (json['bubbleRadius'] as num).toDouble();
    final qCount = (json['questionCount'] as num).toInt();
    final optCount = (json['optionCount'] as num).toInt();
    final optLabels = (json['optionLabels'] as List<dynamic>)
        .map((e) => e.toString())
        .toList(growable: false);
    final ruleLines = (json['ruleLinesY'] as List<dynamic>)
        .map((e) => (e as num).toDouble())
        .toList(growable: false);
    final verLines = (json['verificationRuleLinesY'] as List<dynamic>)
        .map((e) => (e as num).toDouble())
        .toList(growable: false);
    final headerRect =
        Rect2D.fromJson(json['headerTextRect'] as Map<String, dynamic>);
    final codeRect =
        Rect2D.fromJson(json['codeRect'] as Map<String, dynamic>);
    final rowYs = (json['rowYs'] as List<dynamic>)
        .map((e) => (e as num).toDouble())
        .toList(growable: false);

    final rawBlocks = json['blocks'] as List<dynamic>;
    final blocks = <BlockTemplate>[];
    for (final bRaw in rawBlocks) {
      final b = bRaw as Map<String, dynamic>;
      final idx = (b['index'] as num).toInt();
      final firstQ = (b['firstQuestion'] as num).toInt();
      final rowCount = (b['rowCount'] as num).toInt();
      final optXs = (b['optionXs'] as List<dynamic>)
          .map((e) => (e as num).toDouble())
          .toList(growable: false);

      final qs = <TemplateQuestion>[];
      for (var r = 0; r < rowCount; r++) {
        final qNum = firstQ + r;
        final y = rowYs[r];
        final centers = [
          for (final x in optXs) Point2D(x, y),
        ];
        qs.add(
          TemplateQuestion(
            questionNumber: qNum,
            blockIndex: idx,
            rowIndex: r,
            centers: centers,
            radius: bubbleR,
            labelLeftX: optXs.first - bubbleR * 3.0,
          ),
        );
      }

      final minX = optXs.first - bubbleR - 4.0;
      final maxX = optXs.last + bubbleR + 4.0;
      // Cover full vertical height of the bubble grid column so paperRef always
      // sees abundant clean white paper gaps even in sparse blocks like block 6.
      final minY = rowYs.first - bubbleR - 8.0;
      final maxY = rowYs.last + bubbleR + 8.0;

      blocks.add(
        BlockTemplate(
          index: idx,
          questions: qs,
          boundsCanon: Rect2D.fromLTRB(minX, minY, maxX, maxY),
        ),
      );
    }

    return SheetTemplate(
      id: json['id'] as String,
      canonicalWidth: canonicalW,
      canonicalHeight: canonicalH,
      scale: s,
      border: border,
      bubbleRadius: bubbleR,
      questionCount: qCount,
      optionCount: optCount,
      optionLabels: optLabels,
      ruleLinesY: ruleLines,
      verificationRuleLinesY: verLines,
      headerTextRect: headerRect,
      codeRect: codeRect,
      blocks: blocks,
    );
  }

  /// Builds a canonical `832 × 1172` [SheetTemplate] for any [SheetLayout].
  ///
  /// Uses the exact measured `nri_160.json` template when matching the 160Q NRI
  /// layout, and converts mm coordinates linearly onto the canonical border
  /// `(38..791.5, 38..1132.5)` for all other question/option/set combinations.
  factory SheetTemplate.fromSheetLayout(
    SheetLayout layout, {
    double scale = 2.5,
  }) {
    if (layout.questionCount == 160 &&
        layout.optionCount == 4 &&
        layout.setCount == 0 &&
        layout.codeType == SheetCodeType.qr) {
      return SheetTemplate.nri160(scale: scale);
    }

    const canonW = 832.0;
    const canonH = 1172.0;
    const borderLeft = 38.0;
    const borderTop = 38.0;
    const borderW = 753.5;
    const borderH = 1094.5;
    const frameMm = SheetLayout.outerFrameRectMm;
    final sx = borderW / frameMm.width;
    final sy = borderH / frameMm.height;

    double mapX(double mmX) => borderLeft + (mmX - frameMm.left) * sx;
    double mapY(double mmY) => borderTop + (mmY - frameMm.top) * sy;
    Rect2D mapRect(LayoutRectMm r) => Rect2D(
          mapX(r.left),
          mapY(r.top),
          r.width * sx,
          r.height * sy,
        );

    final rows = layout.questionsForPage(1);
    final bubbleR =
        (rows.isNotEmpty ? rows.first.bubbles.first.radiusMm : 1.65) *
            ((sx + sy) * 0.5);

    final byCol = <int, List<TemplateQuestion>>{};
    var globalMinY = double.infinity;
    var globalMaxY = 0.0;
    for (final row in rows) {
      final centers = <Point2D>[
        for (final b in row.bubbles)
          Point2D(mapX(b.centerMm.x), mapY(b.centerMm.y)),
      ];
      if (centers.isNotEmpty) {
        if (centers.first.y < globalMinY) globalMinY = centers.first.y;
        if (centers.first.y > globalMaxY) globalMaxY = centers.first.y;
      }
      byCol.putIfAbsent(row.columnIndex, () => []).add(
            TemplateQuestion(
              questionNumber: row.questionNumber,
              blockIndex: row.columnIndex,
              rowIndex: row.rowIndex,
              centers: centers,
              radius: bubbleR,
              labelLeftX: mapX(row.labelRectMm.left),
            ),
          );
    }

    final blocks = <BlockTemplate>[];
    final sortedCols = byCol.keys.toList()..sort();
    for (final colIdx in sortedCols) {
      final qs = byCol[colIdx]!
        ..sort((a, b) => a.rowIndex.compareTo(b.rowIndex));
      final firstRow = qs.first;
      final minX = firstRow.centers.first.x - bubbleR - 4.0;
      final maxX = firstRow.centers.last.x + bubbleR + 4.0;
      blocks.add(
        BlockTemplate(
          index: colIdx,
          questions: qs,
          boundsCanon: Rect2D.fromLTRB(
            minX,
            globalMinY - bubbleR - 8.0,
            maxX,
            globalMaxY + bubbleR + 8.0,
          ),
        ),
      );
    }

    final setBubbles = <TemplateSetBubble>[
      for (final sb in layout.setBubbles)
        TemplateSetBubble(
          setIndex: sb.setIndex,
          label: sb.letter,
          center: Point2D(mapX(sb.bubble.centerMm.x), mapY(sb.bubble.centerMm.y)),
          radius: sb.bubble.radiusMm * ((sx + sy) * 0.5),
        ),
    ];

    final verificationLines = <double>[
      mapY(SheetLayout.headerBoxRectMm.bottom),
      mapY(SheetLayout.studentDetailsRectMm.bottom),
      mapY(SheetLayout.instructionsRectMm.bottom),
      mapY(SheetLayout.candidateSignRectMm.bottom),
      if (layout.setCount > 0) mapY(SheetLayout.setBarRectMm.bottom),
    ];

    return SheetTemplate(
      id: 'valance_${layout.questionCount}q_${layout.optionCount}opt_${layout.setCount}s',
      canonicalWidth: canonW,
      canonicalHeight: canonH,
      scale: scale,
      border: const Rect2D(borderLeft, borderTop, borderW, borderH),
      bubbleRadius: bubbleR,
      questionCount: layout.questionCount,
      optionCount: layout.optionCount,
      optionLabels:
          SheetLayout.optionLabels.take(layout.optionCount).toList(growable: false),
      ruleLinesY: [
        borderTop,
        ...verificationLines,
        borderTop + borderH,
      ],
      verificationRuleLinesY: verificationLines,
      headerTextRect: mapRect(layout.headerTextRectMm),
      codeRect: mapRect(layout.codeRectMm),
      blocks: blocks,
      setBubbles: setBubbles,
      codeType: layout.codeType,
    );
  }
}
