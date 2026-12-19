import 'dart:convert';

import 'package:drift/drift.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/database/app_database.dart';
import '../../exams/data/exam_repository.dart';

class RankedStudentResult {
  const RankedStudentResult({
    required this.rank,
    required this.examStudent,
    required this.result,
  });

  final int rank;
  final ExamStudent examStudent;
  final Result result;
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

  double get accuracyPercent =>
      attemptedCount == 0 ? 0.0 : (correctCount / attemptedCount) * 100.0;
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
    required this.highestHundredths,
    required this.lowestHundredths,
    required this.maxPossibleHundredths,
    required this.flaggedScansCount,
    required this.incompleteScansCount,
    required this.unassignedScansCount,
    required this.questionAnalysis,
    this.sectionAnalysis = const [],
  });

  final Exam exam;
  final List<RankedStudentResult> rankedResults;
  final List<ExamStudent> absentStudents;
  final int averageHundredths;
  final int highestHundredths;
  final int lowestHundredths;
  final int maxPossibleHundredths;
  final int flaggedScansCount;
  final int incompleteScansCount;
  final int unassignedScansCount;
  final List<QuestionAnalysisItem> questionAnalysis;
  final List<SectionAnalysisItem> sectionAnalysis;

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
    for (var i = 0; i < results.length; i++) {
      final r = results[i];
      if (prevScore == null || r.score != prevScore) {
        currentRank = i + 1;
        prevScore = r.score;
      }
      final es = esById[r.examStudentId];
      if (es != null) {
        ranked.add(RankedStudentResult(rank: currentRank, examStudent: es, result: r));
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
    var highest = 0;
    var lowest = 0;
    if (ranked.isNotEmpty) {
      var sum = 0;
      highest = ranked.first.result.score;
      lowest = ranked.first.result.score;
      for (final rr in ranked) {
        sum += rr.result.score;
        if (rr.result.score > highest) highest = rr.result.score;
        if (rr.result.score < lowest) lowest = rr.result.score;
      }
      avg = (sum / ranked.length).round();
    }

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

    return ExamResultsOverview(
      exam: exam,
      rankedResults: ranked,
      absentStudents: absent,
      averageHundredths: avg,
      highestHundredths: highest,
      lowestHundredths: lowest,
      maxPossibleHundredths: maxPossible,
      flaggedScansCount: flaggedCount,
      incompleteScansCount: incompleteCount,
      unassignedScansCount: unassignedCount,
      questionAnalysis: analysis,
      sectionAnalysis: secAnalysis,
    );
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
