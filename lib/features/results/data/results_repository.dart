import 'dart:convert';
import 'dart:math' as math;

import 'package:drift/drift.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/database/app_database.dart';
import '../../../core/layout/sheet_layout.dart';
import '../../exams/data/exam_repository.dart';

class RankedStudentResult {
  const RankedStudentResult({
    required this.rank,
    required this.examStudent,
    required this.result,
    this.percentile = 100.0,
  });

  final int rank;
  final ExamStudent examStudent;
  final Result result;
  final double percentile;

  double get percentage =>
      result.maxScore <= 0 ? 0.0 : (result.score / result.maxScore) * 100.0;

  int get attempted => result.correct + result.cancelled + result.wrong;

  double get accuracyPercent =>
      attempted == 0
          ? 0.0
          : ((result.correct + result.cancelled) / attempted) * 100.0;
}

class ScoreBandBucket {
  const ScoreBandBucket({
    required this.label,
    required this.count,
    required this.fraction,
  });

  final String label;
  final int count;
  final double fraction;
}

class GroupPerformanceItem {
  const GroupPerformanceItem({
    required this.groupLabel,
    required this.appearedCount,
    required this.absentCount,
    required this.averageHundredths,
    required this.highestHundredths,
    required this.averagePercent,
  });

  final String groupLabel;
  final int appearedCount;
  final int absentCount;
  final int averageHundredths;
  final int highestHundredths;
  final double averagePercent;
}

class StudentQuestionResponse {
  const StudentQuestionResponse({
    required this.questionNumber,
    required this.markedLabel,
    required this.keyLabel,
    required this.outcome,
  });

  final int questionNumber;
  final String markedLabel;
  final String keyLabel;

  /// 'Correct' | 'Wrong' | 'Blank' | 'Cancelled'
  final String outcome;
}

class StudentHistoryEntry {
  const StudentHistoryEntry({
    required this.examId,
    required this.examStudentId,
    required this.examName,
    required this.subject,
    required this.examDate,
    required this.rank,
    required this.totalAppeared,
    required this.scoreHundredths,
    required this.maxScoreHundredths,
    required this.correct,
    required this.wrong,
    required this.blank,
    required this.approved,
  });

  final int examId;
  final int examStudentId;
  final String examName;
  final String subject;
  final DateTime examDate;
  final int rank;
  final int totalAppeared;
  final int scoreHundredths;
  final int maxScoreHundredths;
  final int correct;
  final int wrong;
  final int blank;
  final bool approved;

  double get percent =>
      maxScoreHundredths <= 0
          ? 0.0
          : (scoreHundredths / maxScoreHundredths) * 100.0;
}

class QuestionAnalysisItem {
  const QuestionAnalysisItem({
    required this.questionNumber,
    required this.attemptedCount,
    required this.correctCount,
    required this.wrongCount,
    required this.blankCount,
    required this.optionCounts,
    this.keyLabel = '',
  });

  final int questionNumber;
  final int attemptedCount;
  final int correctCount;
  final int wrongCount;
  final int blankCount;
  final List<int> optionCounts;
  final String keyLabel;

  int get nonBlankCount => (attemptedCount - blankCount).clamp(0, attemptedCount);

  double get accuracyPercent =>
      attemptedCount == 0 ? 0.0 : (correctCount / attemptedCount) * 100.0;

  double get attemptRatePercent =>
      attemptedCount == 0 ? 0.0 : (nonBlankCount / attemptedCount) * 100.0;

  String get difficultyTag {
    if (attemptedCount == 0) return 'No data';
    if (accuracyPercent >= 75) return 'Easy';
    if (accuracyPercent >= 40) return 'Moderate';
    return 'Hard';
  }

  String get mostPickedOptionLabel {
    if (optionCounts.isEmpty) return '-';
    var bestIdx = -1;
    var bestCount = 0;
    for (var i = 0; i < optionCounts.length; i++) {
      if (optionCounts[i] > bestCount) {
        bestCount = optionCounts[i];
        bestIdx = i;
      }
    }
    if (bestIdx < 0 || bestIdx >= SheetLayout.optionLabels.length) return '-';
    return '${SheetLayout.optionLabels[bestIdx]} ($bestCount)';
  }
}

