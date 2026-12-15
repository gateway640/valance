import 'dart:convert';
import 'dart:typed_data';

import 'package:shared_preferences/shared_preferences.dart';

class MediaStore {
  MediaStore._();

  static final Map<String, Uint8List> _mem = {};
  static const _prefPrefix = 'omr_web_media_';

  static Future<String> saveBytes({
    required String category,
    required String filename,
    required Uint8List bytes,
  }) async {
    final key = 'mem://$category/$filename';
    _mem[key] = bytes;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('$_prefPrefix$key', base64Encode(bytes));
    } catch (_) {}
    return key;
  }

  static Future<Uint8List?> readBytes(String? pathOrKey) async {
    if (pathOrKey == null || pathOrKey.trim().isEmpty) return null;
    final cached = _mem[pathOrKey];
    if (cached != null) return cached;
    try {
      final prefs = await SharedPreferences.getInstance();
      final b64 = prefs.getString('$_prefPrefix$pathOrKey');
      if (b64 != null) {
        final decoded = base64Decode(b64);
        _mem[pathOrKey] = decoded;
        return decoded;
      }
    } catch (_) {}
    return null;
  }

  static Future<bool> exists(String? pathOrKey) async {
    return (await readBytes(pathOrKey)) != null;
  }

  static Future<void> deleteFile(String? pathOrKey) async {
    if (pathOrKey == null) return;
    _mem.remove(pathOrKey);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('$_prefPrefix$pathOrKey');
    } catch (_) {}
  }

  static Future<void> clearAllMedia() async {
    _mem.clear();
    try {
      final prefs = await SharedPreferences.getInstance();
      final keys = prefs.getKeys().where((k) => k.startsWith(_prefPrefix)).toList();
      for (final k in keys) {
        await prefs.remove(k);
      }
    } catch (_) {}
  }
}
