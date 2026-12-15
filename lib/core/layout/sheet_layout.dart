import '../constants/app_constants.dart';

/// Pure-Dart axis-aligned rectangle in millimetres (top-left origin).
class LayoutRectMm {
  const LayoutRectMm(this.x, this.y, this.width, this.height);

  final double x;
  final double y;
  final double width;
  final double height;

  double get left => x;
  double get top => y;
  double get right => x + width;
  double get bottom => y + height;
  double get centerX => x + width / 2.0;
  double get centerY => y + height / 2.0;

  bool isInsidePage(double pageWidth, double pageHeight) {
    return left >= 0.0 &&
        top >= 0.0 &&
        right <= pageWidth &&
        bottom <= pageHeight &&
        width > 0.0 &&
        height > 0.0;
  }

  bool overlaps(LayoutRectMm other, {double minClearance = 0.0}) {
    final separated = (right + minClearance) <= other.left ||
        (other.right + minClearance) <= left ||
        (bottom + minClearance) <= other.top ||
        (other.bottom + minClearance) <= top;
    return !separated;
  }

  @override
  String toString() => 'LayoutRectMm(x: $x, y: $y, w: $width, h: $height)';
}

/// Pure-Dart 2D point in millimetres or pixels.
class LayoutPoint {
  const LayoutPoint(this.x, this.y);

  final double x;
  final double y;

  @override
  String toString() => 'LayoutPoint($x, $y)';
}

/// Specification of one registration corner on the outer sheet frame.
class MarkerSpec {
  const MarkerSpec({
    required this.id,
    required this.name,
    required this.topLeftMm,
    required this.sizeMm,
  });

  final int id;
  final String name;
  final LayoutPoint topLeftMm;
  final double sizeMm;

  LayoutRectMm get rectMm =>
      LayoutRectMm(topLeftMm.x, topLeftMm.y, sizeMm, sizeMm);

  LayoutPoint get centerMm =>
      LayoutPoint(topLeftMm.x + sizeMm / 2.0, topLeftMm.y + sizeMm / 2.0);

  /// Clockwise corners starting from top-left: TL, TR, BR, BL.
  List<LayoutPoint> get cornersMm => [
        LayoutPoint(topLeftMm.x, topLeftMm.y),
        LayoutPoint(topLeftMm.x + sizeMm, topLeftMm.y),
        LayoutPoint(topLeftMm.x + sizeMm, topLeftMm.y + sizeMm),
        LayoutPoint(topLeftMm.x, topLeftMm.y + sizeMm),
      ];
}

/// Specification of one circular OMR bubble.
class BubbleSpec {
  const BubbleSpec({
    required this.index,
    required this.label,
    required this.centerMm,
    required this.diameterMm,
  });

  final int index;
  final String label;
  final LayoutPoint centerMm;
  final double diameterMm;

  double get radiusMm => diameterMm / 2.0;

  LayoutRectMm get boundingBoxMm => LayoutRectMm(
        centerMm.x - radiusMm,
        centerMm.y - radiusMm,
        diameterMm,
        diameterMm,
      );
}

/// Specification of one question row on the sheet.
class QuestionBubbleRow {
  const QuestionBubbleRow({
    required this.questionNumber,
    required this.page,
    required this.columnIndex,
    required this.rowIndex,
    required this.labelRectMm,
    required this.bubbles,
  });

  final int questionNumber;
  final int page;
  final int columnIndex;
  final int rowIndex;
  final LayoutRectMm labelRectMm;
  final List<BubbleSpec> bubbles;
}

/// Specification of one exam set bubble (A-D).
class SetBubbleSpec {
  const SetBubbleSpec({
    required this.setIndex,
    required this.letter,
    required this.labelRectMm,
    required this.bubble,
  });

  final int setIndex;
  final String letter;
  final LayoutRectMm labelRectMm;
  final BubbleSpec bubble;
}

class _GridGeometry {
  const _GridGeometry({
    required this.columns,
    required this.rowsPerCol,
    required this.groupEvery,
    required this.bubbleDiameterMm,
    required this.rowStepMm,
    required this.groupGapMm,
  });

  final int columns;
  final int rowsPerCol;
  final int groupEvery;
  final double bubbleDiameterMm;
  final double rowStepMm;
  final double groupGapMm;
}

