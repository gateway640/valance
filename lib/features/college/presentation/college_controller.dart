import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/database/app_database.dart';

final collegeStreamProvider = StreamProvider<College?>((ref) {
  return ref.watch(collegeRepositoryProvider).watchCollege();
});

class CollegeController extends Notifier<AsyncValue<void>> {
  @override
  AsyncValue<void> build() => const AsyncData(null);

  Future<String> saveLogoBytes(Uint8List bytes, {String ext = 'png'}) {
    return ref.read(collegeRepositoryProvider).saveLogoBytes(bytes, ext: ext);
  }

  Future<void> saveCollege({
    required String name,
    required String address,
    String? logoPath,
  }) async {
    state = const AsyncLoading();
    try {
      await ref.read(collegeRepositoryProvider).saveCollege(
            name: name,
            address: address,
            logoPath: logoPath,
          );
      if (!ref.mounted) return;
      state = const AsyncData(null);
    } catch (e, st) {
      if (!ref.mounted) return;
      state = AsyncError(e, st);
      rethrow;
    }
  }
}

final collegeControllerProvider =
    NotifierProvider<CollegeController, AsyncValue<void>>(
  CollegeController.new,
);
