import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gymapp/scientific_core/adaptive_progression.dart';
import 'package:gymapp/scientific_core/engine.dart';
import 'package:gymapp/scientific_core/prescription_audit.dart';

typedef Json = Map<String, dynamic>;
const progression = AdaptiveProgression();

/// Recreates the Python v0.13 quality/design fixtures. Log binding uses the
/// Dart versioned audit fingerprint rather than the Python digest.
Json fixture([String exercise = 'db_press']) {
  final p = ScientificProfile(
    adult: true, healthClear: true, acutePain: false,
    experience: 'beginner', days: 4, minutes: 65,
    equipment: {
      'dumbbell', 'bench', 'cable', 'pulldown', 'seated_curl',
      if (exercise == 'assisted_pullup') 'assisted_pullup',
    },
    excluded: {}, recovery: 'good',
  );
  const core = ScientificCore();
  final plan = core.baseCandidate(p)
      .map((day) => day.map((row) => row.toJson()).toList()).toList();
  final nonLoad = exercise != 'db_press';
  final pushup = exercise == 'pushup';
  final index = exercise == 'assisted_pullup' ? 2 : 0;
  plan[0][index] = {
    ...plan[0][index],
    'exercise': exercise,
    'evidence': core.expectedEvidence(exercise).toList()..sort(),
  };
  final rx = {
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
    'plan': plan,
  };
  final report = const PrescriptionAudit().audit(rx);
  if (report.inputSnapshot == null) throw StateError(report.issues.join('; '));
  return jsonDecode(jsonEncode({
    'prescription': rx, 'day': 1, 'exercise': exercise,
    'checkin': {
      'date': '2026-12-07', 'pain': false, 'recovery': 'good',
      'systemic_fatigue': 'normal', 'local_fatigue': 'normal', 'adherence_good': true,
    },
    'logs': [
      for (final date in ['2026-11-30', '2026-12-07'])
        {
          'date': date, 'audit_fingerprint': report.fingerprint, 'day': 1,
          'exercise': exercise, 'setup_id': 'same',
          'unit': pushup ? null : 'kg',
          'reps': [12], 'rir': [3], 'pain': false, 'comparable': true,
          'technique_consistent': true, 'rom_consistent': true,
          'method': 'straight',
          if (nonLoad) ...{
            'variant': pushup ? 'knee' : 'machine_counterweight',
            'assistance': pushup ? null : 20,
          } else 'load': 10,
        },
    ],
    if (nonLoad) ...{
      'available_assistance': pushup ? [] : [20, 19, 10],
      'next_variant_confirmed': true,
    } else 'available_loads': [10, 10.5, 12],
  })) as Json;
}

