import 'dart:typed_data';

import 'package:csv/csv.dart';
import 'package:excel/excel.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/database/app_database.dart';
import '../../../core/utils/money_marks.dart';
import '../../sheets/domain/sheet_pdf_generator.dart';
import '../data/results_repository.dart';

class ResultsExporter {
  ResultsExporter._();

  static String toCsv(ExamResultsOverview overview) {
    final rows = <List<dynamic>>[
      [
        'Rank',
        'PIN',
        'Name',
        'Year',
        'Branch',
        'Section',
        'Correct',
        'Wrong',
        'Blank',
        'Cancelled',
        'Score',
        'MaxScore',
        'Status',
      ],
    ];

    for (final rr in overview.rankedResults) {
      rows.add([
        rr.rank,
        rr.examStudent.snapshotPin,
        rr.examStudent.snapshotName,
        rr.examStudent.snapshotYear,
        rr.examStudent.snapshotBranch,
        rr.examStudent.snapshotSection,
        rr.result.correct,
        rr.result.wrong,
        rr.result.blank,
        rr.result.cancelled,
        MarksUtils.formatHundredths(rr.result.score),
        MarksUtils.formatHundredths(rr.result.maxScore),
        overview.isApproved ? 'Approved' : 'Provisional',
      ]);
    }

    for (final abs in overview.absentStudents) {
      rows.add([
        '-',
        abs.snapshotPin,
        abs.snapshotName,
        abs.snapshotYear,
        abs.snapshotBranch,
        abs.snapshotSection,
        0,
        0,
        0,
        0,
        'AB',
        MarksUtils.formatHundredths(overview.maxPossibleHundredths),
        'Absent',
      ]);
    }

    return Csv().encode(rows);
  }

  static Uint8List toExcelBytes(ExamResultsOverview overview) {
    final wb = Excel.createExcel();
    final sheetName = wb.getDefaultSheet() ?? 'Results';
    final sheet = wb[sheetName];

    sheet.appendRow([
      TextCellValue('Rank'),
      TextCellValue('PIN'),
      TextCellValue('Name'),
      TextCellValue('Year'),
      TextCellValue('Branch'),
      TextCellValue('Section'),
      TextCellValue('Correct'),
      TextCellValue('Wrong'),
      TextCellValue('Blank'),
      TextCellValue('Cancelled'),
      TextCellValue('Score'),
      TextCellValue('Max Score'),
      TextCellValue('Status'),
    ]);

    for (final rr in overview.rankedResults) {
      sheet.appendRow([
        IntCellValue(rr.rank),
        TextCellValue(rr.examStudent.snapshotPin),
        TextCellValue(rr.examStudent.snapshotName),
        TextCellValue(rr.examStudent.snapshotYear),
        TextCellValue(rr.examStudent.snapshotBranch),
        TextCellValue(rr.examStudent.snapshotSection),
        IntCellValue(rr.result.correct),
        IntCellValue(rr.result.wrong),
        IntCellValue(rr.result.blank),
        IntCellValue(rr.result.cancelled),
        TextCellValue(MarksUtils.formatHundredths(rr.result.score)),
        TextCellValue(MarksUtils.formatHundredths(rr.result.maxScore)),
        TextCellValue(overview.isApproved ? 'Approved' : 'Provisional'),
      ]);
    }

    for (final abs in overview.absentStudents) {
      sheet.appendRow([
        TextCellValue('-'),
        TextCellValue(abs.snapshotPin),
        TextCellValue(abs.snapshotName),
        TextCellValue(abs.snapshotYear),
        TextCellValue(abs.snapshotBranch),
        TextCellValue(abs.snapshotSection),
        IntCellValue(0),
        IntCellValue(0),
        IntCellValue(0),
        IntCellValue(0),
        TextCellValue('AB'),
        TextCellValue(MarksUtils.formatHundredths(overview.maxPossibleHundredths)),
        TextCellValue('Absent'),
      ]);
    }

    final analysisSheet = wb['Question Analysis'];
    analysisSheet.appendRow([
      TextCellValue('Question'),
      TextCellValue('Attempted'),
      TextCellValue('Correct'),
      TextCellValue('Wrong'),
      TextCellValue('Blank'),
      TextCellValue('Accuracy %'),
    ]);
    for (final qa in overview.questionAnalysis) {
      analysisSheet.appendRow([
        IntCellValue(qa.questionNumber),
        IntCellValue(qa.attemptedCount),
        IntCellValue(qa.correctCount),
        IntCellValue(qa.wrongCount),
        IntCellValue(qa.blankCount),
        TextCellValue(qa.accuracyPercent.toStringAsFixed(1)),
      ]);
    }

    return Uint8List.fromList(wb.encode() ?? const []);
  }