class SectionAnalysisItem {
  const SectionAnalysisItem({
    required this.name,
    required this.fromQ,
    required this.toQ,
    required this.questionCount,
    required this.correctCount,
    required this.wrongCount,
    required this.blankCount,
    required this.averageAccuracyPercent,
  });

  final String name;
  final int fromQ;
  final int toQ;
  final int questionCount;
  final int correctCount;
  final int wrongCount;
  final int blankCount;
  final double averageAccuracyPercent;
}

class ExamResultsOverview {
  const ExamResultsOverview({
    required this.exam,
    required this.rankedResults,
    required this.absentStudents,
    required this.averageHundredths,
    required this.medianHundredths,
    required this.highestHundredths,
    required this.lowestHundredths,
    required this.maxPossibleHundredths,
    required this.flaggedScansCount,
    required this.incompleteScansCount,
    required this.unassignedScansCount,
    required this.questionAnalysis,
    this.sectionAnalysis = const [],
    this.stdDevMarks = 0.0,
    this.passedCount = 0,
    this.scoreBands = const [],
    this.groupBreakdown = const [],
  });

  final Exam exam;
  final List<RankedStudentResult> rankedResults;
  final List<ExamStudent> absentStudents;
  final int averageHundredths;
  final int medianHundredths;
  final int highestHundredths;
  final int lowestHundredths;
  final int maxPossibleHundredths;
  final int flaggedScansCount;
  final int incompleteScansCount;
  final int unassignedScansCount;
  final List<QuestionAnalysisItem> questionAnalysis;
  final List<SectionAnalysisItem> sectionAnalysis;
  final double stdDevMarks;
  final int passedCount;
  final List<ScoreBandBucket> scoreBands;
  final List<GroupPerformanceItem> groupBreakdown;

  int get totalAssigned => rankedResults.length + absentStudents.length;

  double get averagePercent =>
      maxPossibleHundredths <= 0
          ? 0.0
          : (averageHundredths / maxPossibleHundredths) * 100.0;

  double get passRatePercent =>
      rankedResults.isEmpty ? 0.0 : (passedCount / rankedResults.length) * 100.0;

  double get attendancePercent =>
      totalAssigned == 0 ? 0.0 : (rankedResults.length / totalAssigned) * 100.0;

  bool get canApprove =>
      flaggedScansCount == 0 &&
      incompleteScansCount == 0 &&
      unassignedScansCount == 0 &&
      rankedResults.isNotEmpty;

  bool get isApproved => exam.status == ExamStatus.approved.dbValue;
}

class ResultsRepository {
  ResultsRepository(this._db, this._examRepo);

  final AppDatabase _db;
  final ExamRepository _examRepo;

  Stream<ExamResultsOverview?> watchOverview(int examId) {
    return _db.customSelect(
      'SELECT 1',
      readsFrom: {
        _db.exams,
        _db.examSections,
        _db.examStudents,
        _db.answerKeys,
        _db.scans,
        _db.answers,
        _db.results,
      },
    ).watch().asyncMap((_) => getOverview(examId));
  }

