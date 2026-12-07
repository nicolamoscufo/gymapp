// Transitional compatibility with the rest of the app; migrate together.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymapp/local_sqlite_store.dart';
import 'package:gymapp/screens/scientific_builder_screen.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  testWidgets('builder starts unconfirmed and editing intake invalidates consent', (tester) async {
    tester.view.physicalSize = const Size(1000, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final db = LocalSqliteStore(factoryOverride: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath);
    addTearDown(db.close);
    final storage = await tester.runAsync(() => db.scientific);
    await tester.pumpWidget(MaterialApp(home:
      ScientificBuilderScreen(storage: storage!, catalog: [])));
    expect(tester.widgetList<ChoiceChip>(find.byType(ChoiceChip))
      .every((c) => !c.selected), isTrue);
    final consent = find.byKey(const ValueKey('scientific-intake-confirm'));
    final generate = find.byKey(const ValueKey('scientific-generate-draft'));
    await tester.scrollUntilVisible(consent, 300, scrollable: find.descendant(of: find.byType(ListView), matching: find.byType(Scrollable)).first);
    expect(tester.widget<CheckboxListTile>(consent).value, isFalse);
    await tester.tap(consent);
    await tester.pumpAndSettle();
    expect(tester.widget<CheckboxListTile>(consent).value, isTrue);
    await tester.scrollUntilVisible(generate, 300, scrollable: find.descendant(of: find.byType(ListView), matching: find.byType(Scrollable)).first);
    expect(tester.widget<FilledButton>(generate).onPressed, isNull);
    final budget = find.byKey(const ValueKey('scientific-budget'));
    await tester.scrollUntilVisible(budget, -300, scrollable: find.descendant(of: find.byType(ListView), matching: find.byType(Scrollable)).first);
    await tester.enterText(budget, '22');
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(consent, 300, scrollable: find.descendant(of: find.byType(ListView), matching: find.byType(Scrollable)).first);
    expect(tester.widget<CheckboxListTile>(consent).value, isFalse);
    final drafts = await tester.runAsync(() => storage.listDrafts());
    expect(drafts, isEmpty);
  });
}
