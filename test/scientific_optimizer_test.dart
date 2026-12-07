import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gymapp/scientific_core/catalog.dart';
import 'package:gymapp/scientific_core/mathematical_optimizer.dart';
import 'package:gymapp/scientific_core/prescription_audit.dart';

typedef Json = Map<String, dynamic>;
const optimizer = MathematicalOptimizer();

Json fixture() => jsonDecode(jsonEncode({
  'profile': {
    'adult': true, 'health_clear': true, 'acute_pain': false,
    'experience': 'intermediate', 'days': 4, 'minutes': 65,
    'equipment': ['dumbbell', 'bench', 'cable', 'pulldown', 'seated_curl'],
    'excluded': [], 'recovery': 'good',
  },
  'agreement': {
    'confirmed': true, 'weekly_sets': 24, 'priorities': [],
    'direct_floors': {}, 'fractional_floors': {}, 'direct_ceilings': {},
    'regional_floors': {}, 'age_band': '18-64', 'history': null,
    'familiar': ['db_press', 'row', 'curl'],
  },
  'template': [
    [['db_press', 'pushup'], ['row'], ['pulldown'], ['lateral'], ['curl'], ['pushdown']],
    [['goblet'], ['rdl'], ['leg_curl'], ['calf'], ['crunch']],
    [['db_press'], ['row'], ['pulldown'], ['lateral'], ['curl'], ['pushdown']],
    [['goblet'], ['rdl'], ['leg_curl'], ['calf'], ['crunch']],
  ],
  'direct_targets': {'chest': 3, 'biceps': 3, 'triceps': 2},
  'preferred': ['db_press', 'curl'],
  'balance_sessions': true,
  'session_fractional_caps': {},
  'node_limit': 200000,
})) as Json;