  Future<ExamResultsOverview?> getOverview(int examId) async {
    final exam = await _examRepo.getExam(examId);
    if (exam == null) return null;

    final examStudents = await _examRepo.getExamStudents(examId);
    final esById = {for (final es in examStudents) es.id: es};
    final esIds = examStudents.map((e) => e.id).toList();

    final results = esIds.isEmpty
        ? <Result>[]
        : await (_db.select(_db.results)
              ..where((t) => t.examStudentId.isIn(esIds))
              ..orderBy([
                (t) => OrderingTerm.desc(t.score),
                (t) => OrderingTerm.desc(t.correct),
                (t) => OrderingTerm.asc(t.wrong),
              ]))
            .get();

    final ranked = <RankedStudentResult>[];
    var currentRank = 0;
    int? prevScore;
    final totalAppeared = results.length;
    for (var i = 0; i < totalAppeared; i++) {
      final r = results[i];
      if (prevScore == null || r.score != prevScore) {
        currentRank = i + 1;
        prevScore = r.score;
      }
      final es = esById[r.examStudentId];
      if (es != null) {
        final lessOrEqualCount =
            results.where((other) => other.score <= r.score).length;
        final percentile =
            totalAppeared <= 0 ? 100.0 : (lessOrEqualCount / totalAppeared) * 100.0;
        ranked.add(
          RankedStudentResult(
            rank: currentRank,
            examStudent: es,
            result: r,
            percentile: percentile,
          ),
        );
      }
    }

    final scoredEsIds = results.map((r) => r.examStudentId).toSet();
    final absent = examStudents
        .where(
          (es) =>
              (!es.isSpare || es.studentId != null) &&
              !scoredEsIds.contains(es.id),
        )
        .toList();

    var avg = 0;
    var median = 0;
    var highest = 0;
    var lowest = 0;
    var stdDev = 0.0;
    var passedCount = 0;

    final bandCounts = [0, 0, 0, 0, 0];
    if (ranked.isNotEmpty) {
      var sum = 0;
      highest = ranked.first.result.score;
      lowest = ranked.first.result.score;
      for (final rr in ranked) {
        final sc = rr.result.score;
        sum += sc;
        if (sc > highest) highest = sc;
        if (sc < lowest) lowest = sc;

        final pct = rr.percentage;
        if (pct >= 35.0) passedCount++;
        if (pct >= 90) {
          bandCounts[4]++;
        } else if (pct >= 75) {
          bandCounts[3]++;
        } else if (pct >= 60) {
          bandCounts[2]++;
        } else if (pct >= 40) {
          bandCounts[1]++;
        } else {
          bandCounts[0]++;
        }
      }
      avg = (sum / ranked.length).round();

      final mid = ranked.length ~/ 2;
      if (ranked.length.isOdd) {
        median = ranked[mid].result.score;
      } else {
        median = ((ranked[mid - 1].result.score + ranked[mid].result.score) / 2)
            .round();
      }

      var sqDiffSum = 0.0;
      final avgMarks = avg / 100.0;
      for (final rr in ranked) {
        final diff = (rr.result.score / 100.0) - avgMarks;
        sqDiffSum += diff * diff;
      }
      stdDev = math.sqrt(sqDiffSum / ranked.length);
    }

    const bandLabels = ['<40%', '40-59%', '60-74%', '75-89%', '90-100%'];
    final maxBand = bandCounts.fold<int>(0, (m, c) => c > m ? c : m);
    final scoreBands = [
      for (var i = 0; i < bandLabels.length; i++)
        ScoreBandBucket(
          label: bandLabels[i],
          count: bandCounts[i],
          fraction: maxBand == 0 ? 0.0 : bandCounts[i] / maxBand,
        ),
    ];

    final sections = await _examRepo.getSections(examId);
    var maxPossible = 0;
    for (var q = 1; q <= exam.questionCount; q++) {
      final sec = sections.where((s) => q >= s.fromQ && q <= s.toQ).firstOrNull;
      maxPossible += sec?.marksCorrect ?? 100;
    }

    final scans = await (_db.select(_db.scans)
          ..where((t) => t.examId.equals(examId)))
        .get();
    final flaggedCount = scans.where((s) => s.status == 'flagged').length;
    final incompleteCount = scans.where((s) => s.status == 'incomplete').length;
    final unassignedCount = scans.where((s) => s.examStudentId == null).length;

    final analysis = await _computeQuestionAnalysis(
      exam: exam,
      examStudents: examStudents,
      scans: scans,
      scoredEsIds: scoredEsIds,
    );

    final secAnalysis = <SectionAnalysisItem>[];
    for (final sec in sections) {
      var corr = 0;
      var wrg = 0;
      var blk = 0;
      var att = 0;
      for (final qa in analysis) {
        if (qa.questionNumber >= sec.fromQ && qa.questionNumber <= sec.toQ) {
          corr += qa.correctCount;
          wrg += qa.wrongCount;
          blk += qa.blankCount;
          att += qa.attemptedCount;
        }
      }
      secAnalysis.add(
        SectionAnalysisItem(
          name: sec.name,
          fromQ: sec.fromQ,
          toQ: sec.toQ,
          questionCount: sec.toQ - sec.fromQ + 1,
          correctCount: corr,
          wrongCount: wrg,
          blankCount: blk,
          averageAccuracyPercent: att == 0 ? 0.0 : (corr / att) * 100.0,
        ),
      );
    }

    final groupBreakdown = _computeGroupBreakdown(
      ranked: ranked,
      absent: absent,
    );

    return ExamResultsOverview(
      exam: exam,
      rankedResults: ranked,
      absentStudents: absent,
      averageHundredths: avg,
      medianHundredths: median,
      highestHundredths: highest,
      lowestHundredths: lowest,
      maxPossibleHundredths: maxPossible,
      flaggedScansCount: flaggedCount,
      incompleteScansCount: incompleteCount,
      unassignedScansCount: unassignedCount,
      questionAnalysis: analysis,
      sectionAnalysis: secAnalysis,
      stdDevMarks: stdDev,
      passedCount: passedCount,
      scoreBands: scoreBands,
      groupBreakdown: groupBreakdown,
    );
  }

