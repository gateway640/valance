import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/utils/media_store.dart';
import '../domain/question_paper_models.dart';

class QuestionPaperRepository {
  static const _category = 'question_papers';
  static const _indexFilename = 'qp_index.json';
  static const _indexPathPrefKey = 'qp_index_path_v1';

  final StreamController<void> _changes = StreamController<void>.broadcast();

  Stream<List<EamcetQuestionPaper>> watchAll() async* {
    yield await listAll();
    await for (final _ in _changes.stream) {
      yield await listAll();
    }
  }

  Stream<EamcetQuestionPaper?> watchById(String id) async* {
    yield await getById(id);
    await for (final _ in _changes.stream) {
      yield await getById(id);
    }
  }

  Future<List<EamcetQuestionPaper>> listAll() async {
    final map = await _readIndexMap();
    final papers = <EamcetQuestionPaper>[];
    for (final entry in map.entries) {
      final p = await _readPaperByPathOrId(entry.key, entry.value);
      if (p != null) papers.add(p);
    }
    papers.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return papers;
  }

  Future<EamcetQuestionPaper?> getById(String id) async {
    if (id.trim().isEmpty) return null;
    final map = await _readIndexMap();
    return _readPaperByPathOrId(id, map[id]);
  }

  Future<EamcetQuestionPaper?> _readPaperByPathOrId(
    String id,
    String? mappedPath,
  ) async {
    final candidates = [
      if (mappedPath != null && mappedPath.trim().isNotEmpty) mappedPath,
      'mem://$_category/qp_$id.json',
    ];
    for (final path in candidates) {
      final bytes = await MediaStore.readBytes(path);
      if (bytes != null) {
        try {
          return EamcetQuestionPaper.fromJsonString(utf8.decode(bytes));
        } catch (_) {}
      }
    }
    return null;
  }

  Future<void> save(EamcetQuestionPaper paper) async {
    final updated = paper.copyWith(updatedAt: DateTime.now()).orderedBySlot();
    final jsonBytes = Uint8List.fromList(utf8.encode(updated.toJsonString()));
    final savedPath = await MediaStore.saveBytes(
      category: _category,
      filename: 'qp_${updated.id}.json',
      bytes: jsonBytes,
    );
    await _upsertIndex(updated.id, savedPath);
    if (!_changes.isClosed) _changes.add(null);
  }

  Future<void> delete(String id) async {
    final map = await _readIndexMap();
    final mappedPath = map.remove(id);
    await MediaStore.deleteFile(mappedPath ?? 'mem://$_category/qp_$id.json');
    await _writeIndexMap(map);
    if (!_changes.isClosed) _changes.add(null);
  }

  void dispose() {
    _changes.close();
  }

  Future<Map<String, String>> _readIndexMap() async {
    String? indexPath;
    try {
      final prefs = await SharedPreferences.getInstance();
      indexPath = prefs.getString(_indexPathPrefKey);
    } catch (_) {}

    final bytes = await MediaStore.readBytes(
      indexPath ?? 'mem://$_category/$_indexFilename',
    );
    if (bytes == null) return {};
    try {
      final decoded = jsonDecode(utf8.decode(bytes));
      if (decoded is Map) {
        return {
          for (final e in decoded.entries)
            e.key.toString(): e.value.toString(),
        };
      }
    } catch (_) {}
    return {};
  }

  Future<void> _writeIndexMap(Map<String, String> map) async {
    final bytes = Uint8List.fromList(utf8.encode(jsonEncode(map)));
    final savedIndexPath = await MediaStore.saveBytes(
      category: _category,
      filename: _indexFilename,
      bytes: bytes,
    );
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_indexPathPrefKey, savedIndexPath);
    } catch (_) {}
  }

  Future<void> _upsertIndex(String id, String savedFilePath) async {
    final map = await _readIndexMap();
    map[id] = savedFilePath;
    await _writeIndexMap(map);
  }
}
