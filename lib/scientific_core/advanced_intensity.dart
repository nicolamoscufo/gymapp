import 'dart:math' as math;

import 'catalog.dart';
import 'engine.dart';
import 'evidence.dart';
import 'prescription_audit.dart';
import 'recovery_intelligence.dart';

/// Exact allow-list from Python v0.13 rules/exercises.json
/// extended_set_eligible; other variants are not automatically equivalent.
const extendedSetEligible = <String>{
  'fly', 'cable_lateral', 'pushdown', 'leg_ext', 'leg_curl', 'prone_curl',
};

class IntensityReview {
  final String status;
  final List<String> issues;
  final int? day;
  final String? method;
  final List<String> exercises;
  final String? purpose;
  final Map<String, Object> protocol;
  final int? minutesBefore;
  final int? minutesAfterEstimate;
  final int? estimatedSavedSeconds;
  final int? baselineWeeklySets;
  final bool additionalEffortNotQuantified;
  final List<ScientificEvidence> evidence;
  final List<ScientificEvidence> contextEvidence;

  /// Internal comparison only. Not a signature or authorization.
  /// Never persist it in logs or provide it to an LLM.
  final String? auditSnapshot;

  IntensityReview._(this.status, {
    List<String> issues = const [],
    this.day,
    this.method,
    List<String> exercises = const [],
    this.purpose,
    Map<String, Object> protocol = const {},
    this.minutesBefore,
    this.minutesAfterEstimate,
    this.estimatedSavedSeconds,
    this.baselineWeeklySets,
    this.additionalEffortNotQuantified = false,
    List<String> evidenceIds = const [],
    List<String> contextIds = const [],
    this.auditSnapshot,
  }) : issues = List.unmodifiable(issues),
       exercises = List.unmodifiable(exercises),
       protocol = Map.unmodifiable(protocol),
       evidence = resolveScientificEvidence(evidenceIds),
       contextEvidence = resolveScientificEvidence(contextIds);

  bool get planChanged => false;
  String get limitation =>
      'One optional overlay per review; no stacking. Time is estimated. '
      'Extensions add effort that is not equivalent to straight sets. '
      'Protocol parameters are conservative software policies, not proven optimal. '
      'The baseline and its load prescription remain unchanged.';
}

/// Audited proposals only; no UI, LLM or storage integration.
/// The trusted local caller must verify availability and that no overlay
/// is active. These attestations are not authenticated by this prototype.
class AdvancedIntensityEngine {
  const AdvancedIntensityEngine();

  static Never _fail(String reason) => throw FormatException(reason);

  static Map<String, dynamic> _object(Object? x, Set<String> keys,
      String reason) {
    if (x is! Map ||
        x.length != keys.length ||
        !x.keys.every((k) => k is String && keys.contains(k))) {
      _fail(reason);
    }
    return Map<String, dynamic>.from(x);
  }

  /// payload schema mirrors quality.overlay in Python v0.13.
  /// Extra current-date, daily recovery, setup and active-overlay gates
  /// are deliberately stricter and do not change the baseline protocol.
  IntensityReview propose(Object? payload, {
    required String asOf,
    required Object? recoveryLogs,
    required bool setupConfirmed,
    required bool noActiveOverlay,
  }) {
    try {
      return _propose(payload, asOf, recoveryLogs, setupConfirmed, noActiveOverlay);
    } on FormatException catch (err) {
      return IntensityReview._('blocked', issues: [err.message]);
    }
  }