  static String classGroupLabel(ExamStudent es) {
    final parts = [
      if (es.snapshotYear.trim().isNotEmpty) 'Y${es.snapshotYear.trim()}',
      if (es.snapshotBranch.trim().isNotEmpty) es.snapshotBranch.trim(),
      if (es.snapshotSection.trim().isNotEmpty)
        'Sec ${es.snapshotSection.trim()}',
    ];
    return parts.isEmpty ? 'General' : parts.join(' ');
  }

  List<GroupPerformanceItem> _computeGroupBreakdown({
    required List<RankedStudentResult> ranked,
    required List<ExamStudent> absent,
  }) {
    final rankedByGroup = <String, List<RankedStudentResult>>{};
    final absentByGroup = <String, int>{};

    for (final rr in ranked) {
      final g = classGroupLabel(rr.examStudent);
      rankedByGroup.putIfAbsent(g, () => []).add(rr);
    }
    for (final ab in absent) {
      final g = classGroupLabel(ab);
      absentByGroup[g] = (absentByGroup[g] ?? 0) + 1;
    }

    final allGroups = {...rankedByGroup.keys, ...absentByGroup.keys}.toList()
      ..sort();
    final out = <GroupPerformanceItem>[];
    for (final g in allGroups) {
      final items = rankedByGroup[g] ?? const <RankedStudentResult>[];
      final absCnt = absentByGroup[g] ?? 0;
      var avgH = 0;
      var highH = 0;
      var avgPct = 0.0;
      if (items.isNotEmpty) {
        var sumH = 0;
        var sumPct = 0.0;
        highH = items.first.result.score;
        for (final item in items) {
          sumH += item.result.score;
          sumPct += item.percentage;
          if (item.result.score > highH) highH = item.result.score;
        }
        avgH = (sumH / items.length).round();
        avgPct = sumPct / items.length;
      }
      out.add(
        GroupPerformanceItem(
          groupLabel: g,
          appearedCount: items.length,
          absentCount: absCnt,
          averageHundredths: avgH,
          highestHundredths: highH,
          averagePercent: avgPct,
        ),
      );
    }
    return out;
  }

  Future<Map<int, List<StudentQuestionResponse>>>
      getAllStudentQuestionResponses(int examId) async {
    final exam = await _examRepo.getExam(examId);
    if (exam == null) return const {};

    final keyRows = await (_db.select(_db.answerKeys)
          ..where((t) => t.examId.equals(examId)))
        .get();
    final keyBySetQ = <String, Map<int, ({Set<int> opts, bool cancelled})>>{};
    for (final k in keyRows) {
      final opts = (jsonDecode(k.correctOptions) as List<dynamic>)
          .map((e) => (e as num).toInt())
          .toSet();
      keyBySetQ.putIfAbsent(k.setName, () => {})[k.question] = (
        opts: opts,
        cancelled: k.cancelled,
      );
    }

    final scans = await (_db.select(_db.scans)
          ..where((t) => t.examId.equals(examId))
          ..where((t) => t.examStudentId.isNotNull()))
        .get();
    if (scans.isEmpty) return const {};

    final scanIds = scans.map((s) => s.id).toList();
    final scanById = {for (final s in scans) s.id: s};
    final answers = await (_db.select(_db.answers)
          ..where((t) => t.scanId.isIn(scanIds))
          ..orderBy([(t) => OrderingTerm.asc(t.question)]))
        .get();

    final answerMapByEsQ = <int, Map<int, ({List<int> opts, String setName})>>{};
    for (final a in answers) {
      final scan = scanById[a.scanId];
      if (scan == null || scan.examStudentId == null) continue;
      final setName = exam.setCount == 0 ? 'none' : (scan.setLabel ?? 'none');
      final chosen = (jsonDecode(a.finalOptions) as List<dynamic>)
          .map((e) => (e as num).toInt())
          .toList();
      answerMapByEsQ.putIfAbsent(scan.examStudentId!, () => {})[a.question] = (
        opts: chosen,
        setName: setName,
      );
    }

    String fmtOpts(Iterable<int> indices) {
      final labels = indices
          .where((i) => i >= 0 && i < SheetLayout.optionLabels.length)
          .map((i) => SheetLayout.optionLabels[i])
          .toList();
      return labels.isEmpty ? '-' : labels.join(',');
    }

    final result = <int, List<StudentQuestionResponse>>{};
    for (final entry in answerMapByEsQ.entries) {
      final esId = entry.key;
      final qMap = entry.value;
      final defaultSet =
          exam.setCount == 0 ? 'none' : (qMap.values.firstOrNull?.setName ?? 'none');

      final rows = <StudentQuestionResponse>[];
      for (var q = 1; q <= exam.questionCount; q++) {
        final ans = qMap[q];
        final chosen = ans?.opts ?? const <int>[];
        final setName = ans?.setName ?? defaultSet;
        final key = keyBySetQ[setName]?[q];

        final markedLabel = chosen.isEmpty ? 'Blank' : fmtOpts(chosen);
        final keyLabel = key == null
            ? '-'
            : (key.cancelled ? 'Cancelled' : fmtOpts(key.opts));

        String outcome;
        if (key != null && key.cancelled) {
          outcome = 'Cancelled';
        } else if (chosen.isEmpty) {
          outcome = 'Blank';
        } else if (chosen.length == 1 &&
            key != null &&
            key.opts.contains(chosen.first)) {
          outcome = 'Correct';
        } else {
          outcome = 'Wrong';
        }

        rows.add(
          StudentQuestionResponse(
            questionNumber: q,
            markedLabel: markedLabel,
            keyLabel: keyLabel,
            outcome: outcome,
          ),
        );
      }
      result[esId] = rows;
    }
    return result;
  }

