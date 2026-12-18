import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:cryptography/cryptography.dart';
import 'package:drift/drift.dart';
import 'package:path/path.dart' as p;

import '../database/app_database.dart';
import '../utils/media_store.dart';
import 'backup_platform.dart';

class BackupPasswordException implements Exception {
  BackupPasswordException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Encrypted full-device backup and restore service (AES-GCM 256 + PBKDF2 + ZIP).
class BackupService {
  BackupService._();

  static final List<int> _magic = utf8.encode('OMRBK1');
  static const int _saltLen = 16;
  static const int _nonceLen = 12;
  static const int _macLen = 16;

  static Future<Uint8List> exportEncryptedBackup({
    required AppDatabase db,
    required String passphrase,
  }) async {
    if (passphrase.length < 4) {
      throw ArgumentError('Passphrase must be at least 4 characters');
    }

    final dbBytes = await BackupPlatform.snapshotDatabaseBytes(db);
    final archive = Archive();
    archive.addFile(ArchiveFile('valance_omr.sqlite', dbBytes.length, dbBytes));

    final addedRelPaths = <String>{};
    final pathMap = <String, String>{};

    Future<void> addReferencedFile(String? originalPath, String category) async {
      if (originalPath == null || originalPath.trim().isEmpty) return;
      if (pathMap.containsKey(originalPath)) return;
      final bytes = await MediaStore.readBytes(originalPath);
      if (bytes == null) return;

      final base = p.basename(originalPath);
      var rel = 'files/$category/$base';
      var counter = 1;
      while (addedRelPaths.contains(rel)) {
        rel = 'files/$category/${counter}_$base';
        counter++;
      }
      addedRelPaths.add(rel);
      pathMap[originalPath] = rel;
      archive.addFile(ArchiveFile(rel, bytes.length, bytes));
    }

    for (final c in await db.select(db.colleges).get()) {
      await addReferencedFile(c.logoPath, 'college');
    }
    for (final s in await db.select(db.students).get()) {
      await addReferencedFile(s.photoPath, 'students');
    }
    for (final es in await db.select(db.examStudents).get()) {
      await addReferencedFile(es.snapshotPhotoPath, 'students');
    }
    for (final sc in await db.select(db.scans).get()) {
      await addReferencedFile(sc.imagePath, 'scans');
      await addReferencedFile(sc.originalImagePath, 'scans_orig');
    }

    final manifest = jsonEncode({
      'version': 1,
      'createdAt': DateTime.now().toIso8601String(),
      'pathMap': pathMap,
    });
    final manifestBytes = utf8.encode(manifest);
    archive.addFile(
      ArchiveFile('manifest.json', manifestBytes.length, manifestBytes),
    );

    final zipBytes = Uint8List.fromList(ZipEncoder().encode(archive)!);
    return encryptArchiveBytes(zipBytes, passphrase);
  }

