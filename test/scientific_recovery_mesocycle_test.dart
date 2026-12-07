import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gymapp/scientific_core/engine.dart';
import 'package:gymapp/scientific_core/longitudinal_volume_trial.dart';
import 'package:gymapp/scientific_core/mesocycle_intelligence.dart';
import 'package:gymapp/scientific_core/prescription_audit.dart';
import 'package:gymapp/scientific_core/recovery_intelligence.dart';

import 'scientific_prescription_audit_test.dart' as audit_fixture;
import 'scientific_specialization_test.dart' as specialization_fixture;

typedef Json = Map<String, dynamic>;
const recovery = RecoveryIntelligence();
const mesocycle = MesocycleIntelligence();
const trial = LongitudinalVolumeTrial();

ScientificProfile profile({String recoveryStatus = 'good', bool pain = false}) =>
    ScientificProfile(
      adult: true, healthClear: true, acutePain: pain, experience: 'intermediate',
      days: 4, minutes: 80, equipment: {'dumbbell', 'bench'},
      excluded: {}, recovery: recoveryStatus,
    );

List<Json> daily({bool poorSleep = false}) => [
  for (var i = 1; i <= 7; i++)
    {
      'date': '2026-12-0$i', 'pain': false, 'concerning_symptoms': false,
      'sleep_quality': poorSleep && i >= 6 ? 2 : 4,
      'readiness': 4, 'stress': 2, 'soreness': 2,
    },
];

RecoveryReview dailyReview(Object? logs, {String status = 'good',
    bool pain = false, String asOf = '2026-12-07'}) =>
    recovery.review(profile(recoveryStatus: status, pain: pain), logs, asOf: asOf);

Json block({Json? baseline, bool plateau = true, int now = 4, int weeks = 6}) {
  final rx = baseline ?? audit_fixture.fixture();
  final checked = const PrescriptionAudit().audit(rx);
  if (checked.volume == null) throw StateError(checked.issues.join('; '));
  final exposed = checked.volume!.fractional().entries.where((e) => e.value > 0);
  return jsonDecode(jsonEncode({
    'prescription': rx, 'weeks': weeks, 'current_week': now,
    'logs': {
      for (final m in exposed)
        m.key: [
          for (var i = 1; i <= now; i++)
            {
              'week': i, 'audit_fingerprint': checked.fingerprint,
              'target': m.key, 'comparable': true, 'pain': false,
              'recovery': 'good', 'fatigue': 'normal', 'adherence': 0.95,
              'performance_index': plateau && m.key == 'biceps' ? 100 : 100 + i * 3,
            },
        ],
    },
  })) as Json;
}

Json trialFixture() {
  final request = specialization_fixture.fixture();
  final rx = request.remove('baseline') as Json;
  request.remove('eligibility_reviewed');
  return {
    'mesocycle': block(baseline: rx),
    'recovery_logs': daily(), 'as_of': '2026-12-07', 'request': request,
  };
}

