import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/constants/app_constants.dart';
import '../../../core/layout/sheet_layout.dart';
import '../../../core/utils/code_codec.dart';
import '../../../core/utils/isolate_runner.dart';
import '../../../core/utils/money_marks.dart';

/// Input metadata for rendering a student (or spare) OMR sheet into PDF.
class SheetStudentRenderData {
  const SheetStudentRenderData({
    required this.studentCode,
    required this.isSpare,
    required this.pin,
    required this.name,
    required this.year,
    required this.branch,
    required this.classSection,
    this.room = '',
    this.photoBytes,
  });

  final String studentCode;
  final bool isSpare;
  final String pin;
  final String name;
  final String year;
  final String branch;
  final String classSection;
  final String room;
  final Uint8List? photoBytes;
}

class SheetExamRenderData {
  const SheetExamRenderData({
    required this.examCode,
    required this.examName,
    required this.examType,
    required this.subject,
    required this.examDate,
    required this.maxMarksHundredths,
    required this.collegeName,
    required this.collegeAddress,
    this.collegeLogoBytes,
  });

  final String examCode;
  final String examName;
  final String examType;
  final String subject;
  final DateTime examDate;
  final int maxMarksHundredths;
  final String collegeName;
  final String collegeAddress;
  final Uint8List? collegeLogoBytes;
}

class SheetPdfFontBundle {
  const SheetPdfFontBundle({
    required this.regularTtf,
    required this.boldTtf,
    this.fillingMethodsPng,
  });

  final Uint8List regularTtf;
  final Uint8List boldTtf;
  final Uint8List? fillingMethodsPng;
}

/// Generates A4 OMR PDFs in classic red/light-pink + black ink reading all
/// coordinates strictly from [SheetLayout].
class SheetPdfGenerator {
  SheetPdfGenerator._();

  static const double _ptPerMm = PdfPageFormat.mm;

  // Classic light-pink / rose-red OMR form ink + crisp black for text/codes.
  static const PdfColor _omrPinkStroke = PdfColor.fromInt(0xFFD6456B);
  static const PdfColor _omrPinkAccent = PdfColor.fromInt(0xFFB82954);
  static const PdfColor _omrPinkSoftLine = PdfColor.fromInt(0xFFE68AA4);
  static const PdfColor _omrPinkBubbleText = PdfColor.fromInt(0xFFDF7593);
  static const PdfColor _omrPinkTint = PdfColor.fromInt(0xFFFFF4F6);

  /// Generates a PDF for [students] (including any spare sheets).
  /// Runs inside a background isolate via [IsolateRunner.run] when [runInIsolate] is true.
  static Future<Uint8List> generatePdf({
    required SheetLayout layout,
    required SheetExamRenderData exam,
    required List<SheetStudentRenderData> students,
    required SheetPdfFontBundle fonts,
    bool runInIsolate = true,
    void Function(int completed, int total)? onProgress,
  }) async {
    if (!runInIsolate) {
      return _buildDocumentAsync(
        layout: layout,
        exam: exam,
        students: students,
        fonts: fonts,
        onProgress: onProgress,
      );
    }

    if (onProgress == null) {
      return IsolateRunner.run(
        () => _buildDocumentAsync(
          layout: layout,
          exam: exam,
          students: students,
          fonts: fonts,
        ),
      );
    }

    return IsolateRunner.runWithProgress<
        ({
          SheetLayout layout,
          SheetExamRenderData exam,
          List<SheetStudentRenderData> students,
          SheetPdfFontBundle fonts,
        }),
        Uint8List>(
      args: (
        layout: layout,
        exam: exam,
        students: students,
        fonts: fonts,
      ),
      task: (args, reportProgress) => _buildDocumentAsync(
        layout: args.layout,
        exam: args.exam,
        students: args.students,
        fonts: args.fonts,
        onProgress: reportProgress,
      ),
      onProgress: onProgress,
    );
  }

