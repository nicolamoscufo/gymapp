import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gymapp/scientific_core/advanced_intensity.dart';
import 'package:gymapp/scientific_core/catalog.dart';
import 'package:gymapp/scientific_core/engine.dart';
import 'package:gymapp/scientific_core/prescription_audit.dart';

import 'scientific_prescription_audit_test.dart' as beginner_fixture;
import 'scientific_recovery_mesocycle_test.dart' as recovery_fixture;

typedef Json = Map<String, dynamic>;
const intensity = AdvancedIntensityEngine();
const core = ScientificCore();

/// Python v0.13 examples/quality-{drop,rest_pause,superset}-input.json.
/// Legacy profile fields are excluded because Dart's audit is strict.
Json intensityFixture([String method = 'drop']) {
  const upper = <String, int>{
    'db_press': 3, 'db_incline': 2, 'row': 3, 'pulldown': 3,
    'lateral': 3, 'curl': 2, 'pushdown': 2,
  };
  const lower = <String, int>{
    'goblet': 3, 'rdl': 3, 'leg_curl': 2, 'calf': 3, 'crunch': 2,
  };
  Json row(String id, int sets) {
    final compound = scientificCatalog[id]!.compound;
    return {
      'exercise': id, 'sets': sets,
      'reps': compound ? [6, 12] : [10, 20], 'rir': 2,
      'rest': compound ? 180 : 120,
      'technique': 'straight',
      'evidence': core.expectedEvidence(id).toList()..sort(),
    };
  }
  return jsonDecode(jsonEncode({
    'prescription': {
      'profile': {
        'adult': true, 'health_clear': true, 'acute_pain': false,
        'experience': 'advanced', 'days': 4, 'minutes': 80,
        'equipment': ['dumbbell', 'bench', 'cable', 'pulldown',
          'seated_curl', 'incline_bench'],
        'excluded': [], 'recovery': 'good',
      },
      'agreement': {
        'confirmed': true, 'weekly_sets': 62, 'priorities': [],
        'direct_floors': {}, 'fractional_floors': {}, 'direct_ceilings': {},
        'regional_floors': {}, 'age_band': '18-64',
        'history': {
          'weekly_sets': 62, 'weeks': 8, 'stable': true, 'adherence_good': true,
          'fractional': {
            'abs': 4.0, 'adductors': 3.0, 'back': 12.0, 'biceps': 10.0,
            'calves': 6.0, 'chest': 10.0, 'forearms': 0.0, 'front_delts': 5.0,
            'glutes': 12.0, 'hamstrings': 10.0, 'lateral_glutes': 0.0,
            'quads': 6.0, 'rear_delts': 3.0, 'side_delts': 6.0,
            'traps': 0.0, 'triceps': 9.0,
          },
        },
        'familiar': [],
      },
      'plan': [
        for (final d in [upper, lower, upper, lower])
          [for (final e in d.entries) row(e.key, e.value)],
      ],
    },
    'day': 1, 'method': method,
    'exercises': method == 'superset' ? ['curl', 'pushdown'] : ['pushdown'],
    'consent': true,
    'purpose': method == 'superset' ? 'time_efficiency' : 'optional_variety',
    'checkin': {
      'date': '2026-12-07', 'pain': false, 'recovery': 'good',
      'systemic_fatigue': 'normal', 'local_fatigue': 'normal',
      'adherence_good': true,
    },
  })) as Json;
}

IntensityReview propose(Object? payload, {
  String asOf = '2026-12-07', Object? daily,
  bool setup = true, bool clear = true,
}) => intensity.propose(payload, asOf: asOf,
    recoveryLogs: daily ?? recovery_fixture.daily(),
    setupConfirmed: setup, noActiveOverlay: clear);

