import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:drift/drift.dart';
import 'package:path/path.dart' as p;

import '../../../core/database/app_database.dart';
import '../../../core/utils/code_codec.dart';
import '../../../core/utils/media_store.dart';
import 'exam_repository.dart';

class ExamPackagePreview {
  const ExamPackagePreview({
    required this.examName,
    required this.type,
    required this.subject,
    required this.examCode,
    required this.examDate,
    required this.questionCount,
    required this.optionCount,
    required this.setCount,
    required this.sectionsCount,
    required this.answerKeyCount,
    required this.studentCount,
    required this.scanCount,
    required this.resultCount,
    required this.scriptImageCount,
    required this.createdAt,
  });

  final String examName;
  final String type;
  final String subject;
  final String examCode;
  final DateTime examDate;
  final int questionCount;
  final int optionCount;
  final int setCount;
  final int sectionsCount;
  final int answerKeyCount;
  final int studentCount;
  final int scanCount;
  final int resultCount;
  final int scriptImageCount;
  final DateTime createdAt;
}

class ExamPackageExportResult {
  const ExamPackageExportResult({
    required this.bytes,
    required this.fileName,
    required this.studentCount,
    required this.keyCount,
    required this.scanCount,
    required this.imageCount,
  });

  final Uint8List bytes;
  final String fileName;
  final int studentCount;
  final int keyCount;
  final int scanCount;
  final int imageCount;
}

class ExamPackageImportResult {
  const ExamPackageImportResult({
    required this.examId,
    required this.examName,
    required this.studentCount,
    required this.answerKeyCount,
    required this.scanCount,
    required this.resultCount,
  });

  final int examId;
  final String examName;
  final int studentCount;
  final int answerKeyCount;
  final int scanCount;
  final int resultCount;
}

/// Offline portable exam package exporter/importer (`.valance` ZIP archive).
///
/// Allows a lecturer to share a complete exam — settings, marking scheme,
/// answer keys, enrolled students (with PINs & photos), and all scanned
/// answer scripts with cropped PNGs, detected/final answers, and scores —
/// with another Valance user via any messaging or file transfer channel.
class ExamShareService {
  ExamShareService._();

  static const int schemaVersion = 1;
  static const String bundleFileName = 'exam_bundle.json';

