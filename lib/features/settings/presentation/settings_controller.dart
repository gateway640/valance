import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/security/app_lock_service.dart';
import '../../../core/security/backup_service.dart';

final appLockConfigProvider = FutureProvider<AppLockConfig>((ref) {
  return ref.watch(appLockServiceProvider).getConfig();
});

class SettingsController extends Notifier<AsyncValue<void>> {
  @override
  AsyncValue<void> build() => const AsyncData(null);

  Future<Uint8List> exportEncryptedBackup(String passphrase) async {
    state = const AsyncLoading();
    try {
      final db = ref.read(appDatabaseProvider);
      final bytes = await BackupService.exportEncryptedBackup(
        db: db,
        passphrase: passphrase,
      );
      if (!ref.mounted) return bytes;
      state = const AsyncData(null);
      return bytes;
    } catch (e, st) {
      if (!ref.mounted) rethrow;
      state = AsyncError(e, st);
      rethrow;
    }
  }

  Future<void> restoreEncryptedBackup({
    required Uint8List bytes,
    required String passphrase,
  }) async {
    state = const AsyncLoading();
    try {
      final db = ref.read(appDatabaseProvider);
      await BackupService.restoreEncryptedBackup(
        currentDb: db,
        encryptedBytes: bytes,
        passphrase: passphrase,
      );
      if (!ref.mounted) return;
      ref.read(dbGenerationProvider.notifier).bump();
      state = const AsyncData(null);
    } catch (e, st) {
      if (!ref.mounted) rethrow;
      state = AsyncError(e, st);
      rethrow;
    }
  }
}

final settingsControllerProvider =
    NotifierProvider<SettingsController, AsyncValue<void>>(
  SettingsController.new,
);