/// Single source of truth for OMR sheet geometry in millimetres (A4 portrait).
///
/// Clean classic red/pink + black OMR sheet without corner black dots:
/// - Crisp full-sheet outer rectangular border (`outerFrameRectMm`)
/// - Banner logo + Exam title on left, QR / Code 128 on right
/// - Full-width Roll No / PIN boxes (matching exact saved PIN length, no Test ID)
/// - Spacious Student Details, Candidate/Invigilator Signs, and Instructions
/// - 1–200 questions evenly distributed across the full sheet height down to y = 286 mm
/// Pure Dart with zero Flutter imports.
class SheetLayout {
  SheetLayout({
    required this.questionCount,
    required this.optionCount,
    required this.setCount,
    this.codeType = SheetCodeType.qr,
    bool includePhoto = false,
    this.version = AppConstants.currentLayoutVersion,
  }) : includePhoto = codeType == SheetCodeType.code128 ? false : includePhoto {
    if (questionCount < AppConstants.minQuestions ||
        questionCount > AppConstants.maxQuestionsTotal) {
      throw RangeError.range(
        questionCount,
        AppConstants.minQuestions,
        AppConstants.maxQuestionsTotal,
        'questionCount',
      );
    }
    if (optionCount < AppConstants.minOptions ||
        optionCount > AppConstants.maxOptions) {
      throw RangeError.range(
        optionCount,
        AppConstants.minOptions,
        AppConstants.maxOptions,
        'optionCount',
      );
    }
    if (setCount < 0 || setCount > AppConstants.maxSets) {
      throw RangeError.range(setCount, 0, AppConstants.maxSets, 'setCount');
    }
    if (version != 1) {
      throw ArgumentError.value(version, 'version', 'Unsupported layout version');
    }
  }

  final int version;
  final int questionCount;
  final int optionCount;
  final int setCount;
  final SheetCodeType codeType;
  final bool includePhoto;

  // Page dimensions in millimetres (A4 portrait).
  static const double pageWidthMm = 210.0;
  static const double pageHeightMm = 297.0;

  // Canonical warped output size in pixels (200 DPI A4).
  static const int warpedWidthPx = 1654;
  static const int warpedHeightPx = 2339;

  // Crisp full-sheet outer frame (used for clean border & perspective registration).
  static const LayoutRectMm outerFrameRectMm = LayoutRectMm(10.0, 10.0, 190.0, 276.0);

  // Corner registration reference boxes at the 4 corners of outerFrameRectMm
  // (no black dots are printed; OpenCV detects outerFrameRectMm directly).
  static const double markerSizeMm = 4.0;
  static const List<MarkerSpec> markers = [
    MarkerSpec(id: 0, name: 'TL', topLeftMm: LayoutPoint(10.0, 10.0), sizeMm: markerSizeMm),
    MarkerSpec(id: 1, name: 'TR', topLeftMm: LayoutPoint(196.0, 10.0), sizeMm: markerSizeMm),
    MarkerSpec(id: 2, name: 'BL', topLeftMm: LayoutPoint(10.0, 282.0), sizeMm: markerSizeMm),
    MarkerSpec(id: 3, name: 'BR', topLeftMm: LayoutPoint(196.0, 282.0), sizeMm: markerSizeMm),
  ];

  // Top Header Box + Right-side QR / Code 128 Barcode (29 mm tall).
  static const LayoutRectMm headerBoxRectMm = LayoutRectMm(10.0, 10.0, 190.0, 29.0);
  static const LayoutRectMm qrCodeRectMm = LayoutRectMm(171.0, 12.5, 24.0, 24.0);
  static const LayoutRectMm code128RectMm = LayoutRectMm(138.5, 17.0, 56.0, 15.0);

  // Row-wise Metadata Section (full 190 mm width, no Roll No bubble matrix):
  // Row 1: Student Details (Name, Roll No/PIN, Year, Branch, Section, Subject, Max Marks, Date)
  // Row 2: Instructions (full width, large readable text + reference filling methods diagram)
  // Row 3: Signatures (Candidate Sign + Invigilator Sign side by side)
  static const LayoutRectMm studentDetailsRectMm = LayoutRectMm(10.0, 40.5, 190.0, 22.0);
  static const LayoutRectMm photoRectMm = LayoutRectMm(181.5, 42.0, 16.5, 19.0);
  static const LayoutRectMm instructionsRectMm = LayoutRectMm(10.0, 63.5, 190.0, 23.5);
  static const LayoutRectMm candidateSignRectMm = LayoutRectMm(10.0, 88.0, 95.0, 10.0);
  static const LayoutRectMm invigilatorSignRectMm = LayoutRectMm(105.0, 88.0, 95.0, 10.0);