  static Future<ExamPackageExportResult> exportExamPackage({
    required AppDatabase db,
    required ExamRepository examRepo,
    required int examId,
    bool includeKeys = true,
    bool includeStudents = true,
    bool includeScripts = true,
  }) async {
    final exam = await examRepo.getExam(examId);
    if (exam == null) {
      throw StateError('Exam not found');
    }
    final sections = await examRepo.getSections(examId);
    final keys = includeKeys
        ? await (db.select(db.answerKeys)..where((t) => t.examId.equals(examId)))
            .get()
        : const <AnswerKey>[];
    final examStudents = includeStudents
        ? await examRepo.getExamStudents(examId)
        : const <ExamStudent>[];

    final studentIds = examStudents
        .map((e) => e.studentId)
        .whereType<int>()
        .toSet()
        .toList();
    final studentRows = studentIds.isEmpty
        ? const <Student>[]
        : await (db.select(db.students)..where((t) => t.id.isIn(studentIds)))
            .get();
    final studentById = {for (final s in studentRows) s.id: s};

    final scans = includeScripts
        ? await (db.select(db.scans)..where((t) => t.examId.equals(examId)))
            .get()
        : const <Scan>[];
    final scanIds = scans.map((s) => s.id).toList();
    final answers = scanIds.isEmpty
        ? const <Answer>[]
        : await (db.select(db.answers)..where((t) => t.scanId.isIn(scanIds)))
            .get();
    final esIds = examStudents.map((e) => e.id).toList();
    final results = includeScripts && esIds.isNotEmpty
        ? await (db.select(db.results)
              ..where((t) => t.examStudentId.isIn(esIds)))
            .get()
        : const <Result>[];

    final archive = Archive();
    final addedPaths = <String>{};
    final pathToAsset = <String, String>{};
    var imageCount = 0;

    Future<String?> packMedia(String? path, String folder) async {
      if (path == null || path.trim().isEmpty) return null;
      if (pathToAsset.containsKey(path)) return pathToAsset[path];
      final bytes = await MediaStore.readBytes(path);
      if (bytes == null || bytes.isEmpty) return null;
      final base = p.basename(path);
      var rel = 'assets/$folder/$base';
      var counter = 1;
      while (addedPaths.contains(rel)) {
        rel = 'assets/$folder/${counter}_$base';
        counter++;
      }
      addedPaths.add(rel);
      pathToAsset[path] = rel;
      archive.addFile(ArchiveFile(rel, bytes.length, bytes));
      imageCount++;
      return rel;
    }

    final studentsJson = <Map<String, dynamic>>[];
    for (final es in examStudents) {
      final dirStudent = es.studentId != null ? studentById[es.studentId] : null;
      final photoRel = await packMedia(
        es.snapshotPhotoPath ?? dirStudent?.photoPath,
        'students',
      );
      studentsJson.add({
        'bundleStudentKey': es.id,
        'code': es.code,
        'isSpare': es.isSpare,
        'pin': es.snapshotPin.isNotEmpty
            ? es.snapshotPin
            : (dirStudent?.pin ?? ''),
        'name': es.snapshotName.isNotEmpty
            ? es.snapshotName
            : (dirStudent?.name ?? ''),
        'year': es.snapshotYear.isNotEmpty
            ? es.snapshotYear
            : (dirStudent?.year ?? ''),
        'branch': es.snapshotBranch.isNotEmpty
            ? es.snapshotBranch
            : (dirStudent?.branch ?? ''),
        'section': es.snapshotSection.isNotEmpty
            ? es.snapshotSection
            : (dirStudent?.classSection ?? ''),
        'room': es.snapshotRoom,
        'parentPhone': es.snapshotParentPhone.isNotEmpty
            ? es.snapshotParentPhone
            : (dirStudent?.parentPhone ?? ''),
        'consent': es.snapshotConsent || (dirStudent?.consent ?? false),
        'photoAsset': photoRel,
      });
    }

    final scansJson = <Map<String, dynamic>>[];
    for (final sc in scans) {
      final alignedRel = await packMedia(sc.imagePath, 'scans');
      final origRel = await packMedia(sc.originalImagePath, 'scans_orig');
      scansJson.add({
        'bundleScanKey': sc.id,
        'bundleStudentKey': sc.examStudentId,
        'page': sc.page,
        'setLabel': sc.setLabel,
        'imageAsset': alignedRel,
        'originalImageAsset': origRel,
        'sheetQuality': sc.sheetQuality,
        'status': sc.status,
        'scannedAt': sc.scannedAt.toIso8601String(),
      });
    }

    final bundle = <String, dynamic>{
      'schemaVersion': schemaVersion,
      'exportedAt': DateTime.now().toIso8601String(),
      'exam': {
        'code': exam.code,
        'name': exam.name,
        'type': exam.type,
        'subject': exam.subject,
        'examDate': exam.examDate.toIso8601String(),
        'questionCount': exam.questionCount,
        'optionCount': exam.optionCount,
        'setCount': exam.setCount,
        'codeType': exam.codeType,
        'includePhoto': exam.includePhoto,
        'layoutVersion': exam.layoutVersion,
        'status': exam.status,
      },
      'sections': [
        for (final sec in sections)
          {
            'name': sec.name,
            'fromQ': sec.fromQ,
            'toQ': sec.toQ,
            'marksCorrect': sec.marksCorrect,
            'marksNegative': sec.marksNegative,
          },
      ],
      'answerKeys': [
        for (final k in keys)
          {
            'setName': k.setName,
            'question': k.question,
            'correctOptions': k.correctOptions,
            'cancelled': k.cancelled,
          },
      ],
      'examStudents': studentsJson,
      'scans': scansJson,
      'answers': [
        for (final a in answers)
          {
            'bundleScanKey': a.scanId,
            'question': a.question,
            'detectedOptions': a.detectedOptions,
            'finalOptions': a.finalOptions,
            'fillScores': a.fillScores,
            'status': a.status,
            'confidence': a.confidence,
            'reviewed': a.reviewed,
            'flag': a.flag,
          },
      ],
      'results': [
        for (final r in results)
          {
            'bundleStudentKey': r.examStudentId,
            'correct': r.correct,
            'wrong': r.wrong,
            'blank': r.blank,
            'cancelled': r.cancelled,
            'score': r.score,
            'maxScore': r.maxScore,
            'approvedAt': r.approvedAt?.toIso8601String(),
          },
      ],
    };

    final jsonBytes = utf8.encode(jsonEncode(bundle));
    archive.addFile(ArchiveFile(bundleFileName, jsonBytes.length, jsonBytes));
    final zipBytes = Uint8List.fromList(ZipEncoder().encode(archive)!);
    final safeBase = exam.name.replaceAll(RegExp(r'[^A-Za-z0-9_\-]'), '_');

    return ExamPackageExportResult(
      bytes: zipBytes,
      fileName: '${safeBase}_exam.valance',
      studentCount: studentsJson.length,
      keyCount: keys.length,
      scanCount: scansJson.length,
      imageCount: imageCount,
    );
  }

