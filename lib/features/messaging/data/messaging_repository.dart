import 'package:drift/drift.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/database/app_database.dart';
import '../../../core/utils/money_marks.dart';
import '../../../core/utils/phone_normalizer.dart';

enum MessageDeliveryStatus {
  pending('pending', 'Pending'),
  opened('opened', 'Opened'),
  sent('sent', 'Sent'),
  failed('failed', 'Failed');

  const MessageDeliveryStatus(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static MessageDeliveryStatus fromDb(String value) {
    return MessageDeliveryStatus.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => MessageDeliveryStatus.pending,
    );
  }
}

class ParentMessageItem {
  const ParentMessageItem({
    required this.result,
    required this.examStudent,
    required this.messageStatus,
    required this.messageText,
    required this.waMeUri,
    this.messageId,
    this.error,
    this.updatedAt,
  });

  final Result result;
  final ExamStudent examStudent;
  final MessageDeliveryStatus messageStatus;
  final String messageText;
  final Uri? waMeUri;
  final int? messageId;
  final String? error;
  final DateTime? updatedAt;
}

class MessagingRepository {
  MessagingRepository(this._db);

  final AppDatabase _db;

  static String renderMessage({
    required String template,
    required Exam exam,
    required College? college,
    required ExamStudent student,
    required Result result,
  }) {
    final dateStr = DateFormat('dd MMM yyyy').format(exam.examDate);
    return template
        .replaceAll('{student}', student.snapshotName)
        .replaceAll('{pin}', student.snapshotPin)
        .replaceAll('{score}', MarksUtils.formatHundredths(result.score))
        .replaceAll('{max}', MarksUtils.formatHundredths(result.maxScore))
        .replaceAll('{exam}', exam.name)
        .replaceAll('{date}', dateStr)
        .replaceAll('{college}', college?.name ?? '');
  }

  Stream<List<ParentMessageItem>> watchParentMessages({
    required int examId,
    required String template,
  }) {
    return _db.customSelect(
      'SELECT 1',
      readsFrom: {
        _db.exams,
        _db.colleges,
        _db.examStudents,
        _db.results,
        _db.messages,
      },
    ).watch().asyncMap(
          (_) => getParentMessages(examId: examId, template: template),
        );
  }

  Future<List<ParentMessageItem>> getParentMessages({
    required int examId,
    required String template,
  }) async {
    final exam = await (_db.select(_db.exams)..where((t) => t.id.equals(examId)))
        .getSingleOrNull();
    if (exam == null) return const [];

    final college = await (_db.select(_db.colleges)..limit(1)).getSingleOrNull();
    final examStudents = await (_db.select(_db.examStudents)
          ..where((t) => t.examId.equals(examId))
          ..orderBy([(t) => OrderingTerm.asc(t.snapshotPin)]))
        .get();
    final esIds = examStudents.map((e) => e.id).toList();
    if (esIds.isEmpty) return const [];

    final results = await (_db.select(_db.results)
          ..where((t) => t.examStudentId.isIn(esIds)))
        .get();
    final resultByEs = {for (final r in results) r.examStudentId: r};

    final resultIds = results.map((r) => r.id).toList();
    final msgs = resultIds.isEmpty
        ? <Message>[]
        : await (_db.select(_db.messages)
              ..where((t) => t.resultId.isIn(resultIds)))
            .get();
    final msgByResult = {for (final m in msgs) m.resultId: m};

    final items = <ParentMessageItem>[];
    for (final es in examStudents) {
      final res = resultByEs[es.id];
      if (res == null) continue;
      if (!es.snapshotConsent || es.snapshotParentPhone.trim().isEmpty) {
        continue;
      }

      final text = renderMessage(
        template: template.isEmpty
            ? AppConstants.defaultWhatsAppTemplate
            : template,
        exam: exam,
        college: college,
        student: es,
        result: res,
      );

      final normalized =
          PhoneNormalizer.normalizeIndianMobile(es.snapshotParentPhone);
      final waDigits =
          normalized != null ? PhoneNormalizer.toWaMeDigits(normalized) : '';
      final uri = waDigits.isNotEmpty
          ? Uri.parse(
              'https://wa.me/$waDigits?text=${Uri.encodeComponent(text)}',
            )
          : null;

      final existingMsg = msgByResult[res.id];
      items.add(
        ParentMessageItem(
          result: res,
          examStudent: es,
          messageStatus: existingMsg != null
              ? MessageDeliveryStatus.fromDb(existingMsg.status)
              : MessageDeliveryStatus.pending,
          messageText: text,
          waMeUri: uri,
          messageId: existingMsg?.id,
          error: existingMsg?.error,
          updatedAt: existingMsg?.updatedAt,
        ),
      );
    }
    return items;
  }

  /// Opens WhatsApp via wa.me ONLY if exam is approved. Marks status as `opened`.
  Future<bool> openWhatsApp({
    required Exam exam,
    required ParentMessageItem item,
  }) async {
    if (exam.status != ExamStatus.approved.dbValue) {
      throw StateError('Nothing can be sent to parents before exam approval');
    }
    if (item.waMeUri == null) {
      await _upsertMessageStatus(
        resultId: item.result.id,
        status: MessageDeliveryStatus.failed,
        error: 'Invalid parent phone number',
      );
      return false;
    }

    final launched = await launchUrl(
      item.waMeUri!,
      mode: LaunchMode.externalApplication,
    );
    if (launched) {
      await _upsertMessageStatus(
        resultId: item.result.id,
        status: MessageDeliveryStatus.opened,
      );
      return true;
    } else {
      await _upsertMessageStatus(
        resultId: item.result.id,
        status: MessageDeliveryStatus.failed,
        error: 'Could not open WhatsApp',
      );
      return false;
    }
  }

  Future<void> markStatus({
    required int resultId,
    required MessageDeliveryStatus status,
    String? error,
  }) {
    return _upsertMessageStatus(
      resultId: resultId,
      status: status,
      error: error,
    );
  }

  Future<void> _upsertMessageStatus({
    required int resultId,
    required MessageDeliveryStatus status,
    String? error,
  }) async {
    final existing = await (_db.select(_db.messages)
          ..where((t) => t.resultId.equals(resultId)))
        .getSingleOrNull();
    if (existing == null) {
      await _db.into(_db.messages).insert(
            MessagesCompanion.insert(
              resultId: resultId,
              channel: const Value('whatsapp'),
              status: Value(status.dbValue),
              updatedAt: Value(DateTime.now()),
              error: Value(error),
            ),
          );
    } else {
      await (_db.update(_db.messages)..where((t) => t.id.equals(existing.id)))
          .write(
        MessagesCompanion(
          status: Value(status.dbValue),
          updatedAt: Value(DateTime.now()),
          error: Value(error),
        ),
      );
    }
  }
}