  Future<List<StudentQuestionResponse>> getStudentQuestionResponses({
    required int examId,
    required int examStudentId,
  }) async {
    final all = await getAllStudentQuestionResponses(examId);
    return all[examStudentId] ?? const [];
  }

  /// Fetches cross-exam performance history for a given student across all exams.
  Future<List<StudentHistoryEntry>> getStudentHistory({
    required int studentId,
    required String pin,
  }) async {
    final esRows = await (_db.select(_db.examStudents)
          ..where((t) =>
              t.studentId.equals(studentId) | t.snapshotPin.equals(pin)))
        .get();
    if (esRows.isEmpty) return const [];

    final examIds = esRows.map((e) => e.examId).toSet().toList();
    final exams = await (_db.select(_db.exams)
          ..where((t) => t.id.isIn(examIds)))
        .get();
    final examById = {for (final e in exams) e.id: e};

    final entries = <StudentHistoryEntry>[];
    for (final es in esRows) {
      final exam = examById[es.examId];
      if (exam == null) continue;
      final overview = await getOverview(exam.id);
      if (overview == null) continue;
      final rr = overview.rankedResults
          .where((r) => r.examStudent.id == es.id)
          .firstOrNull;
      if (rr == null) continue;

      entries.add(
        StudentHistoryEntry(
          examId: exam.id,
          examStudentId: es.id,
          examName: exam.name,
          subject: exam.subject,
          examDate: exam.examDate,
          rank: rr.rank,
          totalAppeared: overview.rankedResults.length,
          scoreHundredths: rr.result.score,
          maxScoreHundredths: rr.result.maxScore,
          correct: rr.result.correct + rr.result.cancelled,
          wrong: rr.result.wrong,
          blank: rr.result.blank,
          approved: overview.isApproved,
        ),
      );
    }

    entries.sort((a, b) => a.examDate.compareTo(b.examDate));
    return entries;
  }

