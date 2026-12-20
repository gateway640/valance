import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:csv/csv.dart';
import 'package:excel/excel.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/database/app_database.dart';
import '../../../core/layout/sheet_layout.dart';
import '../../../core/utils/money_marks.dart';
import '../../sheets/domain/sheet_pdf_generator.dart';
import '../data/results_repository.dart';

class ResultsExporter {
  ResultsExporter._();

  static String toCsv(
    ExamResultsOverview overview, {
    String? classGroupFilter,
  }) {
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
        'Percentage',
        'AccuracyPercent',
        'Percentile',
        'Status',
      ],
    ];

    final ranked = classGroupFilter == null
        ? overview.rankedResults
        : overview.rankedResults
            .where(
              (r) =>
                  ResultsRepository.classGroupLabel(r.examStudent) ==
                  classGroupFilter,
            )
            .toList();

    for (final rr in ranked) {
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
        rr.percentage.toStringAsFixed(1),
        rr.accuracyPercent.toStringAsFixed(1),
        rr.percentile.toStringAsFixed(1),
        overview.isApproved ? 'Approved' : 'Provisional',
      ]);
    }

    final absent = classGroupFilter == null
        ? overview.absentStudents
        : overview.absentStudents
            .where(
              (a) => ResultsRepository.classGroupLabel(a) == classGroupFilter,
            )
            .toList();

    for (final abs in absent) {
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
        '0.0',
        '0.0',
        '0.0',
        'Absent',
      ]);
    }

    return Csv().encode(rows);
  }

  /// Exports a single student's standalone CSV scorecard + question-by-question answers.
  static String toSingleStudentCsv({
    required ExamResultsOverview overview,
    required RankedStudentResult studentResult,
    List<StudentQuestionResponse> questionResponses = const [],
  }) {
    final es = studentResult.examStudent;
    final dateStr = DateFormat('yyyy-MM-dd').format(overview.exam.examDate);
    final rows = <List<dynamic>>[
      ['Exam', overview.exam.name],
      ['Subject', overview.exam.subject],
      ['Date', dateStr],
      ['Rank', '${studentResult.rank} / ${overview.rankedResults.length}'],
      ['PIN', es.snapshotPin],
      ['Name', es.snapshotName],
      ['Class', ResultsRepository.classGroupLabel(es)],
      [
        'Score',
        '${MarksUtils.formatHundredths(studentResult.result.score)} / ${MarksUtils.formatHundredths(studentResult.result.maxScore)}',
      ],
      ['Percentage', '${studentResult.percentage.toStringAsFixed(1)}%'],
      ['Accuracy', '${studentResult.accuracyPercent.toStringAsFixed(1)}%'],
      ['Percentile', '${studentResult.percentile.toStringAsFixed(1)}%ile'],
      ['Correct', studentResult.result.correct + studentResult.result.cancelled],
      ['Wrong', studentResult.result.wrong],
      ['Blank', studentResult.result.blank],
      ['Status', overview.isApproved ? 'Approved' : 'Provisional'],
    ];

    if (questionResponses.isNotEmpty) {
      rows.add([]);
      rows.add(['Question', 'Marked', 'CorrectKey', 'Outcome']);
      for (final qr in questionResponses) {
        rows.add([
          qr.questionNumber,
          qr.markedLabel,
          qr.keyLabel,
          qr.outcome,
        ]);
      }
    }

    return Csv().encode(rows);
  }

  /// Bundles separate individual CSV files for ALL students (plus _Master_Results.csv)
  /// into one ZIP archive.
  static Uint8List toAllStudentsSeparateCsvZipBytes({
    required ExamResultsOverview overview,
    Map<int, List<StudentQuestionResponse>> responsesByExamStudentId = const {},
  }) {
    final archive = Archive();

    final masterBytes = utf8.encode(toCsv(overview));
    archive.addFile(
      ArchiveFile('_Master_Results.csv', masterBytes.length, masterBytes),
    );

    final usedNames = <String>{};
    for (final rr in overview.rankedResults) {
      final csv = toSingleStudentCsv(
        overview: overview,
        studentResult: rr,
        questionResponses:
            responsesByExamStudentId[rr.examStudent.id] ?? const [],
      );
      final rawPin = _safeSlug(rr.examStudent.snapshotPin);
      final rawName = _safeSlug(rr.examStudent.snapshotName);
      var filename =
          'Rank_${rr.rank.toString().padLeft(3, '0')}_${rawPin}_$rawName.csv';
      var counter = 1;
      while (usedNames.contains(filename)) {
        filename =
            'Rank_${rr.rank.toString().padLeft(3, '0')}_${rawPin}_${rawName}_$counter.csv';
        counter++;
      }
      usedNames.add(filename);
      final bytes = utf8.encode(csv);
      archive.addFile(ArchiveFile(filename, bytes.length, bytes));
    }

    if (overview.absentStudents.isNotEmpty) {
      final absRows = <List<dynamic>>[
        ['PIN', 'Name', 'Year', 'Branch', 'Section', 'Status'],
        for (final a in overview.absentStudents)
          [
            a.snapshotPin,
            a.snapshotName,
            a.snapshotYear,
            a.snapshotBranch,
            a.snapshotSection,
            'Absent',
          ],
      ];
      final absBytes = utf8.encode(Csv().encode(absRows));
      archive.addFile(
        ArchiveFile('_Absent_Students.csv', absBytes.length, absBytes),
      );
    }

    return Uint8List.fromList(ZipEncoder().encode(archive)!);
  }

  /// Splits exam results into separate CSVs grouped by class/branch/section inside a ZIP.
  static Uint8List toSplitByClassCsvZipBytes(ExamResultsOverview overview) {
    final archive = Archive();
    final groups = <String>{
      for (final rr in overview.rankedResults)
        ResultsRepository.classGroupLabel(rr.examStudent),
      for (final a in overview.absentStudents)
        ResultsRepository.classGroupLabel(a),
    }.toList()
      ..sort();

    final examSlug = _safeSlug(overview.exam.name);
    for (final grp in groups) {
      final csv = toCsv(overview, classGroupFilter: grp);
      final bytes = utf8.encode(csv);
      final fileName = '${examSlug}_${_safeSlug(grp)}_results.csv';
      archive.addFile(ArchiveFile(fileName, bytes.length, bytes));
    }

    return Uint8List.fromList(ZipEncoder().encode(archive)!);
  }

  /// Exports Question-wise analytics & A/B/C/D option selection distribution to CSV.
  static String toQuestionAnalysisCsv(ExamResultsOverview overview) {
    final optCount = overview.exam.optionCount.clamp(2, 6);
    final rows = <List<dynamic>>[
      [
        'Question',
        'CorrectKey',
        'Difficulty',
        'Attempted',
        'Correct',
        'Wrong',
        'Blank',
        'AccuracyPercent',
        'AttemptRatePercent',
        'MostPicked',
        for (var i = 0; i < optCount; i++) 'Option_${SheetLayout.optionLabels[i]}',
      ],
    ];

    for (final qa in overview.questionAnalysis) {
      rows.add([
        qa.questionNumber,
        qa.keyLabel,
        qa.difficultyTag,
        qa.attemptedCount,
        qa.correctCount,
        qa.wrongCount,
        qa.blankCount,
        qa.accuracyPercent.toStringAsFixed(1),
        qa.attemptRatePercent.toStringAsFixed(1),
        qa.mostPickedOptionLabel,
        for (var i = 0; i < optCount; i++)
          i < qa.optionCounts.length ? qa.optionCounts[i] : 0,
      ]);
    }

    return Csv().encode(rows);
  }

  /// Exports cross-exam performance history for a single student.
  static String toStudentHistoryCsv({
    required String pin,
    required String studentName,
    required List<StudentHistoryEntry> entries,
  }) {
    final rows = <List<dynamic>>[
      ['PIN', pin, 'Name', studentName],
      [],
      [
        'Date',
        'Exam',
        'Subject',
        'Rank',
        'TotalAppeared',
        'Score',
        'MaxScore',
        'Percentage',
        'Correct',
        'Wrong',
        'Blank',
        'Status',
      ],
    ];

    for (final e in entries) {
      rows.add([
        DateFormat('yyyy-MM-dd').format(e.examDate),
        e.examName,
        e.subject,
        e.rank,
        e.totalAppeared,
        MarksUtils.formatHundredths(e.scoreHundredths),
        MarksUtils.formatHundredths(e.maxScoreHundredths),
        e.percent.toStringAsFixed(1),
        e.correct,
        e.wrong,
        e.blank,
        e.approved ? 'Approved' : 'Provisional',
      ]);
    }

    return Csv().encode(rows);
  }

  static String _safeSlug(String raw) {
    final cleaned = raw.trim().replaceAll(RegExp(r'[^A-Za-z0-9_\-]+'), '_');
    return cleaned.isEmpty ? 'item' : cleaned;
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
      TextCellValue('Percentage %'),
      TextCellValue('Percentile'),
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
        TextCellValue(rr.percentage.toStringAsFixed(1)),
        TextCellValue(rr.percentile.toStringAsFixed(1)),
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
        TextCellValue('0.0'),
        TextCellValue('0.0'),
        TextCellValue('Absent'),
      ]);
    }

    final analysisSheet = wb['Question Analysis'];
    analysisSheet.appendRow([
      TextCellValue('Question'),
      TextCellValue('Key'),
      TextCellValue('Difficulty'),
      TextCellValue('Attempted'),
      TextCellValue('Correct'),
      TextCellValue('Wrong'),
      TextCellValue('Blank'),
      TextCellValue('Accuracy %'),
    ]);
    for (final qa in overview.questionAnalysis) {
      analysisSheet.appendRow([
        IntCellValue(qa.questionNumber),
        TextCellValue(qa.keyLabel),
        TextCellValue(qa.difficultyTag),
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