void main() {
  test('Python recovery golden: two recent low sleep ratings', () {
    final x = daily(poorSleep: true);
    final before = jsonEncode(x);
    final r = dailyReview(x);
    expect(r.decision, 'review_recovery');
    expect(r.recentFlags, {'sleep_quality': 2, 'readiness': 0, 'stress': 0, 'soreness': 0});
    expect(r.weeklyMedians, {'sleep_quality': 4, 'readiness': 4, 'stress': 2, 'soreness': 2});
    expect(r.evidence.map((e) => e.id), ['E68', 'E69']);
    expect(r.planChanged, isFalse);
    expect(jsonEncode(x), before);
    expect(() => r.recentFlags.clear(), throwsUnsupportedError);
  });

  test('normal seven-day history is not clearance', () {
    final r = dailyReview(daily());
    expect(r.decision, 'no_persistent_flag_detected');
    expect(r.recentFlags.values.every((n) => n == 0), isTrue);
    expect(r.reason, contains('not clearance'));
  });

  test('one low rating does not trigger a persistent flag', () {
    final x = daily();
    x.last['sleep_quality'] = 1;
    expect(dailyReview(x).decision, 'no_persistent_flag_detected');
  });

  for (final field in ['readiness', 'stress', 'soreness']) {
    test('repeated unfavorable $field', () {
      final x = daily();
      for (final row in x.skip(5)) {
        row[field] = field == 'readiness' ? 2 : 4;
      }
      final r = dailyReview(x);
      expect(r.decision, 'review_recovery');
      expect(r.recentFlags[field], 2);
    });
  }

  test('pain or concerning symptoms precede incomplete history', () {
    for (final field in ['pain', 'concerning_symptoms']) {
      final x = daily().take(1).toList();
      x.first[field] = true;
      expect(dailyReview(x).decision, 'stop_and_seek_assessment');
    }
    expect(dailyReview([], pain: true).decision, 'stop_and_seek_assessment');
  });

  test('poor and unknown baseline recovery block progression', () {
    expect(dailyReview([], status: 'poor').decision, 'review_recovery');
    expect(dailyReview(daily(), status: 'unknown').decision, 'review_recovery');
  });

  final dailyMutations = <String, (void Function(List<Json>), String)>{
    'short history': ((x) { x.removeLast(); }, 'collect_history'),
    'missing screen': ((x) { x.last.remove('pain'); }, 'collect_screening'),
    'unknown symptom': ((x) { x.last['concerning_symptoms'] = null; }, 'collect_screening'),
    'duplicate date': ((x) { x.last['date'] = '2026-12-06'; }, 'collect_history'),
    'gap': ((x) { x[2]['date'] = '2026-12-04'; }, 'collect_history'),
    'invalid date': ((x) { x[2]['date'] = '2026-11-31'; }, 'collect_history'),
    'invalid rating': ((x) { x.last['stress'] = 6; }, 'collect_history'),
    'fractional rating': ((x) { x.last['stress'] = 2.5; }, 'collect_history'),
    'nonfinite rating': ((x) { x.last['stress'] = double.nan; }, 'collect_history'),
    'extra field': ((x) { x.last['approved'] = true; }, 'collect_history'),
  };
  for (final e in dailyMutations.entries) {
    test('recovery rejects ${e.key}', () {
      final x = daily();
      e.value.$1(x);
      expect(dailyReview(x).decision, e.value.$2);
    });
  }

  test('stale, future or noncanonical as_of does not clear recovery', () {
    for (final date in ['2026-12-08', '2026-12-06', '2026-12-7']) {
      expect(dailyReview(daily(), asOf: date).decision, 'collect_history');
    }
  });

  test('malformed daily history is blocked', () {
    for (final x in [null, {}, [1], List.generate(91, (_) => <String, dynamic>{})]) {
      expect(dailyReview(x).decision, 'blocked');
    }
  });

  test('Python mesocycle golden: complete improving history', () {
    final x = block(plateau: false);
    final before = jsonEncode(x);
    final r = mesocycle.review(x);
    expect(r.status, 'maintain_and_monitor', reason: r.reason);
    expect(r.decisions.length, 13);
    expect(r.decisions['chest']!.changePercent, closeTo(5.741626794258, 1e-8));
    expect(r.checkpointWeeks, [1, 2, 3, 4, 5, 6]);
    expect(r.endOfBlock, isFalse);
    expect(r.eligibleTargets, isEmpty);
    expect(r.planChanged, isFalse);
    expect(jsonEncode(x), before);
  });

  test('Python plateau golden: one eligible target, not an automatic increase', () {
    final r = mesocycle.review(block());
    expect(r.status, 'discuss_one_bounded_change_no_automatic_increase', reason: r.reason);
    expect(r.eligibleTargets, ['biceps']);
    expect(r.decisions['biceps']!.changePercent, 0);
    expect(r.decisions['biceps']!.evidence.map((e) => e.id),
        ['E03', 'E28', 'E29', 'E51', 'E52', 'E54']);
    expect(() => r.eligibleTargets.clear(), throwsUnsupportedError);
    expect(() => r.decisions.clear(), throwsUnsupportedError);
  });

  test('last week has end-of-block marker', () {
    final r = mesocycle.review(block(now: 6));
    expect(r.endOfBlock, isTrue);
    expect(r.week, 6);
  });

  test('Python decline golden overrides another muscle plateau', () {
    final x = block();
    for (final row in x['logs']['chest'] as List) {
      row['performance_index'] = 110 - row['week'] * 5;
    }
    final r = mesocycle.review(x);
    expect(r.status, 'review_before_any_change');
    expect(r.decisions['chest']!.decision, 'review_decline');
    expect(r.eligibleTargets, isEmpty);
  });

  final weeklyMutations = <String, (void Function(Json), String)>{
    'pain anywhere': ((x) { x['logs']['chest'][3]['pain'] = true; }, 'stop_and_review'),
    'missing pain screen': ((x) { x['logs']['chest'][3].remove('pain'); }, 'review_before_any_change'),
    'recent poor recovery': ((x) { x['logs']['chest'][3]['recovery'] = 'poor'; }, 'review_before_any_change'),
    'high fatigue': ((x) { x['logs']['chest'][2]['fatigue'] = 'high'; }, 'review_before_any_change'),
    'poor adherence': ((x) { x['logs']['chest'][0]['adherence'] = 0.84; }, 'review_before_any_change'),
    'missing target': ((x) { x['logs'].remove('chest'); }, 'collect_complete_history'),
    'missing weeks': ((x) { x['logs']['chest'].removeAt(0); }, 'collect_complete_history'),
    'duplicate week': ((x) { x['logs']['chest'][2]['week'] = 2; }, 'collect_complete_history'),
    'wrong snapshot': ((x) { x['logs']['chest'][3]['audit_fingerprint'] = 'wrong'; }, 'collect_complete_history'),
    'wrong target': ((x) { x['logs']['chest'][3]['target'] = 'back'; }, 'collect_complete_history'),
    'incomparable': ((x) { x['logs']['chest'][3]['comparable'] = false; }, 'collect_complete_history'),
    'NaN performance': ((x) { x['logs']['chest'][3]['performance_index'] = double.nan; }, 'collect_complete_history'),
    'zero performance': ((x) { x['logs']['chest'][3]['performance_index'] = 0; }, 'collect_complete_history'),
    'invalid adherence': ((x) { x['logs']['chest'][3]['adherence'] = 1.1; }, 'collect_complete_history'),
    'stale history': ((x) { x['current_week'] = 5; }, 'blocked'),
    'future observation': ((x) { x['logs']['chest'][3]['week'] = 5; }, 'blocked'),
    'invalid block': ((x) { x['weeks'] = 9; }, 'blocked'),
    'unexposed target': ((x) { x['logs']['forearms'] = []; }, 'blocked'),
    'unconfirmed prescription': ((x) { x['prescription']['agreement']['confirmed'] = false; }, 'blocked'),
  };
  for (final e in weeklyMutations.entries) {
    test('mesocycle: ${e.key}', () {
      final x = block();
      e.value.$1(x);
      final r = mesocycle.review(x);
      expect(r.status, e.value.$2, reason: r.reason);
      expect(r.eligibleTargets, isEmpty);
      expect(r.planChanged, isFalse);
    });
  }

  test('malformed weekly payload fails closed', () {
    for (final x in [null, [], {'logs': {}}, {...block(), 'extra': true}]) {
      expect(mesocycle.review(x).status, 'blocked');
    }
  });

  test('longitudinal trial: recomputed review allows one audited proposal', () {
    final x = trialFixture();
    final before = jsonEncode(x);
    final r = trial.propose(x);
    expect(r.status, 'trial_proposal_requires_review', reason: r.reason);
    expect(r.proposal!.audit!.volume!.totalSets, 60);
    expect(r.proposal!.directDelta['biceps'], 1);
    expect(r.proposal!.donor, 'cable_lateral');
    expect(r.planChanged, isFalse);
    expect(jsonEncode(x), before);
  });

  final trialMutations = <String, void Function(Json)>{
    'no consent': (x) { x['request']['confirmed'] = false; },
    'fake eligibility': (x) { x['request']['eligibility_reviewed'] = true; },
    'injected alternative baseline': (x) { x['request']['baseline'] = {}; },
    'not plateau target': (x) { x['request']['target'] = 'chest'; },
    'missing muscle': (x) { x['mesocycle']['logs'].remove('chest'); },
    'weekly pain': (x) { x['mesocycle']['logs']['chest'][3]['pain'] = true; },
    'daily pain': (x) { x['recovery_logs'][6]['pain'] = true; },
    'daily fatigue': (x) { x['recovery_logs'] = daily(poorSleep: true); },
    'stale daily data': (x) { x['as_of'] = '2026-12-08'; },
    'performance decline elsewhere': (x) {
      x['mesocycle']['logs']['chest'][3]['performance_index'] = 80;
    },
  };
  for (final e in trialMutations.entries) {
    test('trial refuses ${e.key}', () {
      final x = trialFixture();
      e.value(x);
      final r = trial.propose(x);
      expect(r.status, isNot('trial_proposal_requires_review'));
      expect(r.proposal?.candidate, isNull);
      expect(r.planChanged, isFalse);
    });
  }
}
