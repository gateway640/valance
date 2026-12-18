import 'dart:convert';

import 'package:drift/drift.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/database/app_database.dart';
import '../../../core/layout/sheet_layout.dart';
import '../../../core/scoring/bubble_classifier.dart';
import '../../../core/utils/code_codec.dart';
import '../../../core/utils/media_store.dart';
import '../../exams/data/exam_repository.dart';
import '../domain/scan_pipeline_models.dart';

class FlaggedScanDetail {
  const FlaggedScanDetail({
    required this.scan,
    required this.examStudent,
    required this.answers,
  });

  final Scan scan;
  final ExamStudent? examStudent;
  final List<Answer> answers;
}

class ScanSaveResult {
  const ScanSaveResult({
    required this.scanId,
    required this.replacedPrevious,
    required this.requiresStudentPick,
    required this.status,
  });

  final int scanId;
  final bool replacedPrevious;
  final bool requiresStudentPick;
  final String status;
}

class ScanRepository {
  ScanRepository(this._db, this._examRepo);

  final AppDatabase _db;
  final ExamRepository _examRepo;

  Future<List<AnswerKey>> getAnswerKeys(int examId, {String? setName}) {
    final q = _db.select(_db.answerKeys)
      ..where((t) => t.examId.equals(examId));
    if (setName != null) {
      q.where((t) => t.setName.equals(setName));
    }
    q.orderBy([(t) => OrderingTerm.asc(t.question)]);
    return q.get();
  }

  Stream<List<AnswerKey>> watchAnswerKeys(int examId, String setName) {
    return (_db.select(_db.answerKeys)
          ..where(
            (t) => t.examId.equals(examId) & t.setName.equals(setName),
          )
          ..orderBy([(t) => OrderingTerm.asc(t.question)]))
        .watch();
  }

  Future<void> saveAnswerKeysBatch({
    required int examId,
    required String setName,
    required Map<int, ({Set<int> options, bool cancelled})> entries,
  }) async {
    await _db.transaction(() async {
      for (final item in entries.entries) {
        final qNum = item.key;
        final optsJson = jsonEncode(item.value.options.toList()..sort());
        final existing = await (_db.select(_db.answerKeys)
              ..where(
                (t) =>
                    t.examId.equals(examId) &
                    t.setName.equals(setName) &
                    t.question.equals(qNum),
              ))
            .getSingleOrNull();
        if (existing == null) {
          await _db.into(_db.answerKeys).insert(
                AnswerKeysCompanion.insert(
                  examId: examId,
                  setName: setName,
                  question: qNum,
                  correctOptions: optsJson,
                  cancelled: Value(item.value.cancelled),
                ),
              );
        } else {
          await (_db.update(_db.answerKeys)
                ..where((t) => t.id.equals(existing.id)))
              .write(
            AnswerKeysCompanion(
              correctOptions: Value(optsJson),
              cancelled: Value(item.value.cancelled),
            ),
          );
        }
      }
      await _examRepo.cancelApprovalIfNeeded(examId);
    });
    await _examRepo.recalculateAllResults(examId);
  }

  Future<List<Scan>> getScansForExam(int examId) {
    return (_db.select(_db.scans)
          ..where((t) => t.examId.equals(examId))
          ..orderBy([(t) => OrderingTerm.desc(t.scannedAt)]))
        .get();
  }

  Stream<List<Scan>> watchScansForExam(int examId) {
    return (_db.select(_db.scans)
          ..where((t) => t.examId.equals(examId))
          ..orderBy([(t) => OrderingTerm.desc(t.scannedAt)]))
        .watch();
  }

  Future<Scan?> findExistingScan({
    required int examId,
    required int examStudentId,
    required int page,
  }) {
    return (_db.select(_db.scans)
          ..where(
            (t) =>
                t.examId.equals(examId) &
                t.examStudentId.equals(examStudentId) &
                t.page.equals(page),
          ))
        .getSingleOrNull();
  }