  /// Generates separate PDFs grouped by student branch + section (with spares last).
  static Future<Map<String, Uint8List>> generateSplitBySection({
    required SheetLayout layout,
    required SheetExamRenderData exam,
    required List<SheetStudentRenderData> students,
    required SheetPdfFontBundle fonts,
    void Function(int completed, int total)? onProgress,
  }) async {
    final groups = <String, List<SheetStudentRenderData>>{};
    for (final s in students) {
      final key = s.isSpare
          ? 'Spare_Sheets'
          : [
              if (s.year.isNotEmpty) 'Y${s.year}',
              if (s.branch.isNotEmpty) s.branch,
              if (s.classSection.isNotEmpty) 'Sec_${s.classSection}',
            ].join('_');
      final groupKey = key.isEmpty
          ? 'General'
          : key.replaceAll(RegExp(r'[^A-Za-z0-9_\-]'), '_');
      groups.putIfAbsent(groupKey, () => []).add(s);
    }

    final output = <String, Uint8List>{};
    var processed = 0;
    final total = students.length;

    for (final entry in groups.entries) {
      final bytes = await generatePdf(
        layout: layout,
        exam: exam,
        students: entry.value,
        fonts: fonts,
        runInIsolate: true,
        onProgress: onProgress == null
            ? null
            : (done, _) => onProgress(processed + done, total),
      );
      processed += entry.value.length;
      output[entry.key] = bytes;
    }
    return output;
  }

  static Future<Uint8List> _buildDocumentAsync({
    required SheetLayout layout,
    required SheetExamRenderData exam,
    required List<SheetStudentRenderData> students,
    required SheetPdfFontBundle fonts,
    void Function(int completed, int total)? onProgress,
  }) async {
    final regularFont = pw.Font.ttf(ByteData.sublistView(fonts.regularTtf));
    final boldFont = pw.Font.ttf(ByteData.sublistView(fonts.boldTtf));

    final doc = pw.Document(
      theme: pw.ThemeData.withFont(
        base: regularFont,
        bold: boldFont,
      ),
    );

    final logoImage =
        exam.collegeLogoBytes != null && exam.collegeLogoBytes!.isNotEmpty
            ? _tryDecodePdfImage(exam.collegeLogoBytes!)
            : null;

    for (var idx = 0; idx < students.length; idx++) {
      final student = students[idx];
      final studentPhoto = (layout.includePhoto &&
              !student.isSpare &&
              student.photoBytes != null &&
              student.photoBytes!.isNotEmpty)
          ? _tryDecodePdfImage(student.photoBytes!)
          : null;

      for (var pageNum = 1; pageNum <= layout.pageCount; pageNum++) {
        doc.addPage(
          pw.Page(
            pageFormat: PdfPageFormat.a4,
            margin: pw.EdgeInsets.zero,
            build: (context) => _buildPage(
              layout: layout,
              exam: exam,
              student: student,
              pageNum: pageNum,
              logoImage: logoImage,
              studentPhoto: studentPhoto,
            ),
          ),
        );
      }

      if (onProgress != null) {
        onProgress(idx + 1, students.length);
      }
    }

    return doc.save();
  }

  static pw.ImageProvider? _tryDecodePdfImage(Uint8List bytes) {
    try {
      return pw.MemoryImage(bytes);
    } catch (_) {
      return null;
    }
  }

