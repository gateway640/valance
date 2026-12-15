import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:valance/core/security/backup_service.dart';

void main() {
  test('BackupService AES-GCM encrypts, decrypts, and rejects wrong passphrase', () async {
    final plaintext = Uint8List.fromList(utf8.encode('valance-omr-backup-payload-12345'));
    final encrypted = await BackupService.encryptArchiveBytes(plaintext, 'SecretPass99');

    expect(encrypted.length, greaterThan(plaintext.length));
    final decrypted = await BackupService.decryptArchiveBytes(encrypted, 'SecretPass99');
    expect(decrypted, plaintext);

    await expectLater(
      () => BackupService.decryptArchiveBytes(encrypted, 'WrongPass'),
      throwsA(isA<BackupPasswordException>()),
    );
  });
}