  Future<ExamStudent?> findExamStudentByCode({
    required int examId,
    required String studentCode,
  }) {
    return (_db.select(_db.examStudents)
          ..where(
            (t) =>
                t.examId.equals(examId) &
                t.code.equals(studentCode.toUpperCase()),
          ))
        .getSingleOrNull();
  }

  Future<String> _saveWarpedSheetImage({
    required int examId,
    required String tag,
    required Uint8List pngBytes,
  }) {
    return MediaStore.saveBytes(
      category: 'scans/exam_$examId',
      filename: '${tag}_${DateTime.now().millisecondsSinceEpoch}.png',
      bytes: pngBytes,
    );
  }

  Future<String> _saveOriginalPhoto({
    required int examId,
    required String tag,
    required Uint8List rawBytes,
  }) {
    return MediaStore.saveBytes(
      category: 'scans/exam_$examId/original',
      filename: '${tag}_${DateTime.now().millisecondsSinceEpoch}.jpg',
      bytes: rawBytes,
    );
  }

  /// Saves a processed scan frame and its answers atomically immediately after scanning.
  Future<ScanSaveResult> saveScan({
    required Exam exam,
    required OmrFrameResult frameResult,
    required Uint8List pngBytes,
    Uint8List? originalPhotoBytes,
    int? explicitExamStudentId,
    int? explicitPage,
    bool replaceExisting = true,
  }) async {
    final page = explicitPage ?? frameResult.codePayload?.page ?? 1;
    var examStudentId = explicitExamStudentId;
    if (examStudentId == null && frameResult.codePayload != null) {
      final matched = await findExamStudentByCode(
        examId: exam.id,
        studentCode: frameResult.codePayload!.studentCode,
      );
      examStudentId = matched?.id;
    }

    String? setLabel;
    var setNeedsReview = false;
    if (exam.setCount > 0) {
      final sc = frameResult.setClassification;
      if (sc != null &&
          sc.status == SetReadStatus.valid &&
          sc.setIndex != null) {
        setLabel = SheetLayout.setLabels[sc.setIndex!];
      } else {
        setNeedsReview = true;
      }
    }

    final hasFlaggedQuestions =
        frameResult.questions.any((q) => q.flag != AnswerFlag.none);
    final requiresStudentPick = examStudentId == null;

    final tag = '${frameResult.codePayload?.studentCode ?? "manual"}_p$page';
    final imagePath = await _saveWarpedSheetImage(
      examId: exam.id,
      tag: tag,
      pngBytes: pngBytes,
    );
    String? originalImagePath;
    if (originalPhotoBytes != null && originalPhotoBytes.isNotEmpty) {
      originalImagePath = await _saveOriginalPhoto(
        examId: exam.id,
        tag: tag,
        rawBytes: originalPhotoBytes,
      );
    }

    final scanId = await _db.transaction(() async {
      if (replaceExisting && examStudentId != null) {
        final oldScans = await (_db.select(_db.scans)
              ..where(
                (t) =>
                    t.examId.equals(exam.id) &
                    t.examStudentId.equals(examStudentId!) &
                    t.page.equals(page),
              ))
            .get();
        for (final old in oldScans) {
          await MediaStore.deleteFile(old.imagePath);
          await MediaStore.deleteFile(old.originalImagePath);
          await (_db.delete(_db.scans)..where((t) => t.id.equals(old.id))).go();
        }
      }

      // Compute initial status (`flagged` if any flags/unassigned/missing-set, else `incomplete` or `ok`).
      var status = 'ok';
      if (hasFlaggedQuestions || setNeedsReview || requiresStudentPick) {
        status = 'flagged';
      }

      final newScanId = await _db.into(_db.scans).insert(
            ScansCompanion.insert(
              examId: exam.id,
              examStudentId: Value(examStudentId),
              page: page,
              setLabel: Value(setLabel),
              imagePath: imagePath,
              originalImagePath: Value(originalImagePath),
              sheetQuality: Value(frameResult.sheetQuality),
              status: status,
              scannedAt: Value(DateTime.now()),
            ),
          );

      for (final q in frameResult.questions) {
        await _db.into(_db.answers).insert(
              AnswersCompanion.insert(
                scanId: newScanId,
                question: q.questionNumber,
                detectedOptions: jsonEncode(q.detectedOptions),
                finalOptions: jsonEncode(q.detectedOptions),
                fillScores: jsonEncode(q.fillScores),
                status: Value(q.omrStatus.name),
                confidence: Value(q.confidence),
                reviewed: const Value(false),
                flag: Value(q.flag.dbValue),
              ),
            );
      }

      if (exam.status == ExamStatus.draft.dbValue ||
          exam.status == ExamStatus.sheetsGenerated.dbValue) {
        await (_db.update(_db.exams)..where((t) => t.id.equals(exam.id))).write(
          ExamsCompanion(
            status: Value(ExamStatus.scanning.dbValue),
            updatedAt: Value(DateTime.now()),
          ),
        );
      } else {
        await _examRepo.cancelApprovalIfNeeded(exam.id);
      }

      if (examStudentId != null) {
        await _refreshStudentScanStatuses(exam, examStudentId);
      }

      return newScanId;
    });

    await _examRepo.recalculateAllResults(exam.id);

    final saved = await (_db.select(_db.scans)
          ..where((t) => t.id.equals(scanId)))
        .getSingle();

    return ScanSaveResult(
      scanId: scanId,
      replacedPrevious: replaceExisting && examStudentId != null,
      requiresStudentPick: requiresStudentPick,
      status: saved.status,
    );
  }

