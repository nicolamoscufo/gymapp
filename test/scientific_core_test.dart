import 'package:flutter_test/flutter_test.dart';
import 'package:gymapp/scientific_core/catalog.dart';
import 'package:gymapp/scientific_core/engine.dart';

ScientificProfile profile(int days, {
  int minutes = 65, String recovery = 'good', bool pain = false,
  bool adult = true, bool clear = true, String experience = 'beginner',
  Set<String> equipment = const {'dumbbell', 'bench', 'cable', 'pulldown', 'seated_curl'},
  Set<String> excluded = const {},
}) => ScientificProfile(
  adult: adult, healthClear: clear, acutePain: pain,
  experience: experience, days: days, minutes: minutes,
  equipment: equipment, excluded: excluded, recovery: recovery,
);

void main() {
  const engine = ScientificCore();
  test('catalog snapshot contains 80 exercises and 16 muscle groups', () {
    expect(scientificCatalog.length, 80);
    expect(scientificMuscles.length, 16);
    var hash = 2166136261;
    for (final c in scientificCatalogRows.trim().codeUnits) {
      hash = ((hash ^ c) * 16777619) & 0xffffffff;
    }
    expect(hash, 0xdfb29448);
  });

  // Golden outputs obtained by executing Python v0.13 engine.base/volume/minutes.
  const upper = ['db_press', 'row', 'pulldown', 'lateral', 'curl', 'pushdown'];
  const lower = ['goblet', 'rdl', 'leg_curl', 'calf', 'crunch'];
  const push = ['db_press', 'lateral', 'pushdown'];
  const pull = ['row', 'pulldown', 'curl'];
  final expected = <int, List<List<String>>>{
    2: [[...upper, ...lower], [...upper, ...lower]],
    3: [
      ['db_press', 'row', 'pulldown', 'lateral', 'curl', 'goblet', 'rdl'],
      ['db_press', 'row', 'pushdown', 'leg_curl', 'calf', 'crunch'],
      ['pulldown', 'lateral', 'curl', 'pushdown', 'goblet', 'rdl', 'calf', 'crunch'],
    ],
    4: [upper, lower, upper, lower],
    5: [push, pull, lower, upper, lower],
    6: [push, pull, lower, push, pull, lower],
  };
  const expectedMinutes = {
    2: [42, 42], 3: [29, 27, 34], 4: [27, 24, 27, 24],
    5: [18, 17, 24, 27, 24], 6: [18, 17, 24, 18, 17, 24],
  };

  for (var days = 2; days <= 6; days++) {
    final n = days;
    test('Python golden: $n-day introductory plan', () {
      final p = profile(n);
      final plan = engine.introductoryDraft(p,
        confirmed: true, weeklySets: n == 3 ? 21 : 22, ageBand: '18-64');
      expect(plan.map((d) => d.map((s) => s.exercise).toList()).toList(), expected[n]);
      expect(plan.map(engine.estimateMinutes).toList(), expectedMinutes[n]);
      expect(engine.volume(plan).totalSets, n == 3 ? 21 : 22);
      expect(engine.validate(p, plan), isEmpty);
      expect(plan.expand((d) => d).every((s) => s.sets == 1 && s.rir == 3), isTrue);
    });
  }

  test('Python golden: all muscle counts and fractional sensitivity', () {
    final v = engine.volume(engine.baseCandidate(profile(4)));
    expect(v.direct, {
      'abs': 2, 'adductors': 0, 'back': 4, 'biceps': 2, 'calves': 2,
      'chest': 2, 'forearms': 0, 'front_delts': 0, 'glutes': 4,
      'hamstrings': 4, 'lateral_glutes': 0, 'quads': 2, 'rear_delts': 0,
      'side_delts': 2, 'traps': 0, 'triceps': 2,
    });
    expect(v.indirect, {
      'abs': 0, 'adductors': 2, 'back': 0, 'biceps': 4, 'calves': 0,
      'chest': 0, 'forearms': 0, 'front_delts': 2, 'glutes': 0,
      'hamstrings': 0, 'lateral_glutes': 0, 'quads': 0, 'rear_delts': 2,
      'side_delts': 0, 'traps': 0, 'triceps': 2,
    });
    expect(v.fractional()['biceps'], 4.0);
    expect(v.fractional(0)['biceps'], 2.0);
    expect(v.fractional(1)['biceps'], 6.0);
    expect(v.extendedSets, 0);
    expect(() => v.fractional(double.nan), throwsFormatException);
  });

  test('unilateral duration includes both sides', () {
    final plan = engine.baseCandidate(profile(4, excluded: {'row'}));
    expect(plan.first[1].exercise, 'db_row');
    expect(engine.estimateMinutes(plan.first), 28);
  });

  test('screening and infeasible requests fail closed', () {
    for (final p in [
      profile(4, pain: true), profile(4, adult: false), profile(4, clear: false),
      profile(4, recovery: 'poor'), profile(4, experience: 'advanced'),
      profile(1), profile(4, equipment: {}), profile(2, minutes: 20),
    ]) {
      expect(() => engine.baseCandidate(p), throwsFormatException);
    }
  });

  test('introductory proposal needs confirmation and exact budget', () {
    for (final confirmed in [true, false]) {
      expect(() => engine.introductoryDraft(profile(4), confirmed: confirmed,
        weeklySets: 23, ageBand: '18-64'), throwsFormatException);
    }
    expect(() => engine.introductoryDraft(profile(4), confirmed: false,
      weeklySets: 22, ageBand: '18-64'), throwsFormatException);
    expect(() => engine.introductoryDraft(profile(4, recovery: 'unknown'),
      confirmed: true, weeklySets: 22, ageBand: '18-64'), throwsFormatException);
  });

  test('altered evidence and duplicate exercise are rejected', () {
    final plan = engine.baseCandidate(profile(4));
    final row = plan.first.first;
    final bad = ScientificSet(exercise: row.exercise, sets: row.sets,
      minReps: row.minReps, maxReps: row.maxReps, rir: row.rir, rest: row.rest,
      technique: 'straight', evidence: {'fake'});
    final candidate = [[bad, ...plan.first], ...plan.skip(1)];
    final errors = engine.validate(profile(4), candidate);
    expect(errors.any((s) => s.contains('duplicate')), isTrue);
    expect(errors.any((s) => s.contains('evidence mismatch')), isTrue);
  });

  test('candidate collections cannot be altered in place', () {
    final plan = engine.baseCandidate(profile(4));
    expect(() => plan.clear(), throwsUnsupportedError);
    expect(() => plan.first.clear(), throwsUnsupportedError);
    expect(() => plan.first.first.evidence.clear(), throwsUnsupportedError);
  });
}