  static pw.Widget _buildPage({
    required SheetLayout layout,
    required SheetExamRenderData exam,
    required SheetStudentRenderData student,
    required int pageNum,
    required pw.ImageProvider? logoImage,
    required pw.ImageProvider? studentPhoto,
  }) {
    final codeString = CodeCodec.encode(
      examCode: exam.examCode,
      studentCode: student.studentCode,
      page: pageNum,
    );
    final dateHeaderStr = DateFormat('dd MMM yyyy').format(exam.examDate);
    final maxMarksStr = MarksUtils.formatHundredths(exam.maxMarksHundredths);

    final children = <pw.Widget>[];

    // 0. Clean single-line outer frame around the entire sheet (no double borders!).
    final outer = SheetLayout.outerFrameRectMm;
    children.add(
      pw.Positioned(
        left: outer.left * _ptPerMm,
        top: outer.top * _ptPerMm,
        child: pw.Container(
          width: outer.width * _ptPerMm,
          height: outer.height * _ptPerMm,
          decoration: pw.BoxDecoration(
            color: PdfColors.white,
            border: pw.Border.all(color: _omrPinkStroke, width: 0.85),
          ),
        ),
      ),
    );

    // 1. Header separator line (single crisp pink line at bottom of header) + Logo & Exam Title.
    final headerBox = SheetLayout.headerBoxRectMm;
    children.add(
      pw.Positioned(
        left: headerBox.left * _ptPerMm,
        top: headerBox.top * _ptPerMm,
        child: pw.Container(
          width: headerBox.width * _ptPerMm,
          height: headerBox.height * _ptPerMm,
          decoration: const pw.BoxDecoration(
            border: pw.Border(
              bottom: pw.BorderSide(color: _omrPinkStroke, width: 0.75),
            ),
          ),
        ),
      ),
    );

    final headerText = layout.headerTextRectMm;
    children.add(
      pw.Positioned(
        left: headerText.left * _ptPerMm,
        top: headerText.top * _ptPerMm,
        child: pw.Container(
          width: headerText.width * _ptPerMm,
          height: headerText.height * _ptPerMm,
          padding: pw.EdgeInsets.symmetric(horizontal: 1.5 * _ptPerMm),
          child: pw.Column(
            mainAxisAlignment: pw.MainAxisAlignment.center,
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            children: [
              if (logoImage != null)
                pw.Expanded(
                  child: pw.Center(
                    child: pw.Image(logoImage, fit: pw.BoxFit.contain),
                  ),
                )
              else ...[
                pw.FittedBox(
                  fit: pw.BoxFit.scaleDown,
                  alignment: pw.Alignment.center,
                  child: pw.Text(
                    exam.collegeName.toUpperCase(),
                    style: pw.TextStyle(
                      fontSize: 16.0,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.black,
                    ),
                  ),
                ),
                if (exam.collegeAddress.trim().isNotEmpty)
                  pw.FittedBox(
                    fit: pw.BoxFit.scaleDown,
                    alignment: pw.Alignment.center,
                    child: pw.Text(
                      exam.collegeAddress.toUpperCase(),
                      maxLines: 1,
                      style: const pw.TextStyle(
                        fontSize: 7.5,
                        color: PdfColor.fromInt(0xFF333333),
                      ),
                    ),
                  ),
              ],
              pw.SizedBox(height: 1.2 * _ptPerMm),
              pw.FittedBox(
                fit: pw.BoxFit.scaleDown,
                alignment: pw.Alignment.center,
                child: pw.Text(
                  '${exam.examName.toUpperCase()}  (${exam.examType.toUpperCase()})',
                  style: pw.TextStyle(
                    fontSize: 9.5,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.black,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    // 3. QR or Code 128 on the RIGHT side of the college name box.
    final codeRect = layout.codeRectMm;
    children.add(
      pw.Positioned(
        left: codeRect.left * _ptPerMm,
        top: codeRect.top * _ptPerMm,
        child: pw.Container(
          width: codeRect.width * _ptPerMm,
          height: codeRect.height * _ptPerMm,
          color: PdfColors.white,
          padding: pw.EdgeInsets.all(0.5 * _ptPerMm),
          child: pw.BarcodeWidget(
            barcode: layout.codeType == SheetCodeType.code128
                ? pw.Barcode.code128(escapes: false)
                : pw.Barcode.qrCode(
                    errorCorrectLevel: pw.BarcodeQRCorrectionLevel.medium,
                  ),
            data: codeString,
            drawText: false,
            color: PdfColors.black,
            backgroundColor: PdfColors.white,
          ),
        ),
      ),
    );

    // 4. Row 1: Full-width Student Details (single bottom divider, CAPITAL LETTERS).
    final detailsBox = SheetLayout.studentDetailsRectMm;
    children.add(
      pw.Positioned(
        left: detailsBox.left * _ptPerMm,
        top: detailsBox.top * _ptPerMm,
        child: pw.Container(
          width: detailsBox.width * _ptPerMm,
          height: detailsBox.height * _ptPerMm,
          decoration: const pw.BoxDecoration(
            border: pw.Border(
              bottom: pw.BorderSide(color: _omrPinkStroke, width: 0.75),
            ),
          ),
        ),
      ),
    );

    final studentText = layout.studentTextRectMm;
    children.add(
      pw.Positioned(
        left: studentText.left * _ptPerMm,
        top: studentText.top * _ptPerMm,
        child: pw.Container(
          width: studentText.width * _ptPerMm,
          height: studentText.height * _ptPerMm,
          padding: pw.EdgeInsets.symmetric(
            horizontal: 2.0 * _ptPerMm,
            vertical: 1.0 * _ptPerMm,
          ),
          child: student.isSpare
              ? _buildSpareStudentDetails(
                  subject: exam.subject,
                  maxMarksStr: maxMarksStr,
                  dateStr: dateHeaderStr,
                )
              : _buildAssignedStudentDetails(
                  student,
                  subject: exam.subject,
                  maxMarksStr: maxMarksStr,
                  dateStr: dateHeaderStr,
                ),
        ),
      ),
    );

    if (layout.includePhoto) {
      final photoRect = SheetLayout.photoRectMm;
      children.add(
        pw.Positioned(
          left: photoRect.left * _ptPerMm,
          top: photoRect.top * _ptPerMm,
          child: pw.Container(
            width: photoRect.width * _ptPerMm,
            height: photoRect.height * _ptPerMm,
            decoration: pw.BoxDecoration(
              color: PdfColors.white,
              border: pw.Border.all(color: _omrPinkStroke, width: 0.6),
            ),
            child: studentPhoto != null
                ? pw.Image(studentPhoto, fit: pw.BoxFit.cover)
                : pw.Center(
                    child: pw.Text(
                      student.isSpare ? 'PHOTO' : 'NO\nPHOTO',
                      textAlign: pw.TextAlign.center,
                      style: const pw.TextStyle(
                        fontSize: 6.0,
                        color: _omrPinkAccent,
                      ),
                    ),
                  ),
          ),
        ),
      );
    }

    // 5. Row 2: Full-width Instructions Box (expanded readable text, no wrong/right icons).
    children.add(_buildInstructionsBox());

    // 6. Row 3: Full-width Signatures Row (single bottom divider + middle vertical divider).
    children.add(
      _buildSignatureBox(
        SheetLayout.candidateSignRectMm,
        'CANDIDATE SIGN',
        hasRightDivider: true,
      ),
    );
    children.add(
      _buildSignatureBox(
        SheetLayout.invigilatorSignRectMm,
        'INVIGILATOR SIGN',
        hasRightDivider: false,
      ),
    );

    // 7. Optional Set Bubbles Bar (A-D) with single bottom divider.
    if (layout.setCount > 0) {
      final bar = SheetLayout.setBarRectMm;
      children.add(
        pw.Positioned(
          left: bar.left * _ptPerMm,
          top: bar.top * _ptPerMm,
          child: pw.Container(
            width: bar.width * _ptPerMm,
            height: bar.height * _ptPerMm,
            decoration: const pw.BoxDecoration(
              color: _omrPinkTint,
              border: pw.Border(
                bottom: pw.BorderSide(color: _omrPinkStroke, width: 0.75),
              ),
            ),
          ),
        ),
      );

      final sl = SheetLayout.setLabelRectMm;
      children.add(
        pw.Positioned(
          left: sl.left * _ptPerMm,
          top: sl.top * _ptPerMm,
          child: pw.Container(
            width: sl.width * _ptPerMm,
            height: sl.height * _ptPerMm,
            alignment: pw.Alignment.centerLeft,
            child: pw.Text(
              'SET:',
              style: pw.TextStyle(
                fontSize: 7.5,
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.black,
              ),
            ),
          ),
        ),
      );

      for (final sb in layout.setBubbles) {
        children.add(
          pw.Positioned(
            left: sb.labelRectMm.left * _ptPerMm,
            top: sb.labelRectMm.top * _ptPerMm,
            child: pw.Container(
              width: sb.labelRectMm.width * _ptPerMm,
              height: sb.labelRectMm.height * _ptPerMm,
              alignment: pw.Alignment.centerRight,
              child: pw.Text(
                sb.letter,
                style: pw.TextStyle(
                  fontSize: 7.5,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColors.black,
                ),
              ),
            ),
          ),
        );
        children.add(_buildEmptyBubble(sb.bubble));
      }
    }

    // 8. Main Question Grid (enclosed cleanly by outerFrameRectMm — no duplicate border!).

    final headerFontSize = layout.activeColumns >= 6
        ? 7.2
        : (layout.questionCount > 180 ? 7.4 : 8.2);
    for (final headerLetter in layout.optionHeaderRectsForPage(pageNum)) {
      children.add(
        pw.Positioned(
          left: headerLetter.rectMm.left * _ptPerMm,
          top: headerLetter.rectMm.top * _ptPerMm,
          child: pw.Container(
            width: headerLetter.rectMm.width * _ptPerMm,
            height: headerLetter.rectMm.height * _ptPerMm,
            alignment: pw.Alignment.center,
            child: pw.Text(
              headerLetter.letter,
              style: pw.TextStyle(
                fontSize: headerFontSize,
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.black,
              ),
            ),
          ),
        ),
      );
    }

    final qFontSize = layout.questionCount > 180
        ? 6.2
        : (layout.questionCount > 120 ? 6.8 : 7.6);
    for (final row in layout.questionsForPage(pageNum)) {
      children.add(
        pw.Positioned(
          left: row.labelRectMm.left * _ptPerMm,
          top: row.labelRectMm.top * _ptPerMm,
          child: pw.Container(
            width: row.labelRectMm.width * _ptPerMm,
            height: row.labelRectMm.height * _ptPerMm,
            alignment: pw.Alignment.centerRight,
            child: pw.FittedBox(
              fit: pw.BoxFit.scaleDown,
              alignment: pw.Alignment.centerRight,
              child: pw.Text(
                '${row.questionNumber}',
                style: pw.TextStyle(
                  fontSize: qFontSize,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColors.black,
                ),
              ),
            ),
          ),
        ),
      );

      for (final bubble in row.bubbles) {
        children.add(_buildEmptyBubble(bubble, innerLabel: bubble.label));
      }
    }

    // 10. Footer Banner in Classic Rose-Pink Ink (between BL & BR markers).
    final footer = SheetLayout.footerRectMm;
    children.add(
      pw.Positioned(
        left: footer.left * _ptPerMm,
        top: footer.top * _ptPerMm,
        child: pw.Container(
          width: footer.width * _ptPerMm,
          height: footer.height * _ptPerMm,
          alignment: pw.Alignment.center,
          child: pw.FittedBox(
            fit: pw.BoxFit.scaleDown,
            child: pw.Text(
              '${exam.collegeName.toUpperCase()}   •   OMR ANSWER SHEET (${layout.questionCount} QUESTIONS)',
              style: pw.TextStyle(
                fontSize: 8.0,
                fontWeight: pw.FontWeight.bold,
                color: _omrPinkAccent,
              ),
            ),
          ),
        ),
      ),
    );

    return pw.Container(
      width: SheetLayout.pageWidthMm * _ptPerMm,
      height: SheetLayout.pageHeightMm * _ptPerMm,
      color: PdfColors.white,
      child: pw.Stack(children: children),
    );
  }

  static pw.Widget _buildAssignedStudentDetails(
    SheetStudentRenderData s, {
    required String subject,
    required String maxMarksStr,
    required String dateStr,
  }) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      mainAxisAlignment: pw.MainAxisAlignment.spaceEvenly,
      children: [
        pw.Row(
          children: [
            pw.Expanded(
              flex: 3,
              child: _buildFieldCell(
                label: 'NAME',
                value: s.name.toUpperCase(),
                boldValue: true,
              ),
            ),
            pw.SizedBox(width: 4 * _ptPerMm),
            pw.Expanded(
              flex: 2,
              child: _buildFieldCell(
                label: 'ROLL NO / PIN',
                value: s.pin.toUpperCase(),
                boldValue: true,
              ),
            ),
          ],
        ),
        pw.Row(
          children: [
            pw.Expanded(
              child: _buildFieldCell(label: 'YEAR', value: s.year.toUpperCase()),
            ),
            pw.SizedBox(width: 4 * _ptPerMm),
            pw.Expanded(
              child: _buildFieldCell(label: 'BRANCH', value: s.branch.toUpperCase()),
            ),
            pw.SizedBox(width: 4 * _ptPerMm),
            pw.Expanded(
              child: _buildFieldCell(
                label: 'SECTION',
                value: s.classSection.toUpperCase(),
              ),
            ),
            if (s.room.isNotEmpty) ...[
              pw.SizedBox(width: 4 * _ptPerMm),
              pw.Expanded(
                child: _buildFieldCell(label: 'ROOM', value: s.room.toUpperCase()),
              ),
            ],
          ],
        ),
        pw.Row(
          children: [
            pw.Expanded(
              flex: 2,
              child: _buildFieldCell(
                label: 'SUBJECT',
                value: subject.toUpperCase(),
              ),
            ),
            pw.SizedBox(width: 4 * _ptPerMm),
            pw.Expanded(
              child: _buildFieldCell(label: 'MAX MARKS', value: maxMarksStr),
            ),
            pw.SizedBox(width: 4 * _ptPerMm),
            pw.Expanded(
              child: _buildFieldCell(label: 'DATE', value: dateStr.toUpperCase()),
            ),
          ],
        ),
      ],
    );
  }

  static pw.Widget _buildSpareStudentDetails({
    required String subject,
    required String maxMarksStr,
    required String dateStr,
  }) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      mainAxisAlignment: pw.MainAxisAlignment.spaceEvenly,
      children: [
        pw.Row(
          children: [
            pw.Expanded(
              flex: 3,
              child: _buildFieldCell(label: 'NAME', value: ''),
            ),
            pw.SizedBox(width: 4 * _ptPerMm),
            pw.Expanded(
              flex: 2,
              child: _buildFieldCell(label: 'ROLL NO / PIN', value: ''),
            ),
          ],
        ),
        pw.Row(
          children: [
            pw.Expanded(child: _buildFieldCell(label: 'YEAR', value: '')),
            pw.SizedBox(width: 4 * _ptPerMm),
            pw.Expanded(child: _buildFieldCell(label: 'BRANCH', value: '')),
            pw.SizedBox(width: 4 * _ptPerMm),
            pw.Expanded(child: _buildFieldCell(label: 'SECTION', value: '')),
          ],
        ),
        pw.Row(
          children: [
            pw.Expanded(
              flex: 2,
              child: _buildFieldCell(
                label: 'SUBJECT',
                value: subject.toUpperCase(),
              ),
            ),
            pw.SizedBox(width: 4 * _ptPerMm),
            pw.Expanded(
              child: _buildFieldCell(label: 'MAX MARKS', value: maxMarksStr),
            ),
            pw.SizedBox(width: 4 * _ptPerMm),
            pw.Expanded(
              child: _buildFieldCell(label: 'DATE', value: dateStr.toUpperCase()),
            ),
          ],
        ),
      ],
    );
  }

  static pw.Widget _buildFieldCell({
    required String label,
    required String value,
    bool boldValue = false,
  }) {
    final trimmed = value.trim();
    return pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      children: [
        pw.Text(
          '$label: ',
          style: pw.TextStyle(
            fontSize: 8.2,
            fontWeight: pw.FontWeight.bold,
            color: PdfColors.black,
          ),
        ),
        pw.Expanded(
          child: pw.Container(
            height: 4.5 * _ptPerMm,
            alignment: pw.Alignment.centerLeft,
            decoration: const pw.BoxDecoration(
              border: pw.Border(
                bottom: pw.BorderSide(
                  color: _omrPinkSoftLine,
                  width: 0.45,
                  style: pw.BorderStyle.dotted,
                ),
              ),
            ),
            child: trimmed.isEmpty
                ? null
                : pw.FittedBox(
                    fit: pw.BoxFit.scaleDown,
                    alignment: pw.Alignment.centerLeft,
                    child: pw.Text(
                      trimmed,
                      style: pw.TextStyle(
                        fontSize: 8.6,
                        fontWeight:
                            boldValue ? pw.FontWeight.bold : pw.FontWeight.normal,
                        color: PdfColors.black,
                      ),
                    ),
                  ),
          ),
        ),
      ],
    );
  }

  static pw.Widget _buildSignatureBox(
    LayoutRectMm rect,
    String label, {
    required bool hasRightDivider,
  }) {
    return pw.Positioned(
      left: rect.left * _ptPerMm,
      top: rect.top * _ptPerMm,
      child: pw.Container(
        width: rect.width * _ptPerMm,
        height: rect.height * _ptPerMm,
        decoration: pw.BoxDecoration(
          border: pw.Border(
            bottom: const pw.BorderSide(color: _omrPinkStroke, width: 0.75),
            right: hasRightDivider
                ? const pw.BorderSide(color: _omrPinkStroke, width: 0.75)
                : pw.BorderSide.none,
          ),
        ),
        padding: pw.EdgeInsets.symmetric(
          horizontal: 3.0 * _ptPerMm,
          vertical: 1.5 * _ptPerMm,
        ),
        alignment: pw.Alignment.bottomLeft,
        child: pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: [
            pw.Text(
              '$label: ',
              style: pw.TextStyle(
                fontSize: 8.2,
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.black,
              ),
            ),
            pw.Expanded(
              child: pw.Container(
                height: 0.5,
                margin: pw.EdgeInsets.only(bottom: 0.5 * _ptPerMm),
                color: _omrPinkSoftLine,
              ),
            ),
          ],
        ),
      ),
    );
  }

  static pw.Widget _buildInstructionsBox() {
    final inst = SheetLayout.instructionsRectMm;
    return pw.Positioned(
      left: inst.left * _ptPerMm,
      top: inst.top * _ptPerMm,
      child: pw.Container(
        width: inst.width * _ptPerMm,
        height: inst.height * _ptPerMm,
        decoration: const pw.BoxDecoration(
          border: pw.Border(
            bottom: pw.BorderSide(color: _omrPinkStroke, width: 0.75),
          ),
        ),
        padding: pw.EdgeInsets.symmetric(
          horizontal: 4.0 * _ptPerMm,
          vertical: 1.5 * _ptPerMm,
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          mainAxisAlignment: pw.MainAxisAlignment.spaceEvenly,
          children: [
            pw.Text(
              'INSTRUCTIONS FOR FILLING THE SHEET',
              style: pw.TextStyle(
                fontSize: 8.0,
                fontWeight: pw.FontWeight.bold,
                letterSpacing: 0.35,
                color: PdfColors.black,
              ),
            ),
            ...[
              '1. Do not fold, crush, staple, or make any stray marks anywhere on this OMR answer sheet; keep all margins clean.',
              '2. Use only a blue or black ball point pen to darken circles completely and properly; pencil or gel pen is not allowed.',
              '3. Cutting, erasing, overwriting, half-marking, or using white correction fluid on marked circles is strictly prohibited.',
              '4. Mark only one circle per question, verify your Name, Roll No / PIN and Set before submitting, and print at 100% scale.',
            ].map(
              (line) => pw.FittedBox(
                fit: pw.BoxFit.scaleDown,
                alignment: pw.Alignment.centerLeft,
                child: pw.Text(
                  line,
                  maxLines: 1,
                  style: const pw.TextStyle(
                    fontSize: 7.4,
                    letterSpacing: 0.25,
                    color: PdfColors.black,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static pw.Widget _buildEmptyBubble(
    BubbleSpec bubble, {
    String? innerLabel,
  }) {
    final box = bubble.boundingBoxMm;
    return pw.Positioned(
      left: box.left * _ptPerMm,
      top: box.top * _ptPerMm,
      child: pw.Container(
        width: box.width * _ptPerMm,
        height: box.height * _ptPerMm,
        decoration: pw.BoxDecoration(
          shape: pw.BoxShape.circle,
          color: PdfColors.white,
          border: pw.Border.all(
            color: _omrPinkStroke,
            width: 0.27 * _ptPerMm,
          ),
        ),
        alignment: innerLabel == null ? null : pw.Alignment.center,
        child: innerLabel == null
            ? null
            : pw.Text(
                innerLabel,
                style: pw.TextStyle(
                  fontSize: (bubble.diameterMm * 1.25).clamp(3.6, 5.2),
                  fontWeight: pw.FontWeight.bold,
                  color: _omrPinkBubbleText,
                ),
              ),
      ),
    );
  }
}