  /// Binds a spare or failed-code scan to a concrete [Student] (creating/updating an ExamStudent row).
  Future<void> assignScanToStudent({
    required Exam exam,
    required int scanId,
    required Student student,
  }) async {
    await _db.transaction(() async {
      final scan = await (_db.select(_db.scans)
            ..where((t) => t.id.equals(scanId)))
          .getSingle();

      // Check if student already has an ExamStudent slot in this exam.
      var examStudent = await (_db.select(_db.examStudents)
            ..where(
              (t) =>
                  t.examId.equals(exam.id) & t.studentId.equals(student.id),
            ))
          .getSingleOrNull();

      if (examStudent == null && scan.examStudentId != null) {
        // Bind existing unassigned spare ExamStudent slot directly to this student.
        final slot = await (_db.select(_db.examStudents)
              ..where((t) => t.id.equals(scan.examStudentId!)))
            .getSingleOrNull();
        if (slot != null && slot.isSpare && slot.studentId == null) {
          await (_db.update(_db.examStudents)
                ..where((t) => t.id.equals(slot.id)))
              .write(
            ExamStudentsCompanion(
              studentId: Value(student.id),
              snapshotPin: Value(student.pin),
              snapshotName: Value(student.name),
              snapshotYear: Value(student.year),
              snapshotBranch: Value(student.branch),
              snapshotSection: Value(student.classSection),
              snapshotParentPhone: Value(student.parentPhone),
              snapshotConsent: Value(student.consent),
              snapshotPhotoPath: Value(student.photoPath),
            ),
          );
          examStudent = await (_db.select(_db.examStudents)
                ..where((t) => t.id.equals(slot.id)))
              .getSingle();
        }
      }

      if (examStudent == null) {
        final existingCodes = (await _examRepo.getExamStudents(exam.id))
            .map((e) => e.code.toUpperCase())
            .toSet();
        final newCode = CodeCodec.generateUniqueCode6(existingCodes);
        final esId = await _db.into(_db.examStudents).insert(
              ExamStudentsCompanion.insert(
                examId: exam.id,
                studentId: Value(student.id),
                code: newCode,
                isSpare: const Value(true),
                snapshotPin: Value(student.pin),
                snapshotName: Value(student.name),
                snapshotYear: Value(student.year),
                snapshotBranch: Value(student.branch),
                snapshotSection: Value(student.classSection),
                snapshotParentPhone: Value(student.parentPhone),
                snapshotConsent: Value(student.consent),
                snapshotPhotoPath: Value(student.photoPath),
              ),
            );
        examStudent = await (_db.select(_db.examStudents)
              ..where((t) => t.id.equals(esId)))
            .getSingle();
      }

      // Remove any previous scan for the same student + page before reassigning.
      final conflicts = await (_db.select(_db.scans)
            ..where(
              (t) =>
                  t.examId.equals(exam.id) &
                  t.examStudentId.equals(examStudent!.id) &
                  t.page.equals(scan.page) &
                  t.id.isNotValue(scanId),
            ))
          .get();
      for (final c in conflicts) {
        await (_db.delete(_db.scans)..where((t) => t.id.equals(c.id))).go();
      }

      await (_db.update(_db.scans)..where((t) => t.id.equals(scanId))).write(
        ScansCompanion(examStudentId: Value(examStudent.id)),
      );

      await _examRepo.cancelApprovalIfNeeded(exam.id);
      await _refreshStudentScanStatuses(exam, examStudent.id);
    });

    await _examRepo.recalculateAllResults(exam.id);
  }

