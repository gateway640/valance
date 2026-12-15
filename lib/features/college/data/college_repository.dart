import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../../../core/utils/media_store.dart';

class CollegeRepository {
  CollegeRepository(this._db);

  final AppDatabase _db;

  Stream<College?> watchCollege() {
    return (_db.select(_db.colleges)..limit(1)).watchSingleOrNull();
  }

  Future<College?> getCollege() {
    return (_db.select(_db.colleges)..limit(1)).getSingleOrNull();
  }

  Future<String> saveLogoBytes(Uint8List bytes, {String ext = 'png'}) {
    return MediaStore.saveBytes(
      category: 'college',
      filename: 'logo_${DateTime.now().millisecondsSinceEpoch}.$ext',
      bytes: bytes,
    );
  }

  Future<void> saveCollege({
    required String name,
    required String address,
    String? logoPath,
  }) async {
    final existing = await getCollege();
    if (existing == null) {
      await _db.into(_db.colleges).insert(
            CollegesCompanion.insert(
              name: name.trim(),
              address: Value(address.trim()),
              logoPath: Value(logoPath),
              updatedAt: Value(DateTime.now()),
            ),
          );
    } else {
      await (_db.update(_db.colleges)..where((t) => t.id.equals(existing.id)))
          .write(
        CollegesCompanion(
          name: Value(name.trim()),
          address: Value(address.trim()),
          logoPath: Value(logoPath),
          updatedAt: Value(DateTime.now()),
        ),
      );
    }
  }
}