  // Set bubbles strip (when setCount > 0).
  static const LayoutRectMm setBarRectMm = LayoutRectMm(10.0, 99.2, 190.0, 5.8);
  static const LayoutRectMm setLabelRectMm = LayoutRectMm(12.5, 100.1, 13.0, 4.0);
  static const double setBubbleY = 102.1;
  static const List<double> setBubbleXs = [38.0, 50.0, 62.0, 74.0];
  static const double setBubbleDiameterMm = 3.8;

  // Clean footer below outerFrameRectMm.
  static const LayoutRectMm footerRectMm = LayoutRectMm(10.0, 287.5, 190.0, 6.5);

  static const List<String> optionLabels = ['A', 'B', 'C', 'D', 'E'];
  static const List<String> setLabels = ['A', 'B', 'C', 'D'];

  /// All 1–200 questions fit on 1 classic A4 OMR sheet.
  int get pageCount => 1;

  LayoutRectMm get headerTextRectMm => codeType == SheetCodeType.code128
      ? const LayoutRectMm(12.0, 11.5, 124.0, 26.0)
      : const LayoutRectMm(34.0, 11.5, 134.0, 26.0);

  LayoutRectMm get studentTextRectMm => includePhoto
      ? const LayoutRectMm(12.0, 41.5, 167.5, 20.0)
      : const LayoutRectMm(12.0, 41.5, 186.0, 20.0);

  LayoutRectMm get codeRectMm =>
      codeType == SheetCodeType.code128 ? code128RectMm : qrCodeRectMm;

  double get questionGridTopMm => setCount > 0 ? 106.2 : 99.5;
  double get questionGridBottomMm => 286.0;

  LayoutRectMm get questionGridRectMm => LayoutRectMm(
        10.0,
        questionGridTopMm,
        190.0,
        questionGridBottomMm - questionGridTopMm,
      );

  double mmToWarpedPxX(double xMm) => xMm * warpedWidthPx / pageWidthMm;
  double mmToWarpedPxY(double yMm) => yMm * warpedHeightPx / pageHeightMm;

  double get pxPerMmX => warpedWidthPx / pageWidthMm;
  double get pxPerMmY => warpedHeightPx / pageHeightMm;
  double get pxPerMmAverage => (pxPerMmX + pxPerMmY) / 2.0;

  LayoutPoint mmToWarpedPx(LayoutPoint pt) =>
      LayoutPoint(mmToWarpedPxX(pt.x), mmToWarpedPxY(pt.y));

  LayoutPoint warpedPxToMm(double xPx, double yPx) => LayoutPoint(
        xPx * pageWidthMm / warpedWidthPx,
        yPx * pageHeightMm / warpedHeightPx,
      );

  double get _optionHeaderY => questionGridTopMm + 4.0;
  double get _firstQuestionY => questionGridTopMm + 9.2;
  double get _usableVerticalSpanMm => 281.5 - _firstQuestionY;

