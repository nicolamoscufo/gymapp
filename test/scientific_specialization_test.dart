import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gymapp/scientific_core/catalog.dart';
import 'package:gymapp/scientific_core/engine.dart';
import 'package:gymapp/scientific_core/prescription_audit.dart';
import 'package:gymapp/scientific_core/weak_point_specialization.dart';

typedef Json = Map<String, dynamic>;
const specialization = WeakPointSpecialization();

const _direct = <String, int>{
  'abs': 7, 'adductors': 0, 'back': 7, 'biceps': 6, 'calves': 7,
  'chest': 7, 'forearms': 0, 'front_delts': 0, 'glutes': 8,
  'hamstrings': 7, 'lateral_glutes': 0, 'quads': 6, 'rear_delts': 0,
  'side_delts': 7, 'traps': 0, 'triceps': 6,
};
const _fractional = <String, double>{
  'abs': 7, 'adductors': 3, 'back': 7, 'biceps': 9.5, 'calves': 7,
  'chest': 7, 'forearms': 0, 'front_delts': 3.5, 'glutes': 8,
  'hamstrings': 7, 'lateral_glutes': 0, 'quads': 6, 'rear_delts': 2.5,
  'side_delts': 7, 'traps': 0, 'triceps': 9.5,
};

/// Python v0.13 examples/volume-trial-input.json, with maintenance.py
/// direct floors added and re-evaluated in Python for the stricter gate.
Json fixture() {
  const core = ScientificCore();
  const rows = <Map<String, int>>[
    {'db_press': 3, 'row': 3, 'pulldown': 1, 'cable_lateral': 4,
      'curl': 3, 'pushdown': 3},
    {'bodyweight_squat': 3, 'rdl': 1, 'leg_curl': 4,
      'bodyweight_calf': 3, 'cable_crunch': 3},
    {'db_press': 4, 'row': 2, 'pulldown': 1, 'lateral': 3,
      'curl': 3, 'pushdown': 3},
    {'goblet': 3, 'rdl': 1, 'single_leg_curl': 1, 'calf': 4, 'crunch': 4},
  ];
  Json row(String id, int sets) {
    final compound = scientificCatalog[id]!.compound;
    return {
      'exercise': id, 'sets': sets, 'reps': compound ? [6, 12] : [10, 20],
      'rir': 2, 'rest': compound ? 180 : 120, 'technique': 'straight',
      'evidence': core.expectedEvidence(id).toList(),
    };
  }
  final directFloors = <String, int>{
    for (final e in _direct.entries)
      if (e.key != 'biceps') e.key: e.value > 0 ? e.value - 1 : 0,
  };
  final fractionalFloors = <String, double>{
    for (final e in _fractional.entries)
      if (e.key != 'biceps') e.key: e.value >= 1 ? e.value - 1 : 0,
  };
  final history = {
    'weekly_sets': 60, 'weeks': 8, 'stable': true, 'adherence_good': true,
    'fractional': _fractional,
  };
  final oldAgreement = {
    'confirmed': true, 'weekly_sets': 60, 'priorities': [],
    'direct_floors': {}, 'fractional_floors': {}, 'direct_ceilings': {},
    'regional_floors': {}, 'age_band': '18-64', 'history': history,
    'familiar': [],
  };
  // Decode to get mutable dynamic maps, as at the real boundary.
  return jsonDecode(jsonEncode({
    'baseline': {
      'profile': {
        'adult': true, 'health_clear': true, 'acute_pain': false,
        'experience': 'advanced', 'days': 4, 'minutes': 90,
        'equipment': ['dumbbell', 'bench', 'cable', 'pulldown', 'seated_curl'],
        'excluded': [], 'recovery': 'good',
      },
      'agreement': oldAgreement,
      'plan': [
        for (final d in rows) [for (final e in d.entries) row(e.key, e.value)],
      ],
    },
    'agreement': {
      ...oldAgreement,
      'priorities': ['biceps'],
      'direct_floors': {...directFloors, 'biceps': 7},
      'fractional_floors': fractionalFloors,
    },
    'target': 'biceps', 'confirmed': true, 'review_in_weeks': 2,
    'eligibility_reviewed': true,
    'direct_maintenance_floors': directFloors,
    'fractional_maintenance_floors': fractionalFloors,
  })) as Json;
}