  static ExamPackagePreview inspectPackageBytes(Uint8List packageBytes) {
    final decoded = _readBundle(packageBytes);
    final bundle = decoded.bundle;
    final examMap = bundle['exam'] as Map<String, dynamic>;
    final sections = bundle['sections'] as List<dynamic>? ?? const [];
    final keys = bundle['answerKeys'] as List<dynamic>? ?? const [];
    final students = bundle['examStudents'] as List<dynamic>? ?? const [];
    final scans = bundle['scans'] as List<dynamic>? ?? const [];
    final results = bundle['results'] as List<dynamic>? ?? const [];

    var scriptImages = 0;
    for (final s in scans) {
      final m = s as Map<String, dynamic>;
      if (m['imageAsset'] != null) scriptImages++;
      if (m['originalImageAsset'] != null) scriptImages++;
    }

    return ExamPackagePreview(
      examName: examMap['name']?.toString() ?? 'Imported Exam',
      type: examMap['type']?.toString() ?? 'EAPCET',
      subject: examMap['subject']?.toString() ?? '',
      examCode: examMap['code']?.toString() ?? '',
      examDate: DateTime.tryParse(examMap['examDate']?.toString() ?? '') ??
          DateTime.now(),
      questionCount: (examMap['questionCount'] as num?)?.toInt() ?? 160,
      optionCount: (examMap['optionCount'] as num?)?.toInt() ?? 4,
      setCount: (examMap['setCount'] as num?)?.toInt() ?? 0,
      sectionsCount: sections.length,
      answerKeyCount: keys.length,
      studentCount: students.length,
      scanCount: scans.length,
      resultCount: results.length,
      scriptImageCount: scriptImages,
      createdAt: DateTime.tryParse(bundle['exportedAt']?.toString() ?? '') ??
          DateTime.now(),
    );
  }

