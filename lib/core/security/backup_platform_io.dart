import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../database/app_database.dart';

class BackupPlatform {
  BackupPlatform._();

  static Future<Uint8List> snapshotDatabaseBytes(AppDatabase db) async {
    final tempDir = await getTemporaryDirectory();
    final snapshotPath = p.join(
      tempDir.path,
      'omr_backup_snap_${DateTime.now().millisecondsSinceEpoch}.sqlite',
    );
    final snapshotFile = File(snapshotPath);
    if (await snapshotFile.exists()) {
      await snapshotFile.delete();
    }
    try {
      await db.customStatement('VACUUM INTO ?', [snapshotPath]);
      return await snapshotFile.readAsBytes();
    } finally {
      if (await snapshotFile.exists()) {
        await snapshotFile.delete();
      }
    }
  }

  static Future<void> replaceDatabaseBytes({
    required AppDatabase currentDb,
    required Uint8List dbBytes,
    required Future<void> Function(AppDatabase reopened) remapPaths,
  }) async {
    final docsDir = await getApplicationDocumentsDirectory();
    await currentDb.close();

    final dbFile = File(p.join(docsDir.path, 'valance_omr.sqlite'));
    for (final side in ['${dbFile.path}-wal', '${dbFile.path}-shm']) {
      final f = File(side);
      if (await f.exists()) await f.delete();
    }
    await dbFile.writeAsBytes(dbBytes, flush: true);

    final reopened = AppDatabase();
    try {
      await remapPaths(reopened);
    } finally {
      await reopened.close();
    }
  }

  static Future<void> wipeNativeDatabaseFiles() async {
    final docsDir = await getApplicationDocumentsDirectory();
    final dbFile = File(p.join(docsDir.path, 'valance_omr.sqlite'));
    for (final path in [dbFile.path, '${dbFile.path}-wal', '${dbFile.path}-shm']) {
      final f = File(path);
      if (await f.exists()) await f.delete();
    }
  }
}