  Future<List<QuestionAnalysisItem>> _computeQuestionAnalysis({
    required Exam exam,
    required List<ExamStudent> examStudents,
    required List<Scan> scans,
    required Set<int> scoredEsIds,
  }) async {
    final keyRows = await (_db.select(_db.answerKeys)
          ..where((t) => t.examId.equals(exam.id)))
        .get();
    final keyBySetQ = <String, Map<int, ({Set<int> opts, bool cancelled})>>{};
    for (final k in keyRows) {
      final opts = (jsonDecode(k.correctOptions) as List<dynamic>)
          .map((e) => (e as num).toInt())
          .toSet();
      keyBySetQ.putIfAbsent(k.setName, () => {})[k.question] = (
        opts: opts,
        cancelled: k.cancelled,
      );
    }

    final validScans = scans
        .where(
          (s) =>
              s.examStudentId != null &&
              scoredEsIds.contains(s.examStudentId),
        )
        .toList();
    final defaultSet = exam.setCount == 0
        ? 'none'
        : (keyBySetQ.containsKey('A')
            ? 'A'
            : (keyBySetQ.keys.firstOrNull ?? 'none'));
    String keyTextForQ(int qNum) {
      final k = keyBySetQ[defaultSet]?[qNum];
      if (k == null) return '';
      if (k.cancelled) return 'Cancelled';
      const labels = 'ABCDEF';
      return k.opts.where((i) => i >= 0 && i < labels.length).map((i) => labels[i]).join(',');
    }

    if (validScans.isEmpty) {
      return List.generate(
        exam.questionCount,
        (i) => QuestionAnalysisItem(
          questionNumber: i + 1,
          attemptedCount: 0,
          correctCount: 0,
          wrongCount: 0,
          blankCount: 0,
          optionCounts: List.filled(exam.optionCount, 0),
          keyLabel: keyTextForQ(i + 1),
        ),
      );
    }

    final scanSetById = {
      for (final s in validScans)
        s.id: exam.setCount == 0 ? 'none' : (s.setLabel ?? 'none'),
    };
    final scanIds = validScans.map((s) => s.id).toList();
    final answers = await (_db.select(_db.answers)
          ..where((t) => t.scanId.isIn(scanIds)))
        .get();

    final attempted = List<int>.filled(exam.questionCount, 0);
    final correct = List<int>.filled(exam.questionCount, 0);
    final wrong = List<int>.filled(exam.questionCount, 0);
    final blank = List<int>.filled(exam.questionCount, 0);
    final optDist = List.generate(
      exam.questionCount,
      (_) => List<int>.filled(exam.optionCount, 0),
    );

    for (final ans in answers) {
      final idx = ans.question - 1;
      if (idx < 0 || idx >= exam.questionCount) continue;
      final setName = scanSetById[ans.scanId] ?? 'none';
      final key = keyBySetQ[setName]?[ans.question];
      final chosen = (jsonDecode(ans.finalOptions) as List<dynamic>)
          .map((e) => (e as num).toInt())
          .toList();

      attempted[idx]++;
      for (final opt in chosen) {
        if (opt >= 0 && opt < exam.optionCount) {
          optDist[idx][opt]++;
        }
      }

      if (key != null && key.cancelled) {
        correct[idx]++;
      } else if (chosen.isEmpty) {
        blank[idx]++;
      } else if (chosen.length == 1 &&
          key != null &&
          key.opts.contains(chosen.first)) {
        correct[idx]++;
      } else {
        wrong[idx]++;
      }
    }

    return List.generate(
      exam.questionCount,
      (i) => QuestionAnalysisItem(
        questionNumber: i + 1,
        attemptedCount: attempted[i],
        correctCount: correct[i],
        wrongCount: wrong[i],
        blankCount: blank[i],
        optionCounts: optDist[i],
        keyLabel: keyTextForQ(i + 1),
      ),
    );
  }

  /// Approves all results for [examId] after verifying zero unresolved flags.
  Future<void> approveExam(int examId) async {
    final overview = await getOverview(examId);
    if (overview == null) throw StateError('Exam not found');
    if (overview.flaggedScansCount > 0 ||
        overview.incompleteScansCount > 0 ||
        overview.unassignedScansCount > 0) {
      throw StateError(
        'Cannot approve: resolve all flagged, incomplete, or unassigned sheets first',
      );
    }
    if (overview.rankedResults.isEmpty) {
      throw StateError('Cannot approve an exam with zero scored sheets');
    }

    final now = DateTime.now();
    await _db.transaction(() async {
      await (_db.update(_db.exams)..where((t) => t.id.equals(examId))).write(
        ExamsCompanion(
          status: Value(ExamStatus.approved.dbValue),
          updatedAt: Value(now),
        ),
      );
      final esIds = overview.rankedResults.map((r) => r.examStudent.id).toList();
      await (_db.update(_db.results)
            ..where((t) => t.examStudentId.isIn(esIds)))
          .write(ResultsCompanion(approvedAt: Value(now)));
    });
  }
}