  /// Resolves or corrects an individual answer during Stage 10 Human Review.
  Future<void> updateAnswerFinalOptions({
    required Exam exam,
    required int scanId,
    required int answerId,
    required List<int> finalOptions,
    String? resolvedStatus,
  }) async {
    final nextStatus = resolvedStatus ??
        (finalOptions.isEmpty
            ? 'blank'
            : (finalOptions.length >= 2 ? 'multiple' : 'marked'));
    await _db.transaction(() async {
      await (_db.update(_db.answers)..where((t) => t.id.equals(answerId))).write(
        AnswersCompanion(
          finalOptions: Value(jsonEncode(finalOptions)),
          status: Value(nextStatus),
          reviewed: const Value(true),
          flag: const Value('none'),
        ),
      );

      final scan = await (_db.select(_db.scans)
            ..where((t) => t.id.equals(scanId)))
          .getSingle();
      await _examRepo.cancelApprovalIfNeeded(exam.id);
      if (scan.examStudentId != null) {
        await _refreshStudentScanStatuses(exam, scan.examStudentId!);
      } else {
        await _refreshSingleScanStatus(exam, scanId);
      }
    });

    await _examRepo.recalculateAllResults(exam.id);
  }

  /// Resolves or corrects an answer by `(scanId, questionNumber)` directly
  /// when tapping a question row on the cropped sheet overlay.
  Future<void> updateAnswerForQuestion({
    required Exam exam,
    required int scanId,
    required int questionNumber,
    required List<int> finalOptions,
    String? resolvedStatus,
  }) async {
    final row = await (_db.select(_db.answers)
          ..where(
            (t) =>
                t.scanId.equals(scanId) & t.question.equals(questionNumber),
          ))
        .getSingleOrNull();
    if (row == null) return;
    await updateAnswerFinalOptions(
      exam: exam,
      scanId: scanId,
      answerId: row.id,
      finalOptions: finalOptions,
      resolvedStatus: resolvedStatus,
    );
  }

  /// Resolves or changes the set label (A-D) for a scan during Review.
  Future<void> updateScanSetLabel({
    required Exam exam,
    required int scanId,
    required String setLabel,
  }) async {
    await _db.transaction(() async {
      final scan = await (_db.select(_db.scans)
            ..where((t) => t.id.equals(scanId)))
          .getSingle();
      if (scan.examStudentId != null) {
        await (_db.update(_db.scans)
              ..where(
                (t) =>
                    t.examId.equals(exam.id) &
                    t.examStudentId.equals(scan.examStudentId!),
              ))
            .write(ScansCompanion(setLabel: Value(setLabel)));
        await _refreshStudentScanStatuses(exam, scan.examStudentId!);
      } else {
        await (_db.update(_db.scans)..where((t) => t.id.equals(scanId)))
            .write(ScansCompanion(setLabel: Value(setLabel)));
        await _refreshSingleScanStatus(exam, scanId);
      }
      await _examRepo.cancelApprovalIfNeeded(exam.id);
    });
    await _examRepo.recalculateAllResults(exam.id);
  }