void main() {
  test('Python eligibility snapshot contains six supported isolation exercises', () {
    expect(extendedSetEligible, {
      'fly', 'cable_lateral', 'pushdown', 'leg_ext', 'leg_curl', 'prone_curl',
    });
    for (final id in extendedSetEligible) {
      expect(scientificCatalog[id]!.compound, isFalse);
    }
  });

  for (final method in ['drop', 'rest_pause', 'superset']) {
    test('Python golden: $method overlay and unchanged baseline', () {
      final x = intensityFixture(method);
      final before = jsonEncode(x);
      final audited = const PrescriptionAudit().audit(x['prescription']);
      expect(audited.status, 'constraints_pass_review_required',
          reason: audited.issues.join('; '));
      expect(audited.minutes.first, 70);
      expect(audited.volume!.totalSets, 62);
      final r = propose(x);
      expect(r.status, 'overlay_proposal_review_required',
          reason: r.issues.join('; '));
      expect(r.method, method);
      expect(r.exercises, x['exercises']);
      expect(r.day, 1);
      expect(r.minutesBefore, 70);
      expect(r.minutesAfterEstimate, method == 'superset' ? 69 : 72);
      expect(r.baselineWeeklySets, 62);
      expect(r.additionalEffortNotQuantified, method != 'superset');
      expect(r.planChanged, isFalse);
      expect(r.auditSnapshot, audited.inputSnapshot);
      expect(jsonEncode(x), before);
      expect(() => r.protocol.clear(), throwsUnsupportedError);
      expect(() => r.exercises.clear(), throwsUnsupportedError);
      if (method == 'superset') {
        expect(r.protocol['rounds'], 2);
        expect(r.protocol['transition_seconds'], 30);
        expect(r.protocol['between_rounds_seconds'], 120);
        expect(r.protocol['rir'], {'curl': 2, 'pushdown': 2});
        expect(() => (r.protocol['rir'] as Map).clear(), throwsUnsupportedError);
        expect(r.estimatedSavedSeconds, 60);
        expect(r.evidence.map((e) => e.id), ['E11']);
        expect(r.contextEvidence.map((e) => e.id), ['E10', 'E80', 'E92']);
      } else {
        expect(r.protocol['last_set_only'], isTrue);
        expect(r.protocol['extensions'], 1);
        expect(r.protocol['stop_rir'], 1);
        expect(r.protocol['max_extra_reps'], method == 'drop' ? 8 : 5);
        expect(r.estimatedSavedSeconds, isNull);
        if (method == 'drop') {
          expect(r.protocol['load_reduction_percent'], 20);
          expect(r.protocol['transition_seconds'], 20);
          expect(r.evidence.map((e) => e.id), ['E09', 'E12']);
          expect(r.contextEvidence.map((e) => e.id), ['E10', 'E80', 'E87']);
        } else {
          expect(r.protocol['pause_seconds'], 20);
          expect(r.protocol['load_change_percent'], 0);
          expect(r.evidence.map((e) => e.id), ['E09']);
        }
      }
    });
  }

  test('intermediate can propose superset, not extension', () {
    final x = intensityFixture('superset');
    x['prescription']['profile']['experience'] = 'intermediate';
    expect(propose(x).status, 'overlay_proposal_review_required');
    final y = intensityFixture();
    y['prescription']['profile']['experience'] = 'intermediate';
    expect(propose(y).status, 'blocked');
  });

  test('beginner with otherwise audited baseline cannot add intensity overlay', () {
    final x = intensityFixture()..['prescription'] = beginner_fixture.fixture();
    expect(const PrescriptionAudit().audit(x['prescription']).issues, isEmpty);
    expect(propose(x).status, 'blocked');
  });

  test('unconfirmed setup and active overlay both block', () {
    expect(propose(intensityFixture(), setup: false).status, 'blocked');
    expect(propose(intensityFixture(), clear: false).status, 'blocked');
  });

  test('daily pain and poor sleep override favorable current check-in', () {
    final pain = recovery_fixture.daily();
    pain.last['pain'] = true;
    expect(propose(intensityFixture(), daily: pain).status, 'stop_and_seek_assessment');
    expect(propose(intensityFixture(), daily: recovery_fixture.daily(poorSleep: true)).status,
        'recovery_review_required');
    expect(propose(intensityFixture(), daily: []).status, 'recovery_review_required');
  });

  test('current date and daily records must agree', () {
    expect(propose(intensityFixture(), asOf: '2026-12-08').status, 'blocked');
    final x = intensityFixture();
    x['checkin']['date'] = '2026-12-08';
    expect(propose(x, asOf: '2026-12-08').status, 'recovery_review_required');
  });

  final reviewCases = <String, (void Function(Json), String)>{
    'pain': ((x) { x['checkin']['pain'] = true; }, 'stop_and_review_pain'),
    'poor recovery': ((x) { x['checkin']['recovery'] = 'poor'; },
        'review_global_recovery_or_adherence'),
    'unknown recovery': ((x) { x['checkin']['recovery'] = 'unknown'; },
        'review_global_recovery_or_adherence'),
    'systemic fatigue': ((x) { x['checkin']['systemic_fatigue'] = 'high'; },
        'review_global_recovery_or_adherence'),
    'adherence': ((x) { x['checkin']['adherence_good'] = false; },
        'review_global_recovery_or_adherence'),
    'local fatigue': ((x) { x['checkin']['local_fatigue'] = 'high'; },
        'review_local_fatigue'),
  };
  for (final e in reviewCases.entries) {
    test('review gate: ${e.key}', () {
      final x = intensityFixture();
      e.value.$1(x);
      final r = propose(x);
      expect(r.status, e.value.$2);
      expect(r.protocol, isEmpty);
      expect(r.auditSnapshot, isNull);
      expect(r.planChanged, isFalse);
    });
  }

  final blocked = <String, void Function(Json)>{
    'invalid baseline': (x) { x['prescription']['agreement']['confirmed'] = false; },
    'pain missing': (x) { x['checkin'].remove('pain'); },
    'pain not boolean': (x) { x['checkin']['pain'] = 1; },
    'invalid fatigue': (x) { x['checkin']['local_fatigue'] = 'other'; },
    'consent': (x) { x['consent'] = false; },
    'false time claim': (x) { x['purpose'] = 'time_efficiency'; },
    'unknown method': (x) { x['method'] = 'forced_reps'; },
    'unknown purpose': (x) { x['purpose'] = 'maximize_growth'; },
    'unknown exercise': (x) { x['exercises'] = ['fake']; },
    'wrong day': (x) { x['day'] = 2; },
    'invalid day': (x) { x['day'] = 0; },
    'noninteger day': (x) { x['day'] = 1.0; },
    'compound': (x) { x['exercises'] = ['db_press']; },
    'not allowlisted': (x) { x['exercises'] = ['curl']; },
    'multiple extensions': (x) { x['exercises'] = ['curl', 'pushdown']; },
    'easy RIR': (x) { x['prescription']['plan'][0].last['rir'] = 3; },
    'duration': (x) { x['prescription']['profile']['minutes'] = 70; },
    'injected protocol': (x) { x['protocol'] = {'extensions': 10}; },
    'stacked baseline technique': (x) {
      x['prescription']['plan'][0].last['technique'] = 'drop';
    },
  };
  for (final e in blocked.entries) {
    test('extension blocked: ${e.key}', () {
      final x = intensityFixture();
      e.value(x);
      final r = propose(x);
      expect(r.status, 'blocked', reason: r.issues.join('; '));
      expect(r.protocol, isEmpty);
      expect(r.minutesAfterEstimate, isNull);
      expect(r.planChanged, isFalse);
    });
  }

  final pairs = <String, List<String>>{
    'nonadjacent': ['lateral', 'pushdown'],
    'reversed': ['pushdown', 'curl'],
    'unequal sets': ['lateral', 'curl'],
    'compound pair': ['db_press', 'db_incline'],
    'duplicate': ['curl', 'curl'],
    'absent row': ['curl', 'leg_curl'],
    'one exercise': ['curl'],
  };
  for (final e in pairs.entries) {
    test('superset blocked: ${e.key}', () {
      final x = intensityFixture('superset')..['exercises'] = e.value;
      expect(propose(x).status, 'blocked');
    });
  }

  test('equal adjacent isolations with overlapping muscles are blocked', () {
    final x = intensityFixture('superset');
    final row = x['prescription']['plan'][0].last as Map;
    row['exercise'] = 'hammer';
    row['evidence'] = core.expectedEvidence('hammer').toList();
    x['exercises'] = ['curl', 'hammer'];
    expect(const PrescriptionAudit().audit(x['prescription']).issues, isEmpty);
    final r = propose(x);
    expect(r.status, 'blocked');
    expect(r.issues.single, contains('noncompeting'));
  });

  test('fractional-minute saving is exposed without rounding up', () {
    final x = intensityFixture('superset');
    final day = x['prescription']['plan'][0] as List;
    day[5]['rest'] = 90;
    day[6]['rest'] = 90;
    final r = propose(x);
    expect(r.status, 'overlay_proposal_review_required');
    expect(r.estimatedSavedSeconds, 30);
    expect(r.minutesAfterEstimate, r.minutesBefore);
  });

  test('malformed boundary objects fail closed', () {
    for (final x in [null, [], {'method': 'drop'}]) {
      expect(propose(x).status, 'blocked');
    }
  });
}
