// Transitional compatibility with the rest of the app.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymapp/local_sqlite_store.dart';
import 'package:gymapp/screens/scientific_observation_screen.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'scientific_observation_test.dart' as fixture;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  testWidgets('observation requires explicit answers and confirmation before save', (tester) async {
    tester.view.physicalSize = const Size(1000, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final db = LocalSqliteStore(factoryOverride: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath);
    addTearDown(db.close);
    final storage = await tester.runAsync(() async {
      final s = await db.scientific;
      await db.replaceScheduleVersions([fixture.version()]);
      await db.replaceHistory([fixture.session('a',1)]);
      return s;
    });
    final store = storage!.observations;
    final observation = await tester.runAsync(() =>
      store.read('a','e-a',now:fixture.now));
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:
      ScientificObservationDialog(store:store,observation:observation!,
        clock:()=>fixture.now))));
    final save = find.byKey(const ValueKey('obs-save'));
    expect(tester.widget<FilledButton>(save).onPressed,isNull);
    expect(tester.widgetList<ChoiceChip>(find.byType(ChoiceChip))
      .every((c)=>!c.selected),isTrue);
    final setup = find.byKey(const ValueKey('obs-setup'));
    await tester.ensureVisible(setup);
    await tester.enterText(setup,'bench-A');
    await tester.pumpAndSettle();
    for (final id in ['mode-external','unit-kg','basis-total','rom-consistent',
      'technique-consistent','comparable-yes','pain-no']) {
      final chip = find.byKey(ValueKey('obs-$id'));
      await tester.ensureVisible(chip);
      await tester.tap(chip);
      await tester.pumpAndSettle();
    }
    expect(tester.widget<FilledButton>(save).onPressed,isNull);
    final confirm = find.byKey(const ValueKey('obs-confirm'));
    await tester.ensureVisible(confirm);
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(save).onPressed,isNotNull);
    await tester.ensureVisible(setup);
    await tester.enterText(setup,'bench-B');
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(save).onPressed,isNull);
    final result = await tester.runAsync(() => store.read('a','e-a',now:fixture.now));
    expect(result!.status,'not_recorded');
  });
}
