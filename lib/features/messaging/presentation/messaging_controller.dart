import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/database/app_database.dart';
import '../data/messaging_repository.dart';

final parentMessagesStreamProvider = StreamProvider.family<
    List<ParentMessageItem>, int>((ref, examId) {
  final templateAsync = ref.watch(whatsAppTemplateProvider);
  final template = templateAsync.value ?? '';
  return ref.watch(messagingRepositoryProvider).watchParentMessages(
        examId: examId,
        template: template,
      );
});

class MessagingController extends Notifier<AsyncValue<void>> {
  @override
  AsyncValue<void> build() => const AsyncData(null);

  Future<bool> openWhatsApp({
    required Exam exam,
    required ParentMessageItem item,
  }) {
    return ref.read(messagingRepositoryProvider).openWhatsApp(
          exam: exam,
          item: item,
        );
  }

  Future<void> markStatus({
    required int resultId,
    required MessageDeliveryStatus status,
    String? error,
  }) {
    return ref.read(messagingRepositoryProvider).markStatus(
          resultId: resultId,
          status: status,
          error: error,
        );
  }
}

final messagingControllerProvider =
    NotifierProvider<MessagingController, AsyncValue<void>>(
  MessagingController.new,
);