  _GridGeometry get _grid {
    final span = _usableVerticalSpanMm;

    if (questionCount <= 50) {
      const groupGap = 12.0;
      return _GridGeometry(
        columns: 5,
        rowsPerCol: 10,
        groupEvery: 5,
        bubbleDiameterMm: 4.6,
        rowStepMm: (span - groupGap) / 9,
        groupGapMm: groupGap,
      );
    } else if (questionCount <= 60) {
      const groupGap = 6.5;
      return _GridGeometry(
        columns: 4,
        rowsPerCol: 15,
        groupEvery: 5,
        bubbleDiameterMm: 4.5,
        rowStepMm: (span - (groupGap * 2)) / 14,
        groupGapMm: groupGap,
      );
    } else if (questionCount <= 75) {
      const groupGap = 6.5;
      return _GridGeometry(
        columns: 5,
        rowsPerCol: 15,
        groupEvery: 5,
        bubbleDiameterMm: 4.3,
        rowStepMm: (span - (groupGap * 2)) / 14,
        groupGapMm: groupGap,
      );
    } else if (questionCount <= 90) {
      return _GridGeometry(
        columns: 6,
        rowsPerCol: 15,
        groupEvery: 0,
        bubbleDiameterMm: 3.7,
        rowStepMm: span / 14,
        groupGapMm: 0.0,
      );
    } else if (questionCount <= 100) {
      const groupGap = 4.5;
      return _GridGeometry(
        columns: 5,
        rowsPerCol: 20,
        groupEvery: 5,
        bubbleDiameterMm: 4.0,
        rowStepMm: (span - (groupGap * 3)) / 19,
        groupGapMm: groupGap,
      );
    } else if (questionCount <= 120) {
      const groupGap = 4.5;
      return _GridGeometry(
        columns: 6,
        rowsPerCol: 20,
        groupEvery: 5,
        bubbleDiameterMm: 3.6,
        rowStepMm: (span - (groupGap * 3)) / 19,
        groupGapMm: groupGap,
      );
    } else if (questionCount <= 150) {
      const groupGap = 2.8;
      return _GridGeometry(
        columns: 6,
        rowsPerCol: 25,
        groupEvery: 5,
        bubbleDiameterMm: 3.4,
        rowStepMm: (span - (groupGap * 4)) / 24,
        groupGapMm: groupGap,
      );
    } else if (questionCount <= 180) {
      const groupGap = 2.0;
      return _GridGeometry(
        columns: 6,
        rowsPerCol: 30,
        groupEvery: 5,
        bubbleDiameterMm: 3.3,
        rowStepMm: (span - (groupGap * 5)) / 29,
        groupGapMm: groupGap,
      );
    } else {
      return _GridGeometry(
        columns: 4,
        rowsPerCol: 50,
        groupEvery: 0,
        bubbleDiameterMm: 2.9,
        rowStepMm: span / 49,
        groupGapMm: 0.0,
      );
    }
  }

  /// Active column count for the configured [questionCount].
  int get activeColumns => _grid.columns;
  int get rowsPerColumn => _grid.rowsPerCol;
  int get groupEveryRows => _grid.groupEvery;

  double get _colInnerLeft => 12.5;
  double get _colWidthMm => 185.0 / _grid.columns;
  double get _labelWidthMm => _grid.columns == 6 ? 5.6 : 6.8;
  double get _firstOptionOffsetMm => _labelWidthMm + 2.4;

  double get _optionStepMm {
    final maxAllowedSpan =
        _colWidthMm - _firstOptionOffsetMm - (_grid.bubbleDiameterMm / 2.0) - 1.2;
    final desired = _grid.columns == 6 ? 4.5 : (_grid.columns == 5 ? 5.6 : 6.6);
    final divisor = (optionCount - 1).clamp(1, 4);
    final maxStep = maxAllowedSpan / divisor;
    return desired < maxStep ? desired : maxStep;
  }

  /// Set bubbles for the sheet (empty when [setCount] == 0).
  List<SetBubbleSpec> get setBubbles {
    if (setCount == 0) return const [];
    const r = setBubbleDiameterMm / 2.0;
    return List.generate(setCount, (i) {
      final cx = setBubbleXs[i];
      final bubble = BubbleSpec(
        index: i,
        label: setLabels[i],
        centerMm: LayoutPoint(cx, setBubbleY),
        diameterMm: setBubbleDiameterMm,
      );
      final labelRect = LayoutRectMm(
        cx - r - 3.6,
        setBubbleY - 1.8,
        2.4,
        3.6,
      );
      return SetBubbleSpec(
        setIndex: i,
        letter: setLabels[i],
        labelRectMm: labelRect,
        bubble: bubble,
      );
    });
  }

