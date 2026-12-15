import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/database/app_database.dart';
import '../data/exam_repository.dart';

final examsListStreamProvider = StreamProvider<List<Exam>>((ref) {
  return ref.watch(examRepositoryProvider).watchAllExams();
});

final examStreamProvider = StreamProvider.family<Exam?, int>((ref, examId) {
  return ref.watch(examRepositoryProvider).watchExam(examId);
});

final examSectionsStreamProvider =
    StreamProvider.family<List<ExamSection>, int>((ref, examId) {
  return ref.watch(examRepositoryProvider).watchSections(examId);
});

final examStudentsStreamProvider =
    StreamProvider.family<List<ExamStudent>, int>((ref, examId) {
  return ref.watch(examRepositoryProvider).watchExamStudents(examId);
});

final examProgressStreamProvider =
    StreamProvider.family<ExamProgressStats, int>((ref, examId) {
  return ref.watch(examRepositoryProvider).watchExamProgress(examId);
});

class ExamsController extends Notifier<AsyncValue<void>> {
  @override
  AsyncValue<void> build() => const AsyncData(null);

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
    state = const AsyncLoading();
    try {
      final id = await ref.read(examRepositoryProvider).createExam(
            name: name,
            type: type,
            subject: subject,
            examDate: examDate,
            questionCount: questionCount,
            optionCount: optionCount,
            setCount: setCount,
            codeType: codeType,
            includePhoto: includePhoto,
            sections: sections,
            students: students,
            roomByStudentId: roomByStudentId,
          );
      if (!ref.mounted) return id;
      state = const AsyncData(null);
      return id;
    } catch (e, st) {
      if (!ref.mounted) rethrow;
      state = AsyncError(e, st);
      rethrow;
    }
  }

  Future<void> updateSections({
    required int examId,
    required List<ExamSectionInput> sections,
  }) async {
    await ref.read(examRepositoryProvider).updateExamSections(
          examId: examId,
          sections: sections,
        );
  }

  Future<void> deleteExam(int examId) {
    return ref.read(examRepositoryProvider).deleteExam(examId);
  }
}

final examsControllerProvider =
    NotifierProvider<ExamsController, AsyncValue<void>>(
  ExamsController.new,
);