void main() {
  test('Python golden: double progression from 10 to 10.5 kg', () {
    final x = fixture();
    final before = jsonEncode(x);
    final r = progression.externalLoad(x);
    expect(r.status, 'consider_confirmed_increment', reason: r.issues.join('; '));
    expect(r.currentLoad, 10);
    expect(r.candidateLoad, 10.5);
    expect(r.unit, 'kg');
    expect(r.evidence.map((e) => e.id).toSet(),
        {'E14', 'E04', 'E51', 'E85', 'E86', 'E88'});
    expect(r.planChanged, isFalse);
    expect(jsonEncode(x), before);
  });

  test('Python golden: push-up variant trial', () {
    final x = fixture('pushup');
    final before = jsonEncode(x);
    final r = progression.nonLoad(x);
    expect(r.status, 'consider_variant_trial', reason: r.issues.join('; '));
    expect(r.candidateVariant, 'toe');
    expect(r.candidateLoad, isNull);
    expect(r.planChanged, isFalse);
    expect(jsonEncode(x), before);
  });

  test('Python golden: assisted pull-up from 20 to 19 kg counterweight', () {
    final x = fixture('assisted_pullup');
    final before = jsonEncode(x);
    final r = progression.nonLoad(x);
    expect(r.status, 'consider_assistance_trial', reason: r.issues.join('; '));
    expect(r.candidateAssistance, 19);
    expect(r.unit, 'kg');
    expect(r.planChanged, isFalse);
    expect(jsonEncode(x), before);
  });

  final decisions = <String, (void Function(Json), String)>{
    'no available increment': ((x) { x['available_loads'] = [10]; },
        'maintain_load_review_increment_availability'),
    'oversized increment': ((x) { x['available_loads'] = [10, 12]; },
        'maintain_load_review_increment_availability'),
    'current pain': ((x) { x['checkin']['pain'] = true; }, 'stop_and_review_pain'),
    'prior pain': ((x) { x['logs'][0]['pain'] = true; }, 'stop_and_review_pain'),
    'local fatigue': ((x) { x['checkin']['local_fatigue'] = 'high'; },
        'review_local_fatigue'),
    'systemic fatigue': ((x) { x['checkin']['systemic_fatigue'] = 'high'; },
        'review_global_recovery_or_adherence'),
    'unknown recovery': ((x) { x['checkin']['recovery'] = 'unknown'; },
        'review_global_recovery_or_adherence'),
    'adherence': ((x) { x['checkin']['adherence_good'] = false; },
        'review_global_recovery_or_adherence'),
    'RIR lower than target': ((x) { x['logs'][1]['rir'][0] = 0; },
        'review_effort_or_load'),
    'below rep floor': ((x) { x['logs'][1]['reps'][0] = 5; },
        'review_effort_or_load'),
    'rep decline': ((x) { x['logs'][1]['reps'][0] = 11; },
        'review_performance_decline'),
    'progress reps first': ((x) { x['logs'][0]['reps'][0] = 11; },
        'maintain_load_progress_reps_if_tolerated'),
  };
  for (final e in decisions.entries) {
    test('external: ${e.key}', () {
      final x = fixture();
      e.value.$1(x);
      final r = progression.externalLoad(x);
      expect(r.status, e.value.$2, reason: r.issues.join('; '));
      expect(r.candidateLoad, isNull);
      expect(r.planChanged, isFalse);
    });
  }

  final blocked = <String, void Function(Json)>{
    'invalid audit': (x) { x['prescription']['agreement']['confirmed'] = false; },
    'changed audited row': (x) { x['prescription']['plan'][0][0]['rir'] = 4; },
    'wrong snapshot': (x) { x['logs'][0]['audit_fingerprint'] = 'fake'; },
    'wrong session': (x) { x['logs'][1]['day'] = 3; },
    'different exercise': (x) { x['logs'][1]['exercise'] = 'curl'; },
    'duplicate date': (x) { x['logs'][1]['date'] = x['logs'][0]['date']; },
    'future date': (x) { x['logs'][1]['date'] = '2026-12-08'; },
    'reversed dates': (x) { x['logs'] = (x['logs'] as List).reversed.toList(); },
    'stale newest date': (x) { x['checkin']['date'] = '2027-01-01'; },
    'stale first date': (x) { x['logs'][0]['date'] = '2026-10-01'; },
    'invalid calendar date': (x) { x['logs'][0]['date'] = '2026-11-31'; },
    'different setup': (x) { x['logs'][0]['setup_id'] = 'different'; },
    'different unit': (x) { x['logs'][0]['unit'] = 'lb'; },
    'different load': (x) { x['logs'][0]['load'] = 9; },
    'ROM': (x) { x['logs'][0]['rom_consistent'] = false; },
    'technique': (x) { x['logs'][0]['technique_consistent'] = false; },
    'not comparable': (x) { x['logs'][0]['comparable'] = false; },
    'intensity technique': (x) { x['logs'][0]['method'] = 'drop'; },
    'missing RIR': (x) { x['logs'][0]['rir'] = []; },
    'invalid RIR': (x) { x['logs'][0]['rir'] = [11]; },
    'missing current load': (x) { x['available_loads'] = [12]; },
    'duplicate options': (x) { x['available_loads'] = [10, 10.0, 10.5]; },
    'nonfinite load': (x) { x['logs'][0]['load'] = double.nan; },
    'untrusted field': (x) { x['approved_by_ai'] = true; },
    'unknown check-in value': (x) { x['checkin']['local_fatigue'] = 'other'; },
  };
  for (final e in blocked.entries) {
    test('external blocks ${e.key}', () {
      final x = fixture();
      e.value(x);
      final r = progression.externalLoad(x);
      expect(r.status, 'blocked', reason: r.issues.join('; '));
      expect(r.issues, isNotEmpty);
      expect(r.candidateLoad, isNull);
      expect(r.planChanged, isFalse);
    });
  }

  test('push-up variant requires explicit confirmation', () {
    final x = fixture('pushup')..['next_variant_confirmed'] = false;
    expect(progression.nonLoad(x).status, 'review_variant_or_external_loading_manually');
  });

  test('non-load path blocks different variants and unsupported exercise', () {
    final x = fixture('pushup');
    x['logs'][0]['variant'] = 'toe';
    expect(progression.nonLoad(x).status, 'blocked');
    final y = fixture('pushup')..['exercise'] = 'db_press';
    expect(progression.nonLoad(y).status, 'blocked');
  });

  test('assistance cannot drop by more than policy allows', () {
    final x = fixture('assisted_pullup')..['available_assistance'] = [20, 10];
    expect(progression.nonLoad(x).status, 'review_assistance_options');
    x['available_assistance'] = [20, 19];
    x['next_variant_confirmed'] = false;
    expect(progression.nonLoad(x).status, 'review_assistance_options');
  });

  test('external load path refuses bodyweight and assisted modes', () {
    for (final id in ['pushup', 'assisted_pullup']) {
      final x = fixture(id)
        ..remove('available_assistance')
        ..remove('next_variant_confirmed')
        ..['available_loads'] = [10, 10.5];
      expect(progression.externalLoad(x).status, 'blocked');
    }
  });

  test('non-load path handles malformed, unsafe and incomparable data', () {
    final x = fixture('assisted_pullup');
    x['logs'][1]['unit'] = 'lb';
    expect(progression.nonLoad(x).status, 'blocked');
    x['logs'][1]['unit'] = 'kg';
    x['available_assistance'] = [20, double.infinity];
    expect(progression.nonLoad(x).status, 'blocked');
    x['checkin']['pain'] = true;
    expect(progression.nonLoad(x).status, 'stop_and_review_pain');
    expect(progression.externalLoad(null).status, 'blocked');
    expect(progression.nonLoad([]).status, 'blocked');
  });

  test('policy boundary: exactly 10 percent is allowed, above is not', () {
    final x = fixture()..['available_loads'] = [10, 11];
    expect(progression.externalLoad(x).candidateLoad, 11);
    x['available_loads'] = [10, 11.001];
    expect(progression.externalLoad(x).candidateLoad, isNull);
  });
}