  /// Question rows for [page] (1).
  List<QuestionBubbleRow> questionsForPage(int page) {
    if (page != 1) return const [];
    final g = _grid;
    final rows = <QuestionBubbleRow>[];

    for (var q = 1; q <= questionCount; q++) {
      final idx = q - 1;
      final colIdx = idx ~/ g.rowsPerCol;
      final rowIdx = idx % g.rowsPerCol;
      final colX = _colInnerLeft + colIdx * _colWidthMm;
      final groupBreaks = g.groupEvery > 0 ? (rowIdx ~/ g.groupEvery) : 0;
      final qY = _firstQuestionY + rowIdx * g.rowStepMm + groupBreaks * g.groupGapMm;

      final labelRect = LayoutRectMm(
        colX,
        qY - (g.bubbleDiameterMm / 2.0),
        _labelWidthMm,
        g.bubbleDiameterMm,
      );

      final bubbles = List.generate(optionCount, (optIndex) {
        final optX = colX + _firstOptionOffsetMm + optIndex * _optionStepMm;
        return BubbleSpec(
          index: optIndex,
          label: optionLabels[optIndex],
          centerMm: LayoutPoint(optX, qY),
          diameterMm: g.bubbleDiameterMm,
        );
      });

      rows.add(
        QuestionBubbleRow(
          questionNumber: q,
          page: 1,
          columnIndex: colIdx,
          rowIndex: rowIdx,
          labelRectMm: labelRect,
          bubbles: bubbles,
        ),
      );
    }
    return rows;
  }

  /// Column header letter boxes for active columns.
  List<({int columnIndex, int optionIndex, String letter, LayoutRectMm rectMm})>
      optionHeaderRectsForPage(int page) {
    final questions = questionsForPage(page);
    if (questions.isEmpty) return const [];
    final usedColumns = questions.map((q) => q.columnIndex).toSet().toList()..sort();
    final result =
        <({int columnIndex, int optionIndex, String letter, LayoutRectMm rectMm})>[];
    for (final colIndex in usedColumns) {
      final colX = _colInnerLeft + colIndex * _colWidthMm;
      for (var optIndex = 0; optIndex < optionCount; optIndex++) {
        final cx = colX + _firstOptionOffsetMm + optIndex * _optionStepMm;
        result.add((
          columnIndex: colIndex,
          optionIndex: optIndex,
          letter: optionLabels[optIndex],
          rectMm: LayoutRectMm(cx - 1.4, _optionHeaderY - 1.6, 2.8, 3.2),
        ));
      }
    }
    return result;
  }

  /// Validates that all layout regions for [page] stay within A4 bounds
  /// and no two distinct elements overlap.
  List<String> validateGeometry({int page = 1}) {
    final errors = <String>[];
    final items = <({String name, LayoutRectMm rect})>[];

    if (!outerFrameRectMm.isInsidePage(pageWidthMm, pageHeightMm)) {
      errors.add('outerFrameRectMm out of page bounds: $outerFrameRectMm');
    }

    items.add((name: 'header_text', rect: headerTextRectMm));
    items.add((name: 'code', rect: codeRectMm));
    items.add((name: 'student_text', rect: studentTextRectMm));
    if (includePhoto) {
      items.add((name: 'photo', rect: photoRectMm));
    }
    items.add((name: 'instructions', rect: instructionsRectMm));
    items.add((name: 'candidate_sign', rect: candidateSignRectMm));
    items.add((name: 'invigilator_sign', rect: invigilatorSignRectMm));

    if (setCount > 0) {
      items.add((name: 'set_label', rect: setLabelRectMm));
      for (final sb in setBubbles) {
        items.add((name: 'set_letter_${sb.letter}', rect: sb.labelRectMm));
        items.add((name: 'set_bubble_${sb.letter}', rect: sb.bubble.boundingBoxMm));
      }
    }

    for (final h in optionHeaderRectsForPage(page)) {
      items.add((
        name: 'opt_header_c${h.columnIndex}_${h.letter}',
        rect: h.rectMm,
      ));
    }

    for (final q in questionsForPage(page)) {
      items.add((name: 'q_label_${q.questionNumber}', rect: q.labelRectMm));
      for (final b in q.bubbles) {
        items.add((
          name: 'q_bubble_${q.questionNumber}_${b.label}',
          rect: b.boundingBoxMm,
        ));
      }
    }

    items.add((name: 'footer', rect: footerRectMm));

    for (final item in items) {
      if (!item.rect.isInsidePage(pageWidthMm, pageHeightMm)) {
        errors.add('${item.name} out of page bounds: ${item.rect}');
      }
    }

    for (var i = 0; i < items.length; i++) {
      for (var j = i + 1; j < items.length; j++) {
        if (items[i].rect.overlaps(items[j].rect)) {
          errors.add(
            '${items[i].name} (${items[i].rect}) overlaps ${items[j].name} (${items[j].rect})',
          );
        }
      }
    }

    return errors;
  }
}
