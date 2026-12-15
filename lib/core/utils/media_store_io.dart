import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class MediaStore {
  MediaStore._();

  static Future<String> saveBytes({
    required String category,
    required String filename,
    required Uint8List bytes,
  }) async {
    final docsDir = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(docsDir.path, 'omr_media', category));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    final file = File(p.join(dir.path, filename));
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }

  static Future<Uint8List?> readBytes(String? pathOrKey) async {
    if (pathOrKey == null || pathOrKey.trim().isEmpty) return null;
    final f = File(pathOrKey);
    if (!await f.exists()) return null;
    return f.readAsBytes();
  }

  static Future<bool> exists(String? pathOrKey) async {
    if (pathOrKey == null || pathOrKey.trim().isEmpty) return false;
    return File(pathOrKey).exists();
  }

  static Future<void> deleteFile(String? pathOrKey) async {
    if (pathOrKey == null || pathOrKey.trim().isEmpty) return;
    final f = File(pathOrKey);
    if (await f.exists()) {
      await f.delete();
    }
  }

  static Future<void> clearAllMedia() async {
    final docsDir = await getApplicationDocumentsDirectory();
    final mediaDir = Directory(p.join(docsDir.path, 'omr_media'));
    if (await mediaDir.exists()) {
      await mediaDir.delete(recursive: true);
    }
  }
}
