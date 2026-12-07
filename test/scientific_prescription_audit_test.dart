import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gymapp/scientific_core/engine.dart';
import 'package:gymapp/scientific_core/prescription_audit.dart';
import 'package:gymapp/scientific_core/regional_exposure.dart';

typedef Json = Map<String, dynamic>;
const audit = PrescriptionAudit();

Json fixture() {
  final p = ScientificProfile(
    adult: true, healthClear: true, acutePain: false,
    experience: 'beginner', days: 4, minutes: 65,
    equipment: {'dumbbell', 'bench', 'cable', 'pulldown', 'seated_curl'},
    excluded: {}, recovery: 'good',
  );
  final plan = const ScientificCore().baseCandidate(p);
  return jsonDecode(jsonEncode({
    'profile': {
      'adult': true, 'health_clear': true, 'acute_pain': false,
      'experience': 'beginner', 'days': 4, 'minutes': 65,
      'equipment': p.equipment.toList(), 'excluded': [], 'recovery': 'good',
    },
    'agreement': {
      'confirmed': true, 'weekly_sets': 22, 'priorities': [],
      'direct_floors': {}, 'fractional_floors': {}, 'direct_ceilings': {},
      'regional_floors': {}, 'age_band': '18-64', 'history': null, 'familiar': [],
    },
    'plan': plan.map((day) => day.map((row) => row.toJson()).toList()).toList(),
  })) as Json;
}

const expectedFractional = <String, double>{
  'abs': 2, 'adductors': 1, 'back': 4, 'biceps': 4, 'calves': 2,
  'chest': 2, 'forearms': 0, 'front_delts': 1, 'glutes': 4,
  'hamstrings': 4, 'lateral_glutes': 0, 'quads': 2, 'rear_delts': 1,
  'side_delts': 2, 'traps': 0, 'triceps': 3,
};

Json specialization() {
  final x = fixture();
  x['profile']['experience'] = 'intermediate';
  x['agreement'].addAll({
    'priorities': ['biceps'],
    'direct_floors': {'biceps': 2, 'hamstrings': 2},
    'fractional_floors': {
      for (final e in expectedFractional.entries)
        if (!{'biceps', 'hamstrings'}.contains(e.key)) e.key: e.value,
    },
    'history': {
      'weekly_sets': 22, 'weeks': 4, 'stable': true, 'adherence_good': true,
      'fractional': {...expectedFractional, 'biceps': 3},
    },
    'regional_floors': {'biarticular_hamstrings': 2},
  });
  return x;
}