  static Future<Uint8List> toPdfBytes({
    required ExamResultsOverview overview,
    required College? college,
    required SheetPdfFontBundle fonts,
  }) async {
    final regularFont = pw.Font.ttf(ByteData.sublistView(fonts.regularTtf));
    final boldFont = pw.Font.ttf(ByteData.sublistView(fonts.boldTtf));

    final doc = pw.Document(
      theme: pw.ThemeData.withFont(base: regularFont, bold: boldFont),
    );
    final dateStr = DateFormat('dd MMM yyyy').format(overview.exam.examDate);

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(24),
        build: (context) => [
          pw.Text(
            college?.name ?? 'Exam Results Report',
            style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold),
          ),
          if (college?.address.isNotEmpty ?? false)
            pw.Text(college!.address, style: const pw.TextStyle(fontSize: 9)),
          pw.SizedBox(height: 6),
          pw.Text(
            '${overview.exam.name} (${overview.exam.type}) • ${overview.exam.subject} • $dateStr',
            style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 6),
          pw.Text(
            'Status: ${overview.isApproved ? "APPROVED" : "PROVISIONAL"}  |  '
            'Appeared: ${overview.rankedResults.length}  |  '
            'Absent: ${overview.absentStudents.length}  |  '
            'Avg: ${MarksUtils.formatHundredths(overview.averageHundredths)}  |  '
            'High: ${MarksUtils.formatHundredths(overview.highestHundredths)}  |  '
            'Low: ${MarksUtils.formatHundredths(overview.lowestHundredths)} / '
            '${MarksUtils.formatHundredths(overview.maxPossibleHundredths)}',
            style: const pw.TextStyle(fontSize: 9),
          ),
          pw.SizedBox(height: 12),
          pw.TableHelper.fromTextArray(
            headerStyle: pw.TextStyle(
              fontSize: 9,
              fontWeight: pw.FontWeight.bold,
            ),
            cellStyle: const pw.TextStyle(fontSize: 8.5),
            headers: const [
              'Rank',
              'PIN',
              'Name',
              'Class',
              'C',
              'W',
              'B',
              'Score',
            ],
            data: [
              for (final rr in overview.rankedResults)
                [
                  '${rr.rank}',
                  rr.examStudent.snapshotPin,
                  rr.examStudent.snapshotName,
                  '${rr.examStudent.snapshotYear} ${rr.examStudent.snapshotBranch} ${rr.examStudent.snapshotSection}'.trim(),
                  '${rr.result.correct + rr.result.cancelled}',
                  '${rr.result.wrong}',
                  '${rr.result.blank}',
                  '${MarksUtils.formatHundredths(rr.result.score)} / ${MarksUtils.formatHundredths(rr.result.maxScore)}',
                ],
            ],
          ),
          if (overview.absentStudents.isNotEmpty) ...[
            pw.SizedBox(height: 16),
            pw.Text(
              'Absent Students (${overview.absentStudents.length})',
              style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 6),
            pw.TableHelper.fromTextArray(
              headerStyle: pw.TextStyle(
                fontSize: 9,
                fontWeight: pw.FontWeight.bold,
              ),
              cellStyle: const pw.TextStyle(fontSize: 8.5),
              headers: const ['PIN', 'Name', 'Class'],
              data: [
                for (final abs in overview.absentStudents)
                  [
                    abs.snapshotPin,
                    abs.snapshotName,
                    '${abs.snapshotYear} ${abs.snapshotBranch} ${abs.snapshotSection}'.trim(),
                  ],
              ],
            ),
          ],
        ],
      ),
    );

    return doc.save();
  }
}
