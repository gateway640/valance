import 'package:drift/native.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:valance/app/app.dart';
import 'package:valance/app/providers.dart';
import 'package:valance/core/database/app_database.dart';
import 'package:valance/core/security/app_lock_service.dart';
import 'package:valance/features/settings/presentation/settings_controller.dart';

void main() {
  testWidgets('ValanceOmrApp renders HomeScreen cleanly', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          appLockConfigProvider.overrideWith(
            (ref) async => const AppLockConfig(
              enabled: false,
              hasPin: false,
              biometricEnabled: false,
            ),
          ),
        ],
        child: const ValanceOmrApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('NRI OMR'), findsOneWidget);
    expect(find.text('Create OMR'), findsOneWidget);
    expect(find.text('Quick Scan'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 50));
    await tester.runAsync(() => db.close());
    await tester.pump(const Duration(milliseconds: 50));
  });
}
