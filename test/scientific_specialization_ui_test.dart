// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymapp/screens/scientific_specialization_screen.dart';

void main() {
  testWidgets('explicit single target, staged counts and invalidation on edit', (tester) async {
    tester.view.physicalSize = const Size(1000, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final calls = <String>[];
    await tester.pumpWidget(MaterialApp(home: ScientificSpecializationScreen(
      review: (target) async {
        calls.add(target);
        return {
          'status':'local_review_only', 'read_only':true,
          'specialization_eligible':false, 'active_scientific_program':false,
          'program_state':'staged_not_active', 'target':target,
          'staged_direct_sets':4, 'staged_indirect_sets':2,
          'staged_fractional_sets':5.0, 'recorded_days_last_7':3,
        };
      },
    )));
    final button = find.byKey(const ValueKey('specialization-review'));
    expect(tester.widget<FilledButton>(button).onPressed,isNull);
    await tester.tap(find.byKey(const ValueKey('specialization-chest')));
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(calls,['chest']);
    expect(find.text('Serie dirette preparate: 4'),findsOneWidget);
    expect(find.textContaining('Specializzazione non abilitata'),findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('specialization-biceps')));
    await tester.pumpAndSettle();
    expect(find.text('Serie dirette preparate: 4'),findsNothing);
    expect(tester.widgetList<ChoiceChip>(find.byType(ChoiceChip))
        .where((c)=>c.selected),hasLength(1));
  });

  testWidgets('rejects unexpected eligibility even from a supplied review', (tester) async {
    tester.view.physicalSize = const Size(1000, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(home: ScientificSpecializationScreen(
      review: (_) async => {'status':'local_review_only','read_only':true,
        'specialization_eligible':true,'active_scientific_program':false},
    )));
    await tester.tap(find.byKey(const ValueKey('specialization-chest')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('specialization-review')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Revisione non disponibile'),findsOneWidget);
  });
}