  /// Decrypts and verifies [encryptedBytes] and restores DB + files.
  static Future<void> restoreEncryptedBackup({
    required AppDatabase currentDb,
    required Uint8List encryptedBytes,
    required String passphrase,
  }) async {
    final zipBytes = await decryptArchiveBytes(encryptedBytes, passphrase);
    final archive = ZipDecoder().decodeBytes(zipBytes);

    ArchiveFile? dbEntry;
    ArchiveFile? manifestEntry;
    final fileEntries = <String, Uint8List>{};

    for (final f in archive) {
      if (!f.isFile) continue;
      if (f.name == 'valance_omr.sqlite') {
        dbEntry = f;
      } else if (f.name == 'manifest.json') {
        manifestEntry = f;
      } else if (f.name.startsWith('files/')) {
        fileEntries[f.name] = Uint8List.fromList(f.content as List<int>);
      }
    }

    if (dbEntry == null) {
      throw BackupPasswordException('Invalid backup archive: database missing');
    }

    final relToNewAbs = <String, String>{};
    for (final entry in fileEntries.entries) {
      final subRel = entry.key.replaceFirst('files/', '');
      final parts = subRel.split('/');
      final category = parts.length > 1 ? parts.first : 'restored';
      final filename = parts.length > 1 ? parts.sublist(1).join('_') : parts.first;
      final outPath = await MediaStore.saveBytes(
        category: category,
        filename: filename,
        bytes: entry.value,
      );
      relToNewAbs[entry.key] = outPath;
    }

    Map<String, String> oldToRel = {};
    if (manifestEntry != null) {
      final decoded = jsonDecode(
        utf8.decode(manifestEntry.content as List<int>),
      ) as Map<String, dynamic>;
      final rawMap = decoded['pathMap'] as Map<String, dynamic>? ?? {};
      oldToRel = rawMap.map((k, v) => MapEntry(k, v.toString()));
    }

    await BackupPlatform.replaceDatabaseBytes(
      currentDb: currentDb,
      dbBytes: Uint8List.fromList(dbEntry.content as List<int>),
      remapPaths: (reopened) async {
        if (oldToRel.isEmpty) return;
        for (final c in await reopened.select(reopened.colleges).get()) {
          final rel = c.logoPath != null ? oldToRel[c.logoPath!] : null;
          final next = rel != null ? relToNewAbs[rel] : null;
          if (next != null) {
            await (reopened.update(reopened.colleges)
                  ..where((t) => t.id.equals(c.id)))
                .write(CollegesCompanion(logoPath: Value(next)));
          }
        }
        for (final s in await reopened.select(reopened.students).get()) {
          final rel = s.photoPath != null ? oldToRel[s.photoPath!] : null;
          final next = rel != null ? relToNewAbs[rel] : null;
          if (next != null) {
            await (reopened.update(reopened.students)
                  ..where((t) => t.id.equals(s.id)))
                .write(StudentsCompanion(photoPath: Value(next)));
          }
        }
        for (final es in await reopened.select(reopened.examStudents).get()) {
          final rel =
              es.snapshotPhotoPath != null ? oldToRel[es.snapshotPhotoPath!] : null;
          final next = rel != null ? relToNewAbs[rel] : null;
          if (next != null) {
            await (reopened.update(reopened.examStudents)
                  ..where((t) => t.id.equals(es.id)))
                .write(ExamStudentsCompanion(snapshotPhotoPath: Value(next)));
          }
        }
        for (final sc in await reopened.select(reopened.scans).get()) {
          final rel = oldToRel[sc.imagePath];
          final next = rel != null ? relToNewAbs[rel] : null;
          final origRel = sc.originalImagePath != null
              ? oldToRel[sc.originalImagePath!]
              : null;
          final nextOrig = origRel != null ? relToNewAbs[origRel] : null;
          if (next != null || nextOrig != null) {
            await (reopened.update(reopened.scans)
                  ..where((t) => t.id.equals(sc.id)))
                .write(
              ScansCompanion(
                imagePath: next != null ? Value(next) : const Value.absent(),
                originalImagePath:
                    nextOrig != null ? Value(nextOrig) : const Value.absent(),
              ),
            );
          }
        }
      },
    );
  }

  static Future<Uint8List> encryptArchiveBytes(
    Uint8List plaintext,
    String passphrase,
  ) async {
    final rng = Random.secure();
    final salt = List<int>.generate(_saltLen, (_) => rng.nextInt(256));
    final nonce = List<int>.generate(_nonceLen, (_) => rng.nextInt(256));

    final key = await _deriveKey(passphrase, salt);
    final cipher = AesGcm.with256bits();
    final box = await cipher.encrypt(
      plaintext,
      secretKey: key,
      nonce: nonce,
    );

    final out = BytesBuilder(copy: false);
    out.add(_magic);
    out.add(salt);
    out.add(box.nonce);
    out.add(box.mac.bytes);
    out.add(box.cipherText);
    return out.toBytes();
  }

  static Future<Uint8List> decryptArchiveBytes(
    Uint8List blob,
    String passphrase,
  ) async {
    final minLen = _magic.length + _saltLen + _nonceLen + _macLen;
    if (blob.length < minLen) {
      throw BackupPasswordException('Corrupted or invalid backup file');
    }
    for (var i = 0; i < _magic.length; i++) {
      if (blob[i] != _magic[i]) {
        throw BackupPasswordException('Not a valid Valance OMR backup file');
      }
    }
    var offset = _magic.length;
    final salt = blob.sublist(offset, offset + _saltLen);
    offset += _saltLen;
    final nonce = blob.sublist(offset, offset + _nonceLen);
    offset += _nonceLen;
    final macBytes = blob.sublist(offset, offset + _macLen);
    offset += _macLen;
    final cipherText = blob.sublist(offset);

    final key = await _deriveKey(passphrase, salt);
    final cipher = AesGcm.with256bits();
    try {
      final clear = await cipher.decrypt(
        SecretBox(cipherText, nonce: nonce, mac: Mac(macBytes)),
        secretKey: key,
      );
      return Uint8List.fromList(clear);
    } on SecretBoxAuthenticationError {
      throw BackupPasswordException('Incorrect passphrase or corrupted backup');
    }
  }

  static Future<SecretKey> _deriveKey(String passphrase, List<int> salt) {
    final pbkdf2 = Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: 100000,
      bits: 256,
    );
    return pbkdf2.deriveKeyFromPassword(password: passphrase, nonce: salt);
  }
}
