import 'dart:convert';

import 'package:drift/drift.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/database/app_database.dart';
import '../../../core/scoring/bubble_classifier.dart';
import '../../../core/scoring/exam_scorer.dart';
import '../../../core/utils/code_codec.dart';

class ExamSectionInput {
  const ExamSectionInput({
    required this.name,
    required this.fromQ,
    required this.toQ,
    required this.marksCorrectHundredths,
    required this.marksNegativeHundredths,
  });

  final String name;
  final int fromQ;
  final int toQ;
  final int marksCorrectHundredths;
  final int marksNegativeHundredths;
}

class ExamProgressStats {
  const ExamProgressStats({
    required this.assignedStudents,
    required this.spareSheets,
    required this.answerKeyCount,
    required this.expectedKeyEntries,
    required this.scannedStudentsCount,
    required this.flaggedScansCount,
    required this.incompleteScansCount,
    required this.scoredStudentsCount,
  });

  final int assignedStudents;
  final int spareSheets;
  final int answerKeyCount;
  final int expectedKeyEntries;
  final int scannedStudentsCount;
  final int flaggedScansCount;
  final int incompleteScansCount;
  final int scoredStudentsCount;
}

class ExamRepository {
  ExamRepository(this._db);

  final AppDatabase _db;

  Stream<List<Exam>> watchAllExams() {
    return (_db.select(_db.exams)
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
        .watch();
  }

  Stream<Exam?> watchExam(int examId) {
    return (_db.select(_db.exams)..where((t) => t.id.equals(examId)))
        .watchSingleOrNull();
  }

  Future<Exam?> getExam(int examId) {
    return (_db.select(_db.exams)..where((t) => t.id.equals(examId)))
        .getSingleOrNull();
  }

  Future<List<ExamSection>> getSections(int examId) {
    return (_db.select(_db.examSections)
          ..where((t) => t.examId.equals(examId))
          ..orderBy([(t) => OrderingTerm.asc(t.fromQ)]))
        .get();
  }

  Stream<List<ExamSection>> watchSections(int examId) {
    return (_db.select(_db.examSections)
          ..where((t) => t.examId.equals(examId))
          ..orderBy([(t) => OrderingTerm.asc(t.fromQ)]))
        .watch();
  }

  Future<List<ExamStudent>> getExamStudents(int examId, {bool? isSpare}) {
    final q = _db.select(_db.examStudents)
      ..where((t) => t.examId.equals(examId));
    if (isSpare != null) {
      q.where((t) => t.isSpare.equals(isSpare));
    }
    q.orderBy([
      (t) => OrderingTerm.asc(t.isSpare),
      (t) => OrderingTerm.asc(t.snapshotPin),
      (t) => OrderingTerm.asc(t.id),
    ]);
    return q.get();
  }

  Stream<List<ExamStudent>> watchExamStudents(int examId) {
    return (_db.select(_db.examStudents)
          ..where((t) => t.examId.equals(examId))
          ..orderBy([
            (t) => OrderingTerm.asc(t.isSpare),
            (t) => OrderingTerm.asc(t.snapshotPin),
            (t) => OrderingTerm.asc(t.id),
          ]))
        .watch();
  }

  Future<int> createExam({
    required String name,
    required String type,
    required String subject,
    required DateTime examDate,
    required int questionCount,
    required int optionCount,
    required int setCount,
    required SheetCodeType codeType,
    required bool includePhoto,
    required List<ExamSectionInput> sections,
    required List<Student> students,
    Map<int, String> roomByStudentId = const {},
  }) async {
    return _db.transaction(() async {
      final existingExams = await _db.select(_db.exams).get();
      final existingExamCodes =
          existingExams.map((e) => e.code.toUpperCase()).toSet();
      final examCode = CodeCodec.generateUniqueCode6(existingExamCodes);

      final effectivePhoto =
          codeType == SheetCodeType.code128 ? false : includePhoto;

      final examId = await _db.into(_db.exams).insert(
            ExamsCompanion.insert(
              code: examCode,
              name: name.trim(),
              type: Value(type.trim()),
              subject: subject.trim(),
              examDate: examDate,
              questionCount: questionCount,
              optionCount: optionCount,
              setCount: Value(setCount),
              codeType: Value(codeType.dbValue),
              includePhoto: Value(effectivePhoto),
              layoutVersion: const Value(AppConstants.currentLayoutVersion),
              status: Value(ExamStatus.draft.dbValue),
              createdAt: Value(DateTime.now()),
              updatedAt: Value(DateTime.now()),
            ),
          );

      for (final sec in sections) {
        await _db.into(_db.examSections).insert(
              ExamSectionsCompanion.insert(
                examId: examId,
                name: sec.name.trim(),
                fromQ: sec.fromQ,
                toQ: sec.toQ,
                marksCorrect: sec.marksCorrectHundredths,
                marksNegative: Value(sec.marksNegativeHundredths),
              ),
            );
      }

      final usedStudentCodes = <String>{};
      for (final student in students) {
        final studentCode = CodeCodec.generateUniqueCode6(usedStudentCodes);
        await _db.into(_db.examStudents).insert(
              ExamStudentsCompanion.insert(
                examId: examId,
                studentId: Value(student.id),
                code: studentCode,
                isSpare: const Value(false),
                snapshotPin: Value(student.pin),
                snapshotName: Value(student.name),
                snapshotYear: Value(student.year),
                snapshotBranch: Value(student.branch),
                snapshotSection: Value(student.classSection),
                snapshotRoom: Value(roomByStudentId[student.id] ?? ''),
                snapshotParentPhone: Value(student.parentPhone),
                snapshotConsent: Value(student.consent),
                snapshotPhotoPath: Value(student.photoPath),
              ),
            );
      }

      return examId;
    });
  }

  /// Creates [count] spare sheet placeholders for [examId] and returns them.
  Future<List<ExamStudent>> ensureSpareSheets(int examId, int count) async {
    return _db.transaction(() async {
      final existing = await getExamStudents(examId);
      final usedCodes = existing.map((e) => e.code.toUpperCase()).toSet();
      final existingSpares = existing.where((e) => e.isSpare && e.studentId == null).toList();

      if (existingSpares.length >= count) {
        return existingSpares.take(count).toList();
      }

      final needed = count - existingSpares.length;
      for (var i = 0; i < needed; i++) {
        final code = CodeCodec.generateUniqueCode6(usedCodes);
        final id = await _db.into(_db.examStudents).insert(
              ExamStudentsCompanion.insert(
                examId: examId,
                studentId: const Value(null),
                code: code,
                isSpare: const Value(true),
              ),
            );
        final row = await (_db.select(_db.examStudents)
              ..where((t) => t.id.equals(id)))
            .getSingle();
        existingSpares.add(row);
      }
      return existingSpares;
    });
  }

  /// Marks sheets as generated (locking layout, question count, and options).
  Future<void> markSheetsGenerated(int examId) async {
    final exam = await getExam(examId);
    if (exam == null) return;
    if (exam.status == ExamStatus.draft.dbValue) {
      await (_db.update(_db.exams)..where((t) => t.id.equals(examId))).write(
        ExamsCompanion(
          status: Value(ExamStatus.sheetsGenerated.dbValue),
          updatedAt: Value(DateTime.now()),
        ),
      );
    }
  }

  /// Updates editable sections (marking stays editable even after export).
  /// Cancels approval if already approved, and recalculates results.
  Future<void> updateExamSections({
    required int examId,
    required List<ExamSectionInput> sections,
  }) async {
    await _db.transaction(() async {
      await (_db.delete(_db.examSections)
            ..where((t) => t.examId.equals(examId)))
          .go();
      for (final sec in sections) {
        await _db.into(_db.examSections).insert(
              ExamSectionsCompanion.insert(
                examId: examId,
                name: sec.name.trim(),
                fromQ: sec.fromQ,
                toQ: sec.toQ,
                marksCorrect: sec.marksCorrectHundredths,
                marksNegative: Value(sec.marksNegativeHundredths),
              ),
            );
      }
      await cancelApprovalIfNeeded(examId);
    });
    await recalculateAllResults(examId);
  }

  /// Updates structural exam fields ONLY while exam is still in draft.
  Future<void> updateDraftStructure({
    required int examId,
    required String name,
    required String type,
    required String subject,
    required DateTime examDate,
    required int questionCount,
    required int optionCount,
    required int setCount,
    required SheetCodeType codeType,
    required bool includePhoto,
  }) async {
    final exam = await getExam(examId);
    if (exam == null) throw StateError('Exam not found');
    if (exam.status != ExamStatus.draft.dbValue) {
      throw StateError(
        'Cannot change question count, options, or layout after sheets are exported',
      );
    }
    await (_db.update(_db.exams)..where((t) => t.id.equals(examId))).write(
      ExamsCompanion(
        name: Value(name.trim()),
        type: Value(type.trim()),
        subject: Value(subject.trim()),
        examDate: Value(examDate),
        questionCount: Value(questionCount),
        optionCount: Value(optionCount),
        setCount: Value(setCount),
        codeType: Value(codeType.dbValue),
        includePhoto: Value(
          codeType == SheetCodeType.code128 ? false : includePhoto,
        ),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  /// Editing approved results, keys, or marking cancels approval.
  Future<void> cancelApprovalIfNeeded(int examId) async {
    final exam = await getExam(examId);
    if (exam == null) return;
    if (exam.status == ExamStatus.approved.dbValue) {
      await (_db.update(_db.exams)..where((t) => t.id.equals(examId))).write(
        ExamsCompanion(
          status: Value(ExamStatus.scanning.dbValue),
          updatedAt: Value(DateTime.now()),
        ),
      );
      final studentIds = (await getExamStudents(examId)).map((e) => e.id).toList();
      if (studentIds.isNotEmpty) {
        await (_db.update(_db.results)
              ..where((t) => t.examStudentId.isIn(studentIds)))
            .write(const ResultsCompanion(approvedAt: Value(null)));
      }
    }
  }

  /// Recalculates all student results for [examId] from stored scans, answers, keys, and sections.
  Future<void> recalculateAllResults(int examId) async {
    final exam = await getExam(examId);
    if (exam == null) return;
    final sections = (await getSections(examId))
        .map(
          (s) => SectionMarkingSpec(
            name: s.name,
            fromQ: s.fromQ,
            toQ: s.toQ,
            marksCorrectHundredths: s.marksCorrect,
            marksNegativeHundredths: s.marksNegative,
          ),
        )
        .toList();
    final keyRows = await (_db.select(_db.answerKeys)
          ..where((t) => t.examId.equals(examId)))
        .get();
    final keysBySet = <String, Map<int, AnswerKeyEntry>>{};
    for (final k in keyRows) {
      final opts = (jsonDecode(k.correctOptions) as List<dynamic>)
          .map((e) => (e as num).toInt())
          .toSet();
      keysBySet.putIfAbsent(k.setName, () => {})[k.question] = AnswerKeyEntry(
        question: k.question,
        correctOptions: opts,
        cancelled: k.cancelled,
      );
    }

    final requiredPages =
        exam.questionCount > AppConstants.maxQuestionsPerPage ? 2 : 1;
    final examStudents = await getExamStudents(examId);
    final scans = await (_db.select(_db.scans)
          ..where((t) => t.examId.equals(examId)))
        .get();

    final scansByStudent = <int, List<Scan>>{};
    for (final sc in scans) {
      if (sc.examStudentId == null) continue;
      scansByStudent.putIfAbsent(sc.examStudentId!, () => []).add(sc);
    }

    await _db.transaction(() async {
      for (final es in examStudents) {
        final stScans = scansByStudent[es.id] ?? const [];
        final pagesPresent = stScans.map((s) => s.page).toSet();
        final isComplete = pagesPresent.length >= requiredPages &&
            List.generate(requiredPages, (i) => i + 1).every(pagesPresent.contains);

        if (!isComplete || stScans.isEmpty) {
          // Incomplete or absent: do not keep stale result.
          await (_db.delete(_db.results)
                ..where((t) => t.examStudentId.equals(es.id)))
              .go();
          continue;
        }

        // Determine effective set name.
        var setName = 'none';
        if (exam.setCount > 0) {
          final page1Scan = stScans.where((s) => s.page == 1).firstOrNull;
          final resolvedSet = page1Scan?.setLabel ??
              stScans.map((s) => s.setLabel).whereType<String>().firstOrNull;
          if (resolvedSet == null || resolvedSet.isEmpty) {
            // Set bubble unresolved -> cannot score until fixed!
            await (_db.delete(_db.results)
                  ..where((t) => t.examStudentId.equals(es.id)))
                .go();
            continue;
          }
          setName = resolvedSet;
        }

        // Gather all stored answers across pages.
        final scanIds = stScans.map((s) => s.id).toList();
        final answerRows = await (_db.select(_db.answers)
              ..where((t) => t.scanId.isIn(scanIds)))
            .get();

        final answersMap = <int, StudentAnswerInput>{};
        for (final a in answerRows) {
          final opts = (jsonDecode(a.finalOptions) as List<dynamic>)
              .map((e) => (e as num).toInt())
              .toList();
          answersMap[a.question] = StudentAnswerInput(
            question: a.question,
            finalOptions: opts,
            flag: AnswerFlag.fromDb(a.flag),
          );
        }

        final keyMap = keysBySet[setName] ?? const {};
        final summary = ExamScorer.score(
          questionCount: exam.questionCount,
          sections: sections,
          answerKeyByQuestion: keyMap,
          answersByQuestion: answersMap,
        );

        final existingResult = await (_db.select(_db.results)
              ..where((t) => t.examStudentId.equals(es.id)))
            .getSingleOrNull();

        if (existingResult == null) {
          await _db.into(_db.results).insert(
                ResultsCompanion.insert(
                  examStudentId: es.id,
                  correct: summary.correct,
                  wrong: summary.wrong,
                  blank: summary.blank,
                  cancelled: Value(summary.cancelled),
                  score: summary.scoreHundredths,
                  maxScore: summary.maxScoreHundredths,
                  approvedAt: Value(
                    exam.status == ExamStatus.approved.dbValue
                        ? DateTime.now()
                        : null,
                  ),
                ),
              );
        } else {
          await (_db.update(_db.results)
                ..where((t) => t.id.equals(existingResult.id)))
              .write(
            ResultsCompanion(
              correct: Value(summary.correct),
              wrong: Value(summary.wrong),
              blank: Value(summary.blank),
              cancelled: Value(summary.cancelled),
              score: Value(summary.scoreHundredths),
              maxScore: Value(summary.maxScoreHundredths),
            ),
          );
        }
      }
    });
  }

  Stream<ExamProgressStats> watchExamProgress(int examId) {
    return _db.customSelect(
      'SELECT 1',
      readsFrom: {
        _db.exams,
        _db.examStudents,
        _db.answerKeys,
        _db.scans,
        _db.answers,
        _db.results,
      },
    ).watch().asyncMap((_) => getExamProgress(examId));
  }

  Future<ExamProgressStats> getExamProgress(int examId) async {
    final exam = await getExam(examId);
    if (exam == null) {
      return const ExamProgressStats(
        assignedStudents: 0,
        spareSheets: 0,
        answerKeyCount: 0,
        expectedKeyEntries: 0,
        scannedStudentsCount: 0,
        flaggedScansCount: 0,
        incompleteScansCount: 0,
        scoredStudentsCount: 0,
      );
    }

    final students = await getExamStudents(examId);
    final assigned = students.where((s) => !s.isSpare || s.studentId != null).length;
    final spares = students.where((s) => s.isSpare && s.studentId == null).length;

    final keys = await (_db.select(_db.answerKeys)
          ..where((t) => t.examId.equals(examId)))
        .get();
    final setMult = exam.setCount == 0 ? 1 : exam.setCount;
    final expectedKeys = exam.questionCount * setMult;

    final scans = await (_db.select(_db.scans)
          ..where((t) => t.examId.equals(examId)))
        .get();
    final scannedStudents = scans
        .map((s) => s.examStudentId)
        .whereType<int>()
        .toSet()
        .length;
    final flagged = scans.where((s) => s.status == 'flagged').length;
    final incomplete = scans.where((s) => s.status == 'incomplete').length;

    final studentIds = students.map((e) => e.id).toList();
    final results = studentIds.isEmpty
        ? <Result>[]
        : await (_db.select(_db.results)
              ..where((t) => t.examStudentId.isIn(studentIds)))
            .get();

    return ExamProgressStats(
      assignedStudents: assigned,
      spareSheets: spares,
      answerKeyCount: keys.length,
      expectedKeyEntries: expectedKeys,
      scannedStudentsCount: scannedStudents,
      flaggedScansCount: flagged,
      incompleteScansCount: incomplete,
      scoredStudentsCount: results.length,
    );
  }

  Future<void> deleteExam(int examId) async {
    await (_db.delete(_db.exams)..where((t) => t.id.equals(examId))).go();
  }

  /// Duplicates an existing exam's configuration, marking sections, enrolled
  /// students, and optional answer keys into a fresh draft exam.
  Future<int> duplicateExam({
    required int sourceExamId,
    String? newName,
    bool includeAnswerKeys = true,
  }) async {
    final source = await getExam(sourceExamId);
    if (source == null) throw StateError('Source exam not found');
    final sections = await getSections(sourceExamId);
    final examStudents = await getExamStudents(sourceExamId);
    final keys = includeAnswerKeys
        ? await (_db.select(_db.answerKeys)
              ..where((t) => t.examId.equals(sourceExamId)))
            .get()
        : const <AnswerKey>[];

    return _db.transaction(() async {
      final existingExams = await _db.select(_db.exams).get();
      final existingExamCodes =
          existingExams.map((e) => e.code.toUpperCase()).toSet();
      final nextCode = CodeCodec.generateUniqueCode6(existingExamCodes);
      final targetName =
          (newName != null && newName.trim().isNotEmpty)
              ? newName.trim()
              : '${source.name} (Copy)';

      final newExamId = await _db.into(_db.exams).insert(
            ExamsCompanion.insert(
              code: nextCode,
              name: targetName,
              type: Value(source.type),
              subject: source.subject,
              examDate: DateTime.now(),
              questionCount: source.questionCount,
              optionCount: source.optionCount,
              setCount: Value(source.setCount),
              codeType: Value(source.codeType),
              includePhoto: Value(source.includePhoto),
              layoutVersion: Value(source.layoutVersion),
              status: Value(ExamStatus.draft.dbValue),
              createdAt: Value(DateTime.now()),
              updatedAt: Value(DateTime.now()),
            ),
          );

      for (final sec in sections) {
        await _db.into(_db.examSections).insert(
              ExamSectionsCompanion.insert(
                examId: newExamId,
                name: sec.name,
                fromQ: sec.fromQ,
                toQ: sec.toQ,
                marksCorrect: sec.marksCorrect,
                marksNegative: Value(sec.marksNegative),
              ),
            );
      }

      for (final k in keys) {
        await _db.into(_db.answerKeys).insert(
              AnswerKeysCompanion.insert(
                examId: newExamId,
                setName: k.setName,
                question: k.question,
                correctOptions: k.correctOptions,
                cancelled: Value(k.cancelled),
              ),
            );
      }

      final usedCodes = <String>{};
      for (final es in examStudents) {
        if (es.isSpare && es.studentId == null) continue;
        final code = CodeCodec.generateUniqueCode6(usedCodes);
        await _db.into(_db.examStudents).insert(
              ExamStudentsCompanion.insert(
                examId: newExamId,
                studentId: Value(es.studentId),
                code: code,
                isSpare: Value(es.isSpare),
                snapshotPin: Value(es.snapshotPin),
                snapshotName: Value(es.snapshotName),
                snapshotYear: Value(es.snapshotYear),
                snapshotBranch: Value(es.snapshotBranch),
                snapshotSection: Value(es.snapshotSection),
                snapshotRoom: Value(es.snapshotRoom),
                snapshotParentPhone: Value(es.snapshotParentPhone),
                snapshotConsent: Value(es.snapshotConsent),
                snapshotPhotoPath: Value(es.snapshotPhotoPath),
              ),
            );
      }
      return newExamId;
    });
  }
}