void main() {
  test('Python golden: baseline and one-set transfer, full search', () {
    final x = fixture();
    final old = const PrescriptionAudit().audit(x['baseline']);
    expect(old.volume!.direct, _direct);
    expect(old.volume!.fractional(), _fractional);
    expect(old.minutes, [65, 55, 62, 53]);
    final before = jsonEncode(x);
    final r = specialization.propose(x);
    expect(r.status, 'trial_proposal_requires_review', reason: r.issues.join('; '));
    expect(r.examined, 26);
    expect(r.feasible, 24);
    expect(r.donor, 'cable_lateral');
    expect(r.recipient, 'curl');
    expect(r.donorDay, 1);
    expect(r.recipientDay, 1);
    expect(r.audit!.volume!.totalSets, 60);
    expect(r.audit!.minutes, [65, 55, 62, 53]);
    expect(r.directDelta['biceps'], 1);
    expect(r.fractionalDelta, {
      for (final m in scientificMuscles)
        m: m == 'biceps' ? 1.0 : m == 'side_delts' ? -1.0 : 0.0,
    });
    expect(r.reviewInWeeks, 2);
    expect(r.evidence.map((e) => e.id), ['E15', 'E56']);
    expect(r.planChanged, isFalse);
    expect(jsonEncode(x), before);
    expect(const PrescriptionAudit().audit(r.candidate).inputSnapshot,
        r.audit!.inputSnapshot);
    final candidate = r.candidate!;
    candidate['plan'][0][0]['sets'] = 99;
    expect(r.candidate!['plan'][0][0]['sets'], 3);
    expect(() => r.fractionalDelta.clear(), throwsUnsupportedError);
  });

  test('no donor allowed by maintenance floors: no feasible transfer', () {
    final x = fixture();
    final directFloors = {
      for (final e in _direct.entries)
        if (e.key != 'biceps') e.key: e.value,
    };
    final fractionalFloors = {
      for (final e in _fractional.entries)
        if (e.key != 'biceps') e.key: e.value,
    };
    x['direct_maintenance_floors'] = directFloors;
    x['fractional_maintenance_floors'] = fractionalFloors;
    x['agreement']['direct_floors'] = {...directFloors, 'biceps': 7};
    x['agreement']['fractional_floors'] = fractionalFloors;
    final r = specialization.propose(x);
    expect(r.status, 'no_feasible_one_set_trial');
    expect(r.examined, 26);
    expect(r.feasible, 0);
    expect(r.candidate, isNull);
    expect(r.planChanged, isFalse);
  });

  test('regional exposure preserved even when only leg curl could donate', () {
    final x = fixture();
    final df = <String, int>{
      for (final e in _direct.entries)
        if (e.key != 'biceps') e.key: e.value - (e.key == 'hamstrings' ? 1 : 0),
    };
    final ff = <String, double>{
      for (final e in _fractional.entries)
        if (e.key != 'biceps') e.key: e.value - (e.key == 'hamstrings' ? 1 : 0),
    };
    x['direct_maintenance_floors'] = df;
    x['fractional_maintenance_floors'] = ff;
    x['agreement']['direct_floors'] = {...df, 'biceps': 7};
    x['agreement']['fractional_floors'] = ff;
    final r = specialization.propose(x);
    expect(r.status, 'no_feasible_one_set_trial');
    expect(r.feasible, 0);
  });

  final mutations = <String, void Function(Json)>{
    'consent': (x) { x['confirmed'] = false; },
    'eligibility': (x) { x['eligibility_reviewed'] = false; },
    'interval': (x) { x['review_in_weeks'] = 5; },
    'unknown target': (x) { x['target'] = 'made_up'; },
    'baseline altered': (x) { x['baseline']['plan'][0][0]['sets'] = 5; },
    'baseline pain': (x) { x['baseline']['profile']['acute_pain'] = true; },
    'different budget': (x) { x['agreement']['weekly_sets'] = 61; },
    'different priority': (x) { x['agreement']['priorities'] = ['chest']; },
    'short history': (x) { x['agreement']['history']['weeks'] = 3; },
    'unstable': (x) { x['agreement']['history']['stable'] = false; },
    'history mismatch': (x) { x['agreement']['history']['fractional']['chest'] = 6; },
    'missing direct floor': (x) { x['direct_maintenance_floors'].remove('chest'); },
    'invalid fractional floor': (x) { x['fractional_maintenance_floors']['chest'] = 5.25; },
    'floor exceeds baseline': (x) { x['direct_maintenance_floors']['chest'] = 8; },
    'old ceiling relaxed': (x) {
      x['baseline']['agreement']['direct_ceilings'] = {'chest': 7};
      x['agreement']['direct_ceilings'] = {'chest': 8};
    },
    'old floor relaxed': (x) {
      x['baseline']['agreement']['fractional_floors'] = {'side_delts': 7};
    },
    'new familiarity': (x) { x['agreement']['familiar'] = ['curl']; },
    'changed age': (x) { x['agreement']['age_band'] = '65+'; },
    'contradictory new agreement': (x) { x['agreement']['direct_ceilings'] = {'biceps': 6}; },
  };
  for (final e in mutations.entries) {
    test('rejects ${e.key}', () {
      final x = fixture();
      e.value(x);
      final r = specialization.propose(x);
      expect(r.status, 'blocked', reason: r.issues.join('; '));
      expect(r.candidate, isNull);
      expect(r.planChanged, isFalse);
    });
  }

  test('invalid boundary objects fail closed', () {
    for (final x in [null, [], {'baseline': 2}]) {
      expect(specialization.propose(x).status, 'blocked');
    }
  });
}