void main() {
  test('Python golden introductory audit, counts, timing and flags', () {
    final result = audit.audit(fixture());
    expect(result.status, 'constraints_pass_review_required');
    expect(result.volume!.totalSets, 22);
    expect(result.volume!.fractional(), expectedFractional);
    expect(result.minutes, [27, 24, 27, 24]);
    expect(result.reviewFlags, [
      'unknown_history_provisional_introduction',
      'confirm_unfamiliar_exercise_technique_and_load',
      'independent_professional_review_pending',
      'time_and_fractional_volume_are_estimates',
    ]);
    expect(result.regionalExposure, isEmpty);
  });

  test('Python golden specialization with regional exposure', () {
    final result = audit.audit(specialization());
    expect(result.status, 'constraints_pass_review_required');
    expect(result.volume!.fractional(), expectedFractional);
    expect(result.minutes, [27, 24, 27, 24]);
    expect(result.regionalExposure, {'biarticular_hamstrings': 2});
    expect(result.reviewFlags, [
      'confirm_unfamiliar_exercise_technique_and_load',
      'independent_professional_review_pending',
      'time_and_fractional_volume_are_estimates',
    ]);
  });

  test('regional rules are internally consistent', () {
    expect(regionalExposureRules.length, 8);
    expect(checkRegionalExposureRules, returnsNormally);
  });

  final mutations = <String, void Function(Json)>{
    'minor': (x) { x['profile']['adult'] = false; },
    'pain': (x) { x['profile']['acute_pain'] = true; },
    'missing screen': (x) { x['profile'].remove('acute_pain'); },
    'poor recovery': (x) { x['profile']['recovery'] = 'poor'; },
    'unknown recovery': (x) { x['profile']['recovery'] = 'unknown'; },
    'unconfirmed': (x) { x['agreement']['confirmed'] = false; },
    'budget mismatch': (x) { x['agreement']['weekly_sets'] = 23; },
    'budget boolean': (x) { x['agreement']['weekly_sets'] = true; },
    'direct floor': (x) { x['agreement']['direct_floors'] = {'chest': 100}; },
    'fractional floor': (x) { x['agreement']['fractional_floors'] = {'biceps': 100}; },
    'ceiling': (x) { x['agreement']['direct_ceilings'] = {'chest': 0}; },
    'contradictory limits': (x) {
      x['agreement']['direct_floors'] = {'chest': 2};
      x['agreement']['direct_ceilings'] = {'chest': 1};
    },
    'NaN': (x) { x['agreement']['fractional_floors'] = {'chest': double.nan}; },
    'unknown muscle': (x) { x['agreement']['direct_floors'] = {'invented': 1}; },
    'unverified load': (x) { x['plan'][0][0]['load'] = 80; },
    'fake reference': (x) { x['plan'][0][0]['evidence'].add('E999'); },
    'duplicate reference': (x) { x['plan'][0][0]['evidence'].add('E01'); },
    'missing evidence': (x) { x['plan'][0][0]['evidence'].remove('E01'); },
    'exclusion': (x) { x['profile']['excluded'] = ['db_press']; },
    'time budget': (x) { x['profile']['minutes'] = 20; },
    'duplicate exercise': (x) { x['plan'][0].add(x['plan'][0][0]); },
    'invalid technique': (x) { x['plan'][0][0]['technique'] = 'drop_set'; },
    'invalid reps': (x) { x['plan'][0][0]['reps'] = [12, 6]; },
    'unknown region': (x) { x['agreement']['regional_floors'] = {'lower_lat': 1}; },
    'missing maintenance': (x) {
      x['agreement']['priorities'] = ['chest'];
      x['agreement']['direct_floors'] = {'chest': 1};
    },
    'priority without history': (x) {
      x['agreement']['priorities'] = ['chest'];
      x['agreement']['direct_floors'] = {'chest': 1};
      x['agreement']['fractional_floors'] = {
        for (final e in expectedFractional.entries)
          if (e.key != 'chest') e.key: e.value,
      };
    },
  };
  for (final m in mutations.entries) {
    test('rejects ${m.key}', () {
      final x = fixture();
      m.value(x);
      final result = audit.audit(x);
      expect(result.status, 'blocked');
      expect(result.issues, isNotEmpty);
      expect(result.inputSnapshot, isNull);
      expect(result.volume, isNull);
    });
  }

  final historyMutations = <String, void Function(Json)>{
    'short history': (x) { x['agreement']['history']['weeks'] = 3; },
    'unstable history': (x) { x['agreement']['history']['stable'] = false; },
    'poor adherence': (x) { x['agreement']['history']['adherence_good'] = false; },
    'incomplete history': (x) { x['agreement']['history']['fractional'].remove('chest'); },
    'unequal budget': (x) { x['agreement']['history']['weekly_sets'] = 21; },
    'unrealistic maintenance': (x) { x['agreement']['fractional_floors']['chest'] = 3.0; },
    'priority unchanged': (x) { x['agreement']['history']['fractional']['biceps'] = 4; },
    'regional shortfall': (x) { x['agreement']['regional_floors']['biarticular_hamstrings'] = 3; },
  };
  for (final m in historyMutations.entries) {
    test('specialization rejects ${m.key}', () {
      final x = specialization();
      m.value(x);
      expect(audit.audit(x).status, 'blocked');
    });
  }

  test('age review flags and stable immutable snapshot', () {
    final x = fixture();
    x['agreement']['age_band'] = '65+';
    final first = audit.audit(x);
    expect(first.reviewFlags, contains('review_older_adult_function_tolerance_and_recovery'));
    expect(first.inputSnapshot, audit.audit(x).inputSnapshot);
    x['agreement']['age_band'] = 'not_disclosed';
    expect(audit.audit(x).reviewFlags, contains('age_specific_applicability_unknown'));
    expect(first.inputSnapshot, isNot(audit.audit(x).inputSnapshot));
    expect(() => first.reviewFlags.clear(), throwsUnsupportedError);
  });

  test('malformed boundary objects fail closed', () {
    for (final x in [null, [], {'plan': []}, {'profile': 1, 'agreement': {}, 'plan': []}]) {
      expect(audit.audit(x).status, 'blocked');
    }
  });
}