  static Future<ExamPackageImportResult> importExamPackage({
    required AppDatabase db,
    required ExamRepository examRepo,
    required Uint8List packageBytes,
    bool mergeStudentsIntoDirectory = true,
    bool overwriteMatchingStudents = false,
    String? customExamName,
  }) async {
    final decoded = _readBundle(packageBytes);
    final bundle = decoded.bundle;
    final assets = decoded.assets;

    final examMap = bundle['exam'] as Map<String, dynamic>;
    final sectionsList = bundle['sections'] as List<dynamic>? ?? const [];
    final keysList = bundle['answerKeys'] as List<dynamic>? ?? const [];
    final studentsList = bundle['examStudents'] as List<dynamic>? ?? const [];
    final scansList = bundle['scans'] as List<dynamic>? ?? const [];
    final answersList = bundle['answers'] as List<dynamic>? ?? const [];
    final resultsList = bundle['results'] as List<dynamic>? ?? const [];

    // Allocate unique local exam code up front.
    final existingExams = await db.select(db.exams).get();
    final existingExamCodes =
        existingExams.map((e) => e.code.toUpperCase()).toSet();
    final requestedCode = (examMap['code']?.toString() ?? '').toUpperCase();
    final finalExamCode =
        requestedCode.length == 6 && !existingExamCodes.contains(requestedCode)
            ? requestedCode
            : CodeCodec.generateUniqueCode6(existingExamCodes);

    final targetName = (customExamName != null && customExamName.trim().isNotEmpty)
        ? customExamName.trim()
        : (examMap['name']?.toString() ?? 'Imported Exam');

    // First insert exam + sections + keys + students inside a transaction to get IDs,
    // save image files under scans/exam_<id>, then insert scans, answers, and results.
    final restoredAssetPaths = <String, String>{};

    Future<String?> unpackMedia(
      String? relPath,
      String category,
      String fallbackName,
    ) async {
      if (relPath == null || relPath.isEmpty) return null;
      if (restoredAssetPaths.containsKey(relPath)) {
        return restoredAssetPaths[relPath];
      }
      final bytes = assets[relPath];
      if (bytes == null || bytes.isEmpty) return null;
      final saved = await MediaStore.saveBytes(
        category: category,
        filename: p.basename(relPath).isNotEmpty ? p.basename(relPath) : fallbackName,
        bytes: bytes,
      );
      restoredAssetPaths[relPath] = saved;
      return saved;
    }

    final existingDirStudents = await db.select(db.students).get();
    final dirByPin = {
      for (final s in existingDirStudents) s.pin.trim().toUpperCase(): s,
    };

    final studentKeyToNewEsId = <int, int>{};

    final newExamId = await db.transaction(() async {
      final examId = await db.into(db.exams).insert(
            ExamsCompanion.insert(
              code: finalExamCode,
              name: targetName,
              type: Value(examMap['type']?.toString() ?? 'EAPCET'),
              subject: examMap['subject']?.toString() ?? 'General',
              examDate:
                  DateTime.tryParse(examMap['examDate']?.toString() ?? '') ??
                      DateTime.now(),
              questionCount: (examMap['questionCount'] as num?)?.toInt() ?? 160,
              optionCount: (examMap['optionCount'] as num?)?.toInt() ?? 4,
              setCount: Value((examMap['setCount'] as num?)?.toInt() ?? 0),
              codeType: Value(examMap['codeType']?.toString() ?? 'qr'),
              includePhoto: Value(examMap['includePhoto'] == true),
              layoutVersion:
                  Value((examMap['layoutVersion'] as num?)?.toInt() ?? 1),
              status: Value(examMap['status']?.toString() ?? 'draft'),
              createdAt: Value(DateTime.now()),
              updatedAt: Value(DateTime.now()),
            ),
          );

      for (final rawSec in sectionsList) {
        final s = rawSec as Map<String, dynamic>;
        await db.into(db.examSections).insert(
              ExamSectionsCompanion.insert(
                examId: examId,
                name: s['name']?.toString() ?? 'Section',
                fromQ: (s['fromQ'] as num).toInt(),
                toQ: (s['toQ'] as num).toInt(),
                marksCorrect: (s['marksCorrect'] as num).toInt(),
                marksNegative: Value((s['marksNegative'] as num?)?.toInt() ?? 0),
              ),
            );
      }

      for (final rawKey in keysList) {
        final k = rawKey as Map<String, dynamic>;
        await db.into(db.answerKeys).insert(
              AnswerKeysCompanion.insert(
                examId: examId,
                setName: k['setName']?.toString() ?? 'none',
                question: (k['question'] as num).toInt(),
                correctOptions: k['correctOptions']?.toString() ?? '[]',
                cancelled: Value(k['cancelled'] == true),
              ),
            );
      }

      final usedCodes = <String>{};
      for (final rawSt in studentsList) {
        final st = rawSt as Map<String, dynamic>;
        final oldKey = (st['bundleStudentKey'] as num).toInt();
        final pin = st['pin']?.toString().trim() ?? '';
        final pinNorm = pin.toUpperCase();
        final name = st['name']?.toString().trim() ?? '';
        final year = st['year']?.toString() ?? '';
        final branch = st['branch']?.toString() ?? '';
        final section = st['section']?.toString() ?? '';
        final room = st['room']?.toString() ?? '';
        final parentPhone = st['parentPhone']?.toString() ?? '';
        final consent = st['consent'] == true;
        final isSpare = st['isSpare'] == true;
        final reqEsCode = (st['code']?.toString() ?? '').toUpperCase();
        final finalEsCode =
            reqEsCode.length == 6 && !usedCodes.contains(reqEsCode)
                ? reqEsCode
                : CodeCodec.generateUniqueCode6(usedCodes);
        usedCodes.add(finalEsCode);

        final photoRel = st['photoAsset']?.toString();
        final restoredPhoto = await unpackMedia(
          photoRel,
          'students',
          '${pin.isEmpty ? finalEsCode : pin}.jpg',
        );

        int? linkedStudentId;
        if (!isSpare && pinNorm.isNotEmpty) {
          final existing = dirByPin[pinNorm];
          if (existing != null) {
            linkedStudentId = existing.id;
            if (overwriteMatchingStudents) {
              await (db.update(db.students)
                    ..where((t) => t.id.equals(existing.id)))
                  .write(
                StudentsCompanion(
                  name: Value(name.isEmpty ? existing.name : name),
                  year: Value(year),
                  branch: Value(branch),
                  classSection: Value(section),
                  parentPhone: Value(parentPhone),
                  consent: Value(consent),
                  photoPath: restoredPhoto != null
                      ? Value(restoredPhoto)
                      : const Value.absent(),
                  updatedAt: Value(DateTime.now()),
                ),
              );
            }
          } else if (mergeStudentsIntoDirectory) {
            final newDirId = await db.into(db.students).insert(
                  StudentsCompanion.insert(
                    pin: pin,
                    name: name.isEmpty ? pin : name,
                    year: Value(year),
                    branch: Value(branch),
                    classSection: Value(section),
                    parentPhone: Value(parentPhone),
                    consent: Value(consent),
                    photoPath: Value(restoredPhoto),
                  ),
                );
            linkedStudentId = newDirId;
            dirByPin[pinNorm] = Student(
              id: newDirId,
              pin: pin,
              name: name,
              year: year,
              branch: branch,
              classSection: section,
              parentPhone: parentPhone,
              consent: consent,
              photoPath: restoredPhoto,
              createdAt: DateTime.now(),
              updatedAt: DateTime.now(),
            );
          }
        }

        final newEsId = await db.into(db.examStudents).insert(
              ExamStudentsCompanion.insert(
                examId: examId,
                studentId: Value(linkedStudentId),
                code: finalEsCode,
                isSpare: Value(isSpare),
                snapshotPin: Value(pin),
                snapshotName: Value(name),
                snapshotYear: Value(year),
                snapshotBranch: Value(branch),
                snapshotSection: Value(section),
                snapshotRoom: Value(room),
                snapshotParentPhone: Value(parentPhone),
                snapshotConsent: Value(consent),
                snapshotPhotoPath: Value(restoredPhoto),
              ),
            );
        studentKeyToNewEsId[oldKey] = newEsId;
      }

      return examId;
    });

    // Restore scanned script images & insert Scans / Answers / Results.
    final scanKeyToNewId = <int, int>{};
    for (final rawSc in scansList) {
      final sc = rawSc as Map<String, dynamic>;
      final oldScanKey = (sc['bundleScanKey'] as num).toInt();
      final oldStudentKey = (sc['bundleStudentKey'] as num?)?.toInt();
      final newEsId =
          oldStudentKey != null ? studentKeyToNewEsId[oldStudentKey] : null;
      final restoredImage = await unpackMedia(
        sc['imageAsset']?.toString(),
        'scans/exam_$newExamId',
        'scan_$oldScanKey.png',
      );
      final restoredOrig = await unpackMedia(
        sc['originalImageAsset']?.toString(),
        'scans/exam_$newExamId/original',
        'orig_$oldScanKey.jpg',
      );

      final newScanId = await db.into(db.scans).insert(
            ScansCompanion.insert(
              examId: newExamId,
              examStudentId: Value(newEsId),
              page: (sc['page'] as num?)?.toInt() ?? 1,
              setLabel: Value(sc['setLabel']?.toString()),
              imagePath: restoredImage ?? '',
              originalImagePath: Value(restoredOrig),
              sheetQuality:
                  Value((sc['sheetQuality'] as num?)?.toDouble() ?? 0.0),
              status: sc['status']?.toString() ?? 'ok',
              scannedAt: Value(
                DateTime.tryParse(sc['scannedAt']?.toString() ?? '') ??
                    DateTime.now(),
              ),
            ),
          );
      scanKeyToNewId[oldScanKey] = newScanId;
    }

    await db.transaction(() async {
      for (final rawAns in answersList) {
        final a = rawAns as Map<String, dynamic>;
        final oldScanKey = (a['bundleScanKey'] as num).toInt();
        final newScanId = scanKeyToNewId[oldScanKey];
        if (newScanId == null) continue;
        await db.into(db.answers).insert(
              AnswersCompanion.insert(
                scanId: newScanId,
                question: (a['question'] as num).toInt(),
                detectedOptions: a['detectedOptions']?.toString() ?? '[]',
                finalOptions: a['finalOptions']?.toString() ?? '[]',
                fillScores: a['fillScores']?.toString() ?? '[]',
                status: Value(a['status']?.toString() ?? 'blank'),
                confidence: Value((a['confidence'] as num?)?.toDouble() ?? 1.0),
                reviewed: Value(a['reviewed'] == true),
                flag: Value(a['flag']?.toString() ?? 'none'),
              ),
            );
      }

      for (final rawRes in resultsList) {
        final r = rawRes as Map<String, dynamic>;
        final oldStudentKey = (r['bundleStudentKey'] as num).toInt();
        final newEsId = studentKeyToNewEsId[oldStudentKey];
        if (newEsId == null) continue;
        await db.into(db.results).insert(
              ResultsCompanion.insert(
                examStudentId: newEsId,
                correct: (r['correct'] as num).toInt(),
                wrong: (r['wrong'] as num).toInt(),
                blank: (r['blank'] as num).toInt(),
                cancelled: Value((r['cancelled'] as num?)?.toInt() ?? 0),
                score: (r['score'] as num).toInt(),
                maxScore: (r['maxScore'] as num).toInt(),
                approvedAt: Value(
                  DateTime.tryParse(r['approvedAt']?.toString() ?? ''),
                ),
              ),
            );
      }
    });

    if (scansList.isNotEmpty && keysList.isNotEmpty) {
      await examRepo.recalculateAllResults(newExamId);
    }

    return ExamPackageImportResult(
      examId: newExamId,
      examName: targetName,
      studentCount: studentsList.length,
      answerKeyCount: keysList.length,
      scanCount: scansList.length,
      resultCount: resultsList.length,
    );
  }

  static ({Map<String, dynamic> bundle, Map<String, Uint8List> assets})
      _readBundle(Uint8List packageBytes) {
    final archive = ZipDecoder().decodeBytes(packageBytes);
    Map<String, dynamic>? bundle;
    final assets = <String, Uint8List>{};

    for (final file in archive) {
      if (!file.isFile) continue;
      if (file.name == bundleFileName) {
        final text = utf8.decode(file.content as List<int>);
        bundle = jsonDecode(text) as Map<String, dynamic>;
      } else if (file.name.startsWith('assets/')) {
        assets[file.name] = Uint8List.fromList(file.content as List<int>);
      }
    }

    if (bundle == null || bundle['exam'] == null) {
      throw const FormatException(
        'Invalid .valance package: missing exam bundle manifest.',
      );
    }
    return (bundle: bundle, assets: assets);
  }
}
