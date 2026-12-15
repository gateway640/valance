import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/database/app_database.dart';
import '../../../core/layout/sheet_layout.dart';
import '../../../core/utils/media_store.dart';
import '../domain/sheet_pdf_generator.dart';

class SheetsGenerationProgress {
  const SheetsGenerationProgress({
    required this.isGenerating,
    required this.completed,
    required this.total,
    this.error,
  });

  final bool isGenerating;
  final int completed;
  final int total;
  final String? error;

  double get fraction => total == 0 ? 0.0 : completed / total;
}

class SheetsController extends Notifier<SheetsGenerationProgress> {
  @override
  SheetsGenerationProgress build() => const SheetsGenerationProgress(
        isGenerating: false,
        completed: 0,
        total: 0,
      );

  Future<Uint8List> generateSinglePreviewPdf({
    required Exam exam,
    required int spareCount,
  }) async {
    final payload = await _prepareRenderInputs(
      exam: exam,
      spareCount: spareCount,
      firstOnly: true,
    );
    return SheetPdfGenerator.generatePdf(
      layout: payload.layout,
      exam: payload.examData,
      students: payload.students,
      fonts: payload.fonts,
      runInIsolate: true,
    );
  }

  Future<Uint8List> generateFullBatchPdf({
    required Exam exam,
    required int spareCount,
  }) async {
    state = const SheetsGenerationProgress(
      isGenerating: true,
      completed: 0,
      total: 1,
    );
    try {
      final payload = await _prepareRenderInputs(
        exam: exam,
        spareCount: spareCount,
        firstOnly: false,
      );
      if (!ref.mounted) return Uint8List(0);
      state = SheetsGenerationProgress(
        isGenerating: true,
        completed: 0,
        total: payload.students.length,
      );

      final bytes = await SheetPdfGenerator.generatePdf(
        layout: payload.layout,
        exam: payload.examData,
        students: payload.students,
        fonts: payload.fonts,
        runInIsolate: true,
        onProgress: (done, total) {
          if (ref.mounted) {
            state = SheetsGenerationProgress(
              isGenerating: true,
              completed: done,
              total: total,
            );
          }
        },
      );

      await ref.read(examRepositoryProvider).markSheetsGenerated(exam.id);
      if (!ref.mounted) return bytes;
      state = SheetsGenerationProgress(
        isGenerating: false,
        completed: payload.students.length,
        total: payload.students.length,
      );
      return bytes;
    } catch (e) {
      if (ref.mounted) {
        state = SheetsGenerationProgress(
          isGenerating: false,
          completed: 0,
          total: 0,
          error: e.toString(),
        );
      }
      rethrow;
    }
  }

  Future<Map<String, Uint8List>> generateSplitBatchPdfs({
    required Exam exam,
    required int spareCount,
  }) async {
    state = const SheetsGenerationProgress(
      isGenerating: true,
      completed: 0,
      total: 1,
    );
    try {
      final payload = await _prepareRenderInputs(
        exam: exam,
        spareCount: spareCount,
        firstOnly: false,
      );
      if (!ref.mounted) return {};
      state = SheetsGenerationProgress(
        isGenerating: true,
        completed: 0,
        total: payload.students.length,
      );

      final map = await SheetPdfGenerator.generateSplitBySection(
        layout: payload.layout,
        exam: payload.examData,
        students: payload.students,
        fonts: payload.fonts,
        onProgress: (done, total) {
          if (ref.mounted) {
            state = SheetsGenerationProgress(
              isGenerating: true,
              completed: done,
              total: total,
            );
          }
        },
      );

      await ref.read(examRepositoryProvider).markSheetsGenerated(exam.id);
      if (!ref.mounted) return map;
      state = SheetsGenerationProgress(
        isGenerating: false,
        completed: payload.students.length,
        total: payload.students.length,
      );
      return map;
    } catch (e) {
      if (ref.mounted) {
        state = SheetsGenerationProgress(
          isGenerating: false,
          completed: 0,
          total: 0,
          error: e.toString(),
        );
      }
      rethrow;
    }
  }

  Future<
      ({
        SheetLayout layout,
        SheetExamRenderData examData,
        List<SheetStudentRenderData> students,
        SheetPdfFontBundle fonts,
      })> _prepareRenderInputs({
    required Exam exam,
    required int spareCount,
    required bool firstOnly,
  }) async {
    final examRepo = ref.read(examRepositoryProvider);
    final college = await ref.read(collegeRepositoryProvider).getCollege();
    final sections = await examRepo.getSections(exam.id);
    final baseFonts = await ref.read(pdfFontBundleProvider.future);
    Uint8List? fillingMethodsBytes;
    try {
      final fmData = await rootBundle.load('assets/images/filling_methods.png');
      fillingMethodsBytes = fmData.buffer.asUint8List();
    } catch (_) {}
    final fonts = SheetPdfFontBundle(
      regularTtf: baseFonts.regularTtf,
      boldTtf: baseFonts.boldTtf,
      fillingMethodsPng: fillingMethodsBytes,
    );

    var maxMarks = 0;
    for (var q = 1; q <= exam.questionCount; q++) {
      final sec = sections.where((s) => q >= s.fromQ && q <= s.toQ).firstOrNull;
      maxMarks += sec?.marksCorrect ?? 100;
    }

    var logoBytes = await MediaStore.readBytes(college?.logoPath);
    if (logoBytes == null || logoBytes.isEmpty) {
      try {
        final data = await rootBundle.load('assets/images/nri_logo.png');
        logoBytes = data.buffer.asUint8List();
      } catch (_) {}
    }

    final assigned = await examRepo.getExamStudents(exam.id, isSpare: false);
    final spares = firstOnly && assigned.isNotEmpty
        ? <ExamStudent>[]
        : await examRepo.ensureSpareSheets(exam.id, spareCount);

    final allStudents = [...assigned, ...spares];
    final selected = firstOnly
        ? (allStudents.isNotEmpty ? [allStudents.first] : <ExamStudent>[])
        : allStudents;

    final layout = SheetLayout(
      questionCount: exam.questionCount,
      optionCount: exam.optionCount,
      setCount: exam.setCount,
      codeType: SheetCodeType.fromDb(exam.codeType),
      includePhoto: exam.includePhoto,
      version: exam.layoutVersion,
    );

    final renderStudents = <SheetStudentRenderData>[];
    for (final es in selected) {
      Uint8List? photoBytes;
      if (layout.includePhoto &&
          !es.isSpare &&
          es.snapshotPhotoPath != null) {
        photoBytes = await MediaStore.readBytes(es.snapshotPhotoPath);
      }
      renderStudents.add(
        SheetStudentRenderData(
          studentCode: es.code,
          isSpare: es.isSpare && es.studentId == null,
          pin: es.snapshotPin,
          name: es.snapshotName,
          year: es.snapshotYear,
          branch: es.snapshotBranch,
          classSection: es.snapshotSection,
          room: es.snapshotRoom,
          photoBytes: photoBytes,
        ),
      );
    }

    final examData = SheetExamRenderData(
      examCode: exam.code,
      examName: exam.name,
      examType: exam.type,
      subject: exam.subject,
      examDate: exam.examDate,
      maxMarksHundredths: maxMarks,
      collegeName: college?.name ?? 'College OMR Examination',
      collegeAddress: college?.address ?? '',
      collegeLogoBytes: logoBytes,
    );

    return (
      layout: layout,
      examData: examData,
      students: renderStudents,
      fonts: fonts,
    );
  }
}

final sheetsControllerProvider =
    NotifierProvider<SheetsController, SheetsGenerationProgress>(
  SheetsController.new,
);
