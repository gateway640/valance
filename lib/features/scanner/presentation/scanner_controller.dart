import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/database/app_database.dart';
import '../../../core/layout/sheet_layout.dart';
import '../../../core/scoring/exam_scorer.dart';
import '../../../core/scoring/omr_thresholds.dart';
import '../data/scan_repository.dart';
import '../domain/omr_frame_processor.dart';
import '../domain/scan_pipeline_models.dart';

final answerKeysStreamProvider = StreamProvider.family<List<AnswerKey>,
    ({int examId, String setName})>((ref, args) {
  return ref
      .watch(scanRepositoryProvider)
      .watchAnswerKeys(args.examId, args.setName);
});

final examScansStreamProvider =
    StreamProvider.family<List<Scan>, int>((ref, examId) {
  return ref.watch(scanRepositoryProvider).watchScansForExam(examId);
});

final reviewQueueStreamProvider =
    StreamProvider.family<List<FlaggedScanDetail>, int>((ref, examId) {
  return ref.watch(scanRepositoryProvider).watchReviewQueue(examId);
});

class ScannerController extends Notifier<AsyncValue<void>> {
  @override
  AsyncValue<void> build() => const AsyncData(null);

  OmrFrameProcessor get processor => ref.read(omrFrameProcessorProvider);

  Future<void> warmUpScanner() async {
    await processor.warmUp();
  }

  Future<void> saveAnswerKeys({
    required int examId,
    required String setName,
    required Map<int, ({Set<int> options, bool cancelled})> entries,
  }) async {
    state = const AsyncLoading();
    try {
      await ref.read(scanRepositoryProvider).saveAnswerKeysBatch(
            examId: examId,
            setName: setName,
            entries: entries,
          );
      if (!ref.mounted) return;
      state = const AsyncData(null);
    } catch (e, st) {
      if (!ref.mounted) return;
      state = AsyncError(e, st);
      rethrow;
    }
  }

  /// Scans a filled physical OMR sheet image as an answer key for [setName].
  Future<({OmrFrameResult frame, Map<int, ({Set<int> options, bool cancelled})> parsedKeys})>
      scanKeySheetFromBytes({
    required Exam exam,
    required Uint8List imageBytes,
  }) async {
    final layout = SheetLayout(
      questionCount: exam.questionCount,
      optionCount: exam.optionCount,
      setCount: exam.setCount,
      codeType: SheetCodeType.fromDb(exam.codeType),
      includePhoto: exam.includePhoto,
      version: exam.layoutVersion,
    );
    final frame = await processor.processEncodedImage(
      imageBytes,
      layout: layout,
      thresholds: const OmrThresholds(),
      expectedExamCode: null,
      encodeWarpedPng: false,
    );

    final parsed = <int, ({Set<int> options, bool cancelled})>{};
    for (final q in frame.questions) {
      if (q.detectedOptions.isNotEmpty) {
        parsed[q.questionNumber] = (
          options: q.detectedOptions.toSet(),
          cancelled: false,
        );
      }
    }
    return (frame: frame, parsedKeys: parsed);
  }

  Future<ScanSaveResult> saveScannedSheet({
    required Exam exam,
    required OmrFrameResult frameResult,
    required Uint8List pngBytes,
    Uint8List? originalPhotoBytes,
    int? explicitExamStudentId,
    int? explicitPage,
    bool replaceExisting = true,
  }) {
    return ref.read(scanRepositoryProvider).saveScan(
          exam: exam,
          frameResult: frameResult,
          pngBytes: pngBytes,
          originalPhotoBytes: originalPhotoBytes,
          explicitExamStudentId: explicitExamStudentId,
          explicitPage: explicitPage,
          replaceExisting: replaceExisting,
        );
  }

  Future<Scan?> findExistingScan({
    required int examId,
    required int examStudentId,
    required int page,
  }) {
    return ref.read(scanRepositoryProvider).findExistingScan(
          examId: examId,
          examStudentId: examStudentId,
          page: page,
        );
  }

  Future<ExamStudent?> findExamStudentByCode({
    required int examId,
    required String studentCode,
  }) {
    return ref.read(scanRepositoryProvider).findExamStudentByCode(
          examId: examId,
          studentCode: studentCode,
        );
  }

  Future<void> assignScanToStudent({
    required Exam exam,
    required int scanId,
    required Student student,
  }) {
    return ref.read(scanRepositoryProvider).assignScanToStudent(
          exam: exam,
          scanId: scanId,
          student: student,
        );
  }

  Future<void> correctAnswer({
    required Exam exam,
    required int scanId,
    required int answerId,
    required List<int> finalOptions,
    String? resolvedStatus,
  }) {
    return ref.read(scanRepositoryProvider).updateAnswerFinalOptions(
          exam: exam,
          scanId: scanId,
          answerId: answerId,
          finalOptions: finalOptions,
          resolvedStatus: resolvedStatus,
        );
  }

  Future<void> correctQuestionAnswer({
    required Exam exam,
    required int scanId,
    required int questionNumber,
    required List<int> finalOptions,
    String? resolvedStatus,
  }) {
    return ref.read(scanRepositoryProvider).updateAnswerForQuestion(
          exam: exam,
          scanId: scanId,
          questionNumber: questionNumber,
          finalOptions: finalOptions,
          resolvedStatus: resolvedStatus,
        );
  }

  Future<void> correctSetLabel({
    required Exam exam,
    required int scanId,
    required String setLabel,
  }) {
    return ref.read(scanRepositoryProvider).updateScanSetLabel(
          exam: exam,
          scanId: scanId,
          setLabel: setLabel,
        );
  }

  Future<void> undoScan(Exam exam, int scanId) {
    return ref.read(scanRepositoryProvider).deleteScan(exam, scanId);
  }

  /// Loads saved answer keys (keyed by setName `'none'`, `'A'`, ...) and
  /// section marking rules for instant grading overlays right after scan/upload.
  Future<({
    Map<String, Map<int, ({Set<int> opts, bool cancelled})>> keysBySet,
    List<SectionMarkingSpec> sections,
  })> loadExamGradingContext(int examId) async {
    final keyRows = await ref.read(scanRepositoryProvider).getAnswerKeys(examId);
    final secRows = await ref.read(examRepositoryProvider).getSections(examId);

    final keysBySet = <String, Map<int, ({Set<int> opts, bool cancelled})>>{};
    for (final k in keyRows) {
      final opts = (jsonDecode(k.correctOptions) as List)
          .map((e) => (e as num).toInt())
          .toSet();
      keysBySet.putIfAbsent(k.setName, () => {})[k.question] = (
        opts: opts,
        cancelled: k.cancelled,
      );
    }

    final sections = secRows
        .map(
          (s) => SectionMarkingSpec(
            name: s.name,
            fromQ: s.fromQ,
            toQ: s.toQ,
            marksCorrectHundredths: s.marksCorrect,
            marksNegativeHundredths: s.marksNegative,
          ),
        )
        .toList(growable: false);

    return (keysBySet: keysBySet, sections: sections);
  }
}

final scannerControllerProvider =
    NotifierProvider<ScannerController, AsyncValue<void>>(
  ScannerController.new,
);
