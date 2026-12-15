import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants/app_constants.dart';
import '../core/database/app_database.dart';
import '../core/security/app_lock_service.dart';
import '../core/security/backup_platform.dart';
import '../core/utils/media_store.dart';
import '../features/college/data/college_repository.dart';
import '../features/exams/data/exam_repository.dart';
import '../features/messaging/data/messaging_repository.dart';
import '../features/results/data/results_repository.dart';
import '../features/scanner/data/scan_repository.dart';
import '../features/scanner/domain/omr_frame_processor.dart';
import '../features/sheets/domain/sheet_pdf_generator.dart';
import '../features/students/data/student_repository.dart';

/// Incremented when restoring a backup or resetting the database so all downstream
/// repository/stream providers cleanly recreate and reload.
class DbGenerationNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

final dbGenerationProvider =
    NotifierProvider<DbGenerationNotifier, int>(DbGenerationNotifier.new);

final appDatabaseProvider = Provider<AppDatabase>((ref) {
  ref.watch(dbGenerationProvider);
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

final collegeRepositoryProvider = Provider<CollegeRepository>((ref) {
  return CollegeRepository(ref.watch(appDatabaseProvider));
});

final studentRepositoryProvider = Provider<StudentRepository>((ref) {
  return StudentRepository(ref.watch(appDatabaseProvider));
});

final examRepositoryProvider = Provider<ExamRepository>((ref) {
  return ExamRepository(ref.watch(appDatabaseProvider));
});

final scanRepositoryProvider = Provider<ScanRepository>((ref) {
  return ScanRepository(
    ref.watch(appDatabaseProvider),
    ref.watch(examRepositoryProvider),
  );
});

final resultsRepositoryProvider = Provider<ResultsRepository>((ref) {
  return ResultsRepository(
    ref.watch(appDatabaseProvider),
    ref.watch(examRepositoryProvider),
  );
});

final messagingRepositoryProvider = Provider<MessagingRepository>((ref) {
  return MessagingRepository(ref.watch(appDatabaseProvider));
});

final appLockServiceProvider = Provider<AppLockService>((ref) {
  return AppLockService();
});

final omrFrameProcessorProvider = Provider<OmrFrameProcessor>((ref) {
  final processor = OmrFrameProcessor();
  ref.onDispose(processor.dispose);
  return processor;
});

final pdfFontBundleProvider = FutureProvider<SheetPdfFontBundle>((ref) async {
  final regData = await rootBundle.load('assets/fonts/Roboto-Regular.ttf');
  final boldData = await rootBundle.load('assets/fonts/Roboto-Bold.ttf');
  return SheetPdfFontBundle(
    regularTtf: regData.buffer.asUint8List(),
    boldTtf: boldData.buffer.asUint8List(),
  );
});

class WhatsAppTemplateNotifier extends AsyncNotifier<String> {
  static const _prefKey = 'whatsapp_message_template';

  @override
  Future<String> build() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_prefKey) ?? AppConstants.defaultWhatsAppTemplate;
  }

  Future<void> saveTemplate(String template) async {
    final next = template.trim().isEmpty
        ? AppConstants.defaultWhatsAppTemplate
        : template.trim();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefKey, next);
    if (!ref.mounted) return;
    state = AsyncData(next);
  }

  Future<void> resetDefault() =>
      saveTemplate(AppConstants.defaultWhatsAppTemplate);
}

final whatsAppTemplateProvider =
    AsyncNotifierProvider<WhatsAppTemplateNotifier, String>(
  WhatsAppTemplateNotifier.new,
);

/// Deletes all database rows, media files, and preferences.
Future<void> deleteAllAppData(WidgetRef ref) async {
  final db = ref.read(appDatabaseProvider);
  await db.delete(db.messages).go();
  await db.delete(db.results).go();
  await db.delete(db.answers).go();
  await db.delete(db.scans).go();
  await db.delete(db.examStudents).go();
  await db.delete(db.answerKeys).go();
  await db.delete(db.examSections).go();
  await db.delete(db.exams).go();
  await db.delete(db.students).go();
  await db.delete(db.colleges).go();
  await db.close();

  await BackupPlatform.wipeNativeDatabaseFiles();
  await MediaStore.clearAllMedia();
  await ref.read(appLockServiceProvider).disableLock();
  final prefs = await SharedPreferences.getInstance();
  await prefs.clear();
  ref.read(dbGenerationProvider.notifier).bump();
}
