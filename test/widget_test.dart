import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:valance/app/app.dart';
import 'package:valance/app/providers.dart';
import 'package:valance/core/database/app_database.dart';

void main() {
  testWidgets('ValanceOmrApp renders HomeScreen cleanly', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
        ],
        child: const ValanceOmrApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Valance OMR'), findsOneWidget);
    expect(find.text('Create OMR'), findsOneWidget);
    expect(find.text('Create Scan'), findsOneWidget);
  });
}
