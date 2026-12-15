import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/database/app_database.dart';
import '../data/student_repository.dart';
import '../domain/student_import_parser.dart';

final studentsStreamProvider = StreamProvider<List<Student>>((ref) {
  return ref.watch(studentRepositoryProvider).watchAllStudents();
});

class StudentsController extends Notifier<AsyncValue<void>> {
  @override
  AsyncValue<void> build() => const AsyncData(null);

  Future<int> saveStudent({
    int? id,
    required String pin,
    required String name,
    required String year,
    required String branch,
    required String classSection,
    required String parentPhone,
    required bool consent,
    String? photoPath,
  }) async {
    state = const AsyncLoading();
    try {
      final savedId = await ref.read(studentRepositoryProvider).upsertSingleStudent(
            id: id,
            pin: pin,
            name: name,
            year: year,
            branch: branch,
            classSection: classSection,
            parentPhone: parentPhone,
            consent: consent,
            photoPath: photoPath,
          );
      if (!ref.mounted) return savedId;
      state = const AsyncData(null);
      return savedId;
    } catch (e, st) {
      if (!ref.mounted) rethrow;
      state = AsyncError(e, st);
      rethrow;
    }
  }

  Future<Map<String, String>> extractPhotoZip(Uint8List zipBytes) {
    return ref.read(studentRepositoryProvider).extractPhotoZip(zipBytes);
  }

  Future<StudentImportSummary> importValidated(
    List<ValidatedStudentRow> validRows, {
    Map<String, String> photosByFilename = const {},
  }) async {
    state = const AsyncLoading();
    try {
      final summary = await ref.read(studentRepositoryProvider).importValidatedRows(
            validRows,
            extractedPhotosByFilename: photosByFilename,
          );
      if (!ref.mounted) return summary;
      state = const AsyncData(null);
      return summary;
    } catch (e, st) {
      if (!ref.mounted) rethrow;
      state = AsyncError(e, st);
      rethrow;
    }
  }

  /// Inserts or updates the built-in 12 sample students so users can test
  /// sheet generation or download & re-upload workflows right away.
  Future<StudentImportSummary> loadSampleStudents() async {
    final csvBytes =
        Uint8List.fromList(utf8.encode(StudentImportParser.generateSampleCsvTemplate()));
    final parsed = StudentImportParser.parseCsvBytes(csvBytes);
    final preview = StudentImportParser.validate(
      file: parsed,
      mapping: parsed.suggestedMapping,
    );
    return importValidated(preview.validRows);
  }
}

final studentsControllerProvider =
    NotifierProvider<StudentsController, AsyncValue<void>>(
  StudentsController.new,
);
