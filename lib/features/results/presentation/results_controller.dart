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

  String buildCsv(ExamResultsOverview overview) {
    return ResultsExporter.toCsv(overview);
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