  IntensityReview _propose(Object? payload, String asOf,
      Object? recoveryLogs, bool setupConfirmed, bool noActiveOverlay) {
    final x = _object(payload, {
      'prescription', 'day', 'checkin', 'method', 'exercises', 'consent', 'purpose',
    }, 'invalid intensity request fields');
    final report = const PrescriptionAudit().audit(x['prescription']);
    if (report.volume == null || report.inputSnapshot == null) {
      _fail('prescription audit failed: ${report.issues.join("; ")}');
    }
    final rx = x['prescription'] as Map;
    final p = rx['profile'] as Map;
    final plan = rx['plan'] as List;
    final day = x['day'];
    if (day is! int || day < 1 || day > plan.length) _fail('invalid session index');
    final c = _object(x['checkin'], {
      'pain', 'recovery', 'systemic_fatigue', 'local_fatigue', 'adherence_good', 'date',
    }, 'complete current check-in required');
    if (c['pain'] is! bool || c['adherence_good'] is! bool ||
        !{'good', 'poor', 'unknown'}.contains(c['recovery']) ||
        !{'normal', 'high', 'unknown'}.contains(c['systemic_fatigue']) ||
        !{'normal', 'high', 'unknown'}.contains(c['local_fatigue'])) {
      _fail('invalid check-in');
    }
    if (c['pain'] == true) {
      return IntensityReview._('stop_and_review_pain');
    }
    if (c['recovery'] != 'good' ||
        c['systemic_fatigue'] != 'normal' || c['adherence_good'] != true) {
      return IntensityReview._('review_global_recovery_or_adherence');
    }
    if (c['local_fatigue'] != 'normal') {
      return IntensityReview._('review_local_fatigue');
    }
    if (c['date'] != asOf) _fail('current dated check-in required');
    final profile = ScientificProfile(
      adult: p['adult'] as bool,
      healthClear: p['health_clear'] as bool,
      acutePain: p['acute_pain'] as bool,
      experience: p['experience'] as String,
      days: p['days'] as int,
      minutes: p['minutes'] as int,
      equipment: Set<String>.from(p['equipment'] as List),
      excluded: Set<String>.from(p['excluded'] as List),
      recovery: p['recovery'] as String,
    );
    final recovery = const RecoveryIntelligence().review(
      profile, recoveryLogs, asOf: asOf,
    );
    if (recovery.decision != 'no_persistent_flag_detected') {
      return IntensityReview._(
        recovery.decision == 'stop_and_seek_assessment'
          ? recovery.decision : 'recovery_review_required',
        issues: [recovery.reason],
      );
    }
    if (x['consent'] != true || profile.experience == 'beginner' ||
        profile.recovery != 'good' || !setupConfirmed || !noActiveOverlay) {
      _fail('explicit consent, experience, good recovery, confirmed setup and no active overlay required');
    }
    final method = x['method'];
    final purpose = x['purpose'];
    if (method is! String || !{'drop', 'rest_pause', 'superset'}.contains(method) ||
        purpose is! String || !{'time_efficiency', 'optional_variety'}.contains(purpose) ||
        (method == 'superset') != (purpose == 'time_efficiency')) {
      _fail('explicit compatible method and purpose required');
    }
    final rawIds = x['exercises'];
    final count = method == 'superset' ? 2 : 1;
    if (rawIds is! List || rawIds.length != count ||
        rawIds.toSet().length != count ||
        !rawIds.every((id) => id is String && scientificCatalog.containsKey(id))) {
      _fail('choose distinct supported exercises');
    }
    final ids = List<String>.from(rawIds);
    final rows = (plan[day - 1] as List).cast<Map>();
    final indices = [
      for (final id in ids) rows.indexWhere((r) => r['exercise'] == id),
    ];
    if (indices.contains(-1)) _fail('choose existing exercises in audited session');
    final before = report.minutes[day - 1];
    final first = rows[indices[0]];
    final a = scientificCatalog[ids.first]!;
    int after;
    int? savedSeconds;
    final protocol = <String, Object>{};
    final List<String> evidence;
    final List<String> context;
    final String rationale;
    if (method == 'superset') {
      if (indices[1] != indices[0] + 1) {
        _fail('choose two adjacent exercises in execution order');
      }
      final second = rows[indices[1]];
      final b = scientificCatalog[ids.last]!;
      final n = first['sets'] as int;
      final shared = {...a.direct, ...a.indirect}
          .intersection({...b.direct, ...b.indirect});
      if (a.compound || b.compound || shared.isNotEmpty ||
          n < 2 || second['sets'] != n) {
        _fail('require equal sets of noncompeting isolation exercises');
      }
      final restA = first['rest'] as int;
      final restB = second['rest'] as int;
      final saved = (n - 1) * math.min(restA, restB).toInt() - 30 * n;
      if (saved <= 0) _fail('no estimated time saving');
      savedSeconds = saved;
      after = before - (saved ~/ 60);
      protocol.addAll({
        'rounds': n,
        'transition_seconds': 30,
        'between_rounds_seconds': math.max(restA, restB).toInt(),
        'rir': Map<String, int>.unmodifiable({
          ids.first: first['rir'] as int, ids.last: second['rir'] as int,
        }),
        'instructions': 'Alternate A then B; rest after B; keep planned reps and RIR. If equipment unavailable or performance falls, return to straight sets.',
      });
      evidence = ['E11'];
      context = ['E10', 'E80', 'E92'];
      rationale = 'time efficiency';
    } else {
      if (profile.experience != 'advanced' || a.compound ||
          !extendedSetEligible.contains(a.id)) {
        _fail('advanced user and supported stable isolation exercise required');
      }
      if ((first['rir'] as int) > 2) {
        _fail('do not attach an intensifier to a deliberately easy set');
      }
      after = before + 2;
      protocol.addAll({
        'last_set_only': true,
        'extensions': 1,
        'stop_rir': 1,
        'max_extra_reps': method == 'drop' ? 8 : 5,
        'instructions': 'Stop before form breaks or pain. Do not chase a rep target; omit extension if technique or recovery declines.',
        if (method == 'drop') ...{
          'load_reduction_percent': 20, 'transition_seconds': 20,
        } else ...{
          'pause_seconds': 20, 'load_change_percent': 0,
        },
      });
      evidence = method == 'drop' ? ['E09', 'E12'] : ['E09'];
      context = method == 'drop' ? ['E10', 'E80', 'E87'] : ['E10', 'E80'];
      rationale = 'optional extended-set practice; not established as superior or faster than this unchanged plan';
    }
    if (after > profile.minutes) _fail('estimated time exceeds session budget');
    return IntensityReview._('overlay_proposal_review_required',
      day: day, method: method, exercises: ids, purpose: rationale,
      protocol: protocol, minutesBefore: before, minutesAfterEstimate: after,
      estimatedSavedSeconds: savedSeconds,
      baselineWeeklySets: report.volume!.totalSets,
      additionalEffortNotQuantified: method != 'superset',
      evidenceIds: evidence, contextIds: context,
      auditSnapshot: report.inputSnapshot,
    );
  }
}
