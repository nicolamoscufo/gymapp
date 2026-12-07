// Transitional compatibility with the rest of the app; migrate together.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymapp/local_sqlite_store.dart';
import 'package:gymapp/screens/scientific_checkin_dialog.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  testWidgets('check-in requires explicit selections, cancel does not write', (tester) async {
    final store = LocalSqliteStore(factoryOverride: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath);
    addTearDown(store.close);
    final persistence = await tester.runAsync(() => store.scientific);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body:
      ScientificCheckinDialog(store: persistence!, date: '2026-12-07',
        revision: 0, clock: () => DateTime(2026,12,7,12)))));
    final save = find.byKey(const ValueKey('scientific-checkin-save'));
    expect(tester.widget<FilledButton>(save).onPressed, isNull);
    final pain = find.byKey(const ValueKey('scientific-pain-false'));
    await tester.ensureVisible(pain);
    await tester.tap(pain);
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(save).onPressed, isNull);
    final symptoms = find.byKey(const ValueKey('scientific-symptoms-false'));
    await tester.ensureVisible(symptoms);
    await tester.tap(symptoms);
    await tester.pumpAndSettle();
    for (final k in ['sleep_quality', 'readiness', 'stress', 'soreness']) {
      final chip = find.byKey(ValueKey('$k-3'));
      await tester.ensureVisible(chip);
      await tester.tap(chip);
      await tester.pumpAndSettle();
    }
    expect(tester.widget<FilledButton>(save).onPressed, isNotNull);
    final records = await tester.runAsync(() => persistence.recoveryWindow('2026-12-07'));
    expect(records, isEmpty);
  });
}
