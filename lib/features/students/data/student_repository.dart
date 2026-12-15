import 'package:archive/archive.dart';
import 'package:drift/drift.dart';
import 'package:path/path.dart' as p;

import '../../../core/database/app_database.dart';
import '../../../core/utils/media_store.dart';
import '../domain/student_import_parser.dart';

class StudentImportSummary {
  const StudentImportSummary({
    required this.inserted,
    required this.updated,
    required this.photosMatched,
  });

  final int inserted;
  final int updated;
  final int photosMatched;
}

class StudentRepository {
  StudentRepository(this._db);

  final AppDatabase _db;

  Stream<List<Student>> watchAllStudents() {
    return (_db.select(_db.students)
          ..orderBy([
            (t) => OrderingTerm.asc(t.year),
            (t) => OrderingTerm.asc(t.branch),
            (t) => OrderingTerm.asc(t.classSection),
            (t) => OrderingTerm.asc(t.pin),
          ]))
        .watch();
  }

  Future<List<Student>> getAllStudents() {
    return (_db.select(_db.students)..orderBy([(t) => OrderingTerm.asc(t.pin)]))
        .get();
  }

  Future<int> upsertSingleStudent({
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
    final trimmedPin = pin.trim();
    final existingByPin = await (_db.select(_db.students)
          ..where((t) => t.pin.equals(trimmedPin)))
        .getSingleOrNull();

    final targetId = id ?? existingByPin?.id;
    if (targetId == null) {
      return _db.into(_db.students).insert(
            StudentsCompanion.insert(
              pin: trimmedPin,
              name: name.trim(),
              year: Value(year.trim()),
              branch: Value(branch.trim()),
              classSection: Value(classSection.trim()),
              parentPhone: Value(parentPhone.trim()),
              consent: Value(consent),
              photoPath: Value(photoPath),
              createdAt: Value(DateTime.now()),
              updatedAt: Value(DateTime.now()),
            ),
          );
    }

    await (_db.update(_db.students)..where((t) => t.id.equals(targetId))).write(
      StudentsCompanion(
        pin: Value(trimmedPin),
        name: Value(name.trim()),
        year: Value(year.trim()),
        branch: Value(branch.trim()),
        classSection: Value(classSection.trim()),
        parentPhone: Value(parentPhone.trim()),
        consent: Value(consent),
        photoPath: photoPath != null ? Value(photoPath) : const Value.absent(),
        updatedAt: Value(DateTime.now()),
      ),
    );
    return targetId;
  }

  /// Extracts ZIP photos to app media directory, keyed by lowercase basename.
  Future<Map<String, String>> extractPhotoZip(Uint8List zipBytes) async {
    final archive = ZipDecoder().decodeBytes(zipBytes);
    final matched = <String, String>{};
    for (final entry in archive) {
      if (!entry.isFile) continue;
      final base = p.basename(entry.name);
      if (base.isEmpty || base.startsWith('.')) continue;
      final ext = p.extension(base).toLowerCase();
      if (ext != '.jpg' && ext != '.jpeg' && ext != '.png' && ext != '.webp') {
        continue;
      }
      final savedPath = await MediaStore.saveBytes(
        category: 'photos',
        filename: base,
        bytes: Uint8List.fromList(entry.content as List<int>),
      );
      matched[base.toLowerCase()] = savedPath;
    }
    return matched;
  }

  /// Imports validated rows by upserting by PIN. Never deletes existing students or past results.
  Future<StudentImportSummary> importValidatedRows(
    List<ValidatedStudentRow> validRows, {
    Map<String, String> extractedPhotosByFilename = const {},
  }) async {
    var inserted = 0;
    var updated = 0;
    var photosMatched = 0;

    await _db.transaction(() async {
      final existingList = await _db.select(_db.students).get();
      final byPin = <String, Student>{
        for (final s in existingList) s.pin.trim().toUpperCase(): s,
      };

      for (final row in validRows) {
        String? resolvedPhoto;
        if (row.photoFilename != null && row.photoFilename!.isNotEmpty) {
          resolvedPhoto = extractedPhotosByFilename[
              p.basename(row.photoFilename!).toLowerCase()];
        } else {
          final pinLower = row.pin.toLowerCase();
          resolvedPhoto = extractedPhotosByFilename['$pinLower.jpg'] ??
              extractedPhotosByFilename['$pinLower.jpeg'] ??
              extractedPhotosByFilename['$pinLower.png'];
        }
        if (resolvedPhoto != null) photosMatched++;

        final existing = byPin[row.pin.trim().toUpperCase()];
        if (existing == null) {
          final id = await _db.into(_db.students).insert(
                StudentsCompanion.insert(
                  pin: row.pin.trim(),
                  name: row.name.trim(),
                  year: Value(row.year),
                  branch: Value(row.branch),
                  classSection: Value(row.classSection),
                  parentPhone: Value(row.parentPhone),
                  consent: Value(row.consent),
                  photoPath: Value(resolvedPhoto),
                  createdAt: Value(DateTime.now()),
                  updatedAt: Value(DateTime.now()),
                ),
              );
          byPin[row.pin.trim().toUpperCase()] = Student(
            id: id,
            pin: row.pin.trim(),
            name: row.name.trim(),
            year: row.year,
            branch: row.branch,
            classSection: row.classSection,
            parentPhone: row.parentPhone,
            consent: row.consent,
            photoPath: resolvedPhoto,
            createdAt: DateTime.now(),
            updatedAt: DateTime.now(),
          );
          inserted++;
        } else {
          await (_db.update(_db.students)
                ..where((t) => t.id.equals(existing.id)))
              .write(
            StudentsCompanion(
              name: Value(row.name.trim()),
              year: Value(row.year),
              branch: Value(row.branch),
              classSection: Value(row.classSection),
              parentPhone: Value(row.parentPhone),
              consent: Value(row.consent),
              photoPath: resolvedPhoto != null
                  ? Value(resolvedPhoto)
                  : const Value.absent(),
              updatedAt: Value(DateTime.now()),
            ),
          );
          updated++;
        }
      }
    });

    return StudentImportSummary(
      inserted: inserted,
      updated: updated,
      photosMatched: photosMatched,
    );
  }
}
