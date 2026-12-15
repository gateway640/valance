import 'dart:typed_data';

import '../database/app_database.dart';

class BackupPlatform {
  BackupPlatform._();

  static Future<Uint8List> snapshotDatabaseBytes(AppDatabase db) async {
    throw UnsupportedError(
      'SQLite binary backup snapshot is only supported on Android/Desktop.',
    );
  }

  static Future<void> replaceDatabaseBytes({
    required AppDatabase currentDb,
    required Uint8List dbBytes,
    required Future<void> Function(AppDatabase reopened) remapPaths,
  }) async {
    throw UnsupportedError(
      'SQLite binary backup restore is only supported on Android/Desktop.',
    );
  }

  static Future<void> wipeNativeDatabaseFiles() async {}
}
