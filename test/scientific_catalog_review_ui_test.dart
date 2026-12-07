// Transitional compatibility with the rest of the app.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymapp/exercise_catalog.dart';
import 'package:gymapp/screens/scientific_catalog_review_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('catalog review distinguishes variant problems and never activates', (tester) async {
    final catalog = await tester.runAsync(loadExerciseCatalog);
    await tester.pumpWidget(MaterialApp(home:
      ScientificCatalogReviewScreen(catalog: catalog!)));
    expect(find.text('80 varianti definite · 46 testi legacy compatibili'), findsOneWidget);
    final search = find.byKey(const ValueKey('scientific-variant-search'));
    await tester.enterText(search,'scientific-v013-hammer');
    await tester.pumpAndSettle();
    expect(find.text('Variante da verificare'),findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('scientific-v013-hammer')));
    await tester.pumpAndSettle();
    expect(find.textContaining('neutral grip maintained'),findsOneWidget);
    expect(find.textContaining('Instructions turn palms forward'),findsOneWidget);
    await tester.enterText(search,'scientific-v013-bench');
    await tester.pumpAndSettle();
    expect(find.text('Testo compatibile, revisione necessaria'),findsOneWidget);
    final filter = find.byKey(const ValueKey('scientific-variant-filter'));
    await tester.tap(filter);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('scientific-v013-bench')),findsNothing);
    expect(find.byType(FilledButton),findsNothing);
  });
}