void main() {
  test('pattern snapshot covers every scientific ID', () {
    expect(exercisePatterns.length, 80);
    expect(exercisePatterns.keys.toSet(), scientificCatalog.keys.toSet());
    expect(exercisePatterns['db_press'], 'horizontal_push');
    expect(exercisePatterns['incline'], 'incline_push');
  });

  test('exact Python brute-force golden: 506 legal allocations', () {
    final x = fixture();
    final before = jsonEncode(x);
    final r = optimizer.optimize(x);
    expect(r.status, 'restricted_model_optimal_requires_review',
      reason: r.issues.join('; '));
    expect(r.searchExhausted, isTrue);
    // Python exhaustive enumeration over 2 exercise alternatives and
    // all weak compositions of two extra sets across 22 required slots.
    expect(r.objective, [0, 396, 74]);
    expect(r.audit!.volume!.totalSets, 24);
    expect(r.audit!.volume!.direct['chest'], 3);
    expect(r.audit!.volume!.direct['biceps'], 3);
    expect(r.audit!.volume!.direct['triceps'], 2);
    expect(r.audit!.minutes, unorderedEquals([31, 24, 30, 24]));
    expect(r.visitedNodes, lessThan(200000));
    expect(r.auditedLeaves, greaterThan(0));
    expect(jsonEncode(x), before);
    expect(const PrescriptionAudit().audit(r.candidate).inputSnapshot,
      r.audit!.inputSnapshot);
    final candidate = r.candidate!;
    candidate['plan'][0][0]['sets'] = 99;
    expect(r.candidate!['plan'][0][0]['sets'], lessThanOrEqualTo(4));
    expect(() => r.objective!.clear(), throwsUnsupportedError);
  });

  test('node limit before any leaf is not proof of infeasibility', () {
    final x = fixture()..['node_limit'] = 1;
    final r = optimizer.optimize(x);
    expect(r.status, 'no_solution_verified');
    expect(r.searchExhausted, isFalse);
    expect(r.visitedNodes, 1);
    expect(r.candidate, isNull);
  });

  test('bounded search returns audited incumbent without optimality claim', () {
    final x = fixture()..['node_limit'] = 23;
    final r = optimizer.optimize(x);
    expect(r.status, 'feasible_not_proven_optimal_requires_review');
    expect(r.searchExhausted, isFalse);
    expect(r.visitedNodes, 23);
    expect(r.audit!.volume!.totalSets, 24);
    expect(const PrescriptionAudit().audit(r.candidate).issues, isEmpty);
  });

  test('balance disabled makes spread irrelevant to objective', () {
    final x = fixture()..['balance_sessions'] = false;
    final r = optimizer.optimize(x);
    expect(r.status, 'restricted_model_optimal_requires_review');
    expect(r.objective, [0, 0, 74]);
  });

  test('per-session fractional caps are hard constraints', () {
    final x = fixture()..['session_fractional_caps'] = {'biceps': 2};
    final r = optimizer.optimize(x);
    expect(r.status, 'restricted_model_optimal_requires_review');
    for (final day in r.candidate!['plan'] as List) {
      var units = 0;
      for (final row in day as List) {
        final e = scientificCatalog[row['exercise']]!;
        final sets = row['sets'] as int;
        if (e.direct.contains('biceps')) units += 2 * sets;
        if (e.indirect.contains('biceps')) units += sets;
      }
      expect(units, lessThanOrEqualTo(4));
    }
  });

  final infeasible = <String, void Function(Json)>{
    'budget below slots': (x) { x['agreement']['weekly_sets'] = 21; },
    'all alternatives unavailable': (x) { x['profile']['excluded'] = ['rdl']; },
    'direct floor': (x) { x['agreement']['direct_floors'] = {'biceps': 30}; },
    'fractional floor': (x) { x['agreement']['fractional_floors'] = {'chest': 30}; },
    'direct ceiling': (x) { x['agreement']['direct_ceilings'] = {'biceps': 0}; },
    'session cap': (x) { x['session_fractional_caps'] = {'biceps': 0}; },
    'duration': (x) { x['profile']['minutes'] = 20; },
  };
  for (final e in infeasible.entries) {
    test('restricted model infeasible: ${e.key}', () {
      final x = fixture();
      e.value(x);
      final r = optimizer.optimize(x);
      expect(r.status, 'infeasible_restricted_template');
      expect(r.searchExhausted, isTrue);
      expect(r.candidate, isNull);
    });
  }

  final blocked = <String, void Function(Json)>{
    'unconfirmed': (x) { x['agreement']['confirmed'] = false; },
    'unknown recovery': (x) { x['profile']['recovery'] = 'unknown'; },
    'specialization without history': (x) {
      x['agreement']['priorities'] = ['biceps'];
    },
    'invalid targets': (x) { x['direct_targets'] = {'biceps': 3.5}; },
    'nonfinite cap': (x) { x['session_fractional_caps'] = {'biceps': double.nan}; },
    'unknown cap muscle': (x) { x['session_fractional_caps'] = {'fake': 2}; },
    'duplicate preference': (x) { x['preferred'] = ['curl', 'curl']; },
    'invalid limit': (x) { x['node_limit'] = 200001; },
    'mixed pattern alternatives': (x) { x['template'][0][0] = ['db_press', 'curl']; },
    'missing required pattern': (x) { x['template'][0].removeAt(0); },
    'duplicate pattern': (x) { x['template'][0].add(['pushup']); },
    'unknown exercise': (x) { x['template'][0][0] = ['invented']; },
    'extra field': (x) { x['solver'] = 'invented'; },
  };
  for (final e in blocked.entries) {
    test('blocked: ${e.key}', () {
      final x = fixture();
      e.value(x);
      final r = optimizer.optimize(x);
      expect(r.status, 'blocked', reason: r.issues.join('; '));
      expect(r.candidate, isNull);
      expect(r.visitedNodes, 0);
    });
  }

  test('agreement preflight never replaces the full audit', () {
    final x = fixture();
    const a = PrescriptionAudit();
    expect(a.checkInputs(x['profile'], x['agreement']), isEmpty);
    expect(a.audit({
      'profile': x['profile'], 'agreement': x['agreement'], 'plan': null,
    }).status, 'blocked');
    x['agreement']['confirmed'] = false;
    expect(a.checkInputs(x['profile'], x['agreement']), isNotEmpty);
  });
}
