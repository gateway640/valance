import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../data/results_repository.dart';
import '../domain/results_exporter.dart';

final resultsOverviewStreamProvider =
    StreamProvider.family<ExamResultsOverview?, int>((ref, examId) {
  return ref.watch(resultsRepositoryProvider).watchOverview(examId);
});

class ResultsController extends Notifier<AsyncValue<void>> {
  @override
  AsyncValue<void> build() => const AsyncData(null);

  Future<void> approveExam(int examId) async {
    state = const AsyncLoading();
    try {
      await ref.read(resultsRepositoryProvider).approveExam(examId);
      if (!ref.mounted) return;
      state = const AsyncData(null);
    } catch (e, st) {
      if (!ref.mounted) return;
      state = AsyncError(e, st);
      rethrow;
    }
  }

  Future<void> recalculate(int examId) {
    return ref.read(examRepositoryProvider).recalculateAllResults(examId);
  }

  String buildCsv(
    ExamResultsOverview overview, {
    String? classGroupFilter,
  }) {
    return ResultsExporter.toCsv(overview, classGroupFilter: classGroupFilter);
  }

  Future<String> buildSingleStudentCsv({
    required ExamResultsOverview overview,
    required RankedStudentResult studentResult,
  }) async {
    final responses = await ref
        .read(resultsRepositoryProvider)
        .getStudentQuestionResponses(
          examId: overview.exam.id,
          examStudentId: studentResult.examStudent.id,
        );
    return ResultsExporter.toSingleStudentCsv(
      overview: overview,
      studentResult: studentResult,
      questionResponses: responses,
    );
  }

  Future<Uint8List> buildAllStudentsSeparateCsvZip(
    ExamResultsOverview overview,
  ) async {
    final responses = await ref
        .read(resultsRepositoryProvider)
        .getAllStudentQuestionResponses(overview.exam.id);
    return ResultsExporter.toAllStudentsSeparateCsvZipBytes(
      overview: overview,
      responsesByExamStudentId: responses,
    );
  }

  Uint8List buildSplitByClassCsvZip(ExamResultsOverview overview) {
    return ResultsExporter.toSplitByClassCsvZipBytes(overview);
  }

  String buildQuestionAnalysisCsv(ExamResultsOverview overview) {
    return ResultsExporter.toQuestionAnalysisCsv(overview);
  }

  Uint8List buildExcel(ExamResultsOverview overview) {
    return ResultsExporter.toExcelBytes(overview);
  }

  Future<Uint8List> buildPdf(ExamResultsOverview overview) async {
    final college = await ref.read(collegeRepositoryProvider).getCollege();
    final fonts = await ref.read(pdfFontBundleProvider.future);
    return ResultsExporter.toPdfBytes(
      overview: overview,
      college: college,
      fonts: fonts,
    );
  }
}

final resultsControllerProvider =
    NotifierProvider<ResultsController, AsyncValue<void>>(
  ResultsController.new,
);