  Future<void> deleteScan(Exam exam, int scanId) async {
    await _db.transaction(() async {
      final scan = await (_db.select(_db.scans)
            ..where((t) => t.id.equals(scanId)))
          .getSingleOrNull();
      if (scan == null) return;
      await MediaStore.deleteFile(scan.imagePath);
      await MediaStore.deleteFile(scan.originalImagePath);
      await (_db.delete(_db.scans)..where((t) => t.id.equals(scanId))).go();
      await _examRepo.cancelApprovalIfNeeded(exam.id);
      if (scan.examStudentId != null) {
        await _refreshStudentScanStatuses(exam, scan.examStudentId!);
      }
    });
    await _examRepo.recalculateAllResults(exam.id);
  }

  Stream<List<FlaggedScanDetail>> watchReviewQueue(int examId) {
    return _db.customSelect(
      'SELECT 1',
      readsFrom: {_db.scans, _db.answers, _db.examStudents},
    ).watch().asyncMap((_) => getReviewQueue(examId));
  }

  Future<List<FlaggedScanDetail>> getReviewQueue(int examId) async {
    final scans = await (_db.select(_db.scans)
          ..where((t) => t.examId.equals(examId))
          ..orderBy([(t) => OrderingTerm.desc(t.scannedAt)]))
        .get();

    final examStudents = await _examRepo.getExamStudents(examId);
    final byEsId = {for (final es in examStudents) es.id: es};

    final details = <FlaggedScanDetail>[];
    for (final sc in scans) {
      final ans = await (_db.select(_db.answers)
            ..where((t) => t.scanId.equals(sc.id))
            ..orderBy([(t) => OrderingTerm.asc(t.question)]))
          .get();
      details.add(
        FlaggedScanDetail(
          scan: sc,
          examStudent: sc.examStudentId != null ? byEsId[sc.examStudentId!] : null,
          answers: ans,
        ),
      );
    }
    return details;
  }

  Future<void> _refreshSingleScanStatus(Exam exam, int scanId) async {
    final scan = await (_db.select(_db.scans)
          ..where((t) => t.id.equals(scanId)))
        .getSingle();
    final ans = await (_db.select(_db.answers)
          ..where((t) => t.scanId.equals(scanId)))
        .get();
    final hasFlags = ans.any((a) => a.flag != 'none');
    final needsSet = exam.setCount > 0 &&
        (scan.setLabel == null || scan.setLabel!.isEmpty);
    final unassigned = scan.examStudentId == null;
    final nextStatus =
        (hasFlags || needsSet || unassigned) ? 'flagged' : 'ok';
    await (_db.update(_db.scans)..where((t) => t.id.equals(scanId)))
        .write(ScansCompanion(status: Value(nextStatus)));
  }

  Future<void> _refreshStudentScanStatuses(Exam exam, int examStudentId) async {
    final requiredPages =
        exam.questionCount > AppConstants.maxQuestionsPerPage ? 2 : 1;
    final scans = await (_db.select(_db.scans)
          ..where(
            (t) =>
                t.examId.equals(exam.id) &
                t.examStudentId.equals(examStudentId),
          ))
        .get();
    final pagesPresent = scans.map((s) => s.page).toSet();
    final hasAllPages = List.generate(requiredPages, (i) => i + 1)
        .every(pagesPresent.contains);

    for (final sc in scans) {
      final ans = await (_db.select(_db.answers)
            ..where((t) => t.scanId.equals(sc.id)))
          .get();
      final hasFlags = ans.any((a) => a.flag != 'none');
      final needsSet = exam.setCount > 0 &&
          (sc.setLabel == null || sc.setLabel!.isEmpty);
      String status;
      if (hasFlags || needsSet) {
        status = 'flagged';
      } else if (!hasAllPages) {
        status = 'incomplete';
      } else {
        status = 'ok';
      }
      await (_db.update(_db.scans)..where((t) => t.id.equals(sc.id)))
          .write(ScansCompanion(status: Value(status)));
    }
  }
}
