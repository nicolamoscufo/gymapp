import 'catalog.dart';
import 'evidence.dart';
import 'prescription_audit.dart';

class MuscleTrend {
  final String decision;
  final String reason;
  final double? changePercent;

  const MuscleTrend(this.decision, this.reason, [this.changePercent]);
  List<ScientificEvidence> get evidence =>
      resolveScientificEvidence(['E03', 'E28', 'E29', 'E51', 'E52', 'E54']);
}

class MesocycleReview {
  final String status;
  final String? reason;
  final Map<String, MuscleTrend> decisions;
  final List<String> eligibleTargets;
  final List<int> checkpointWeeks;
  final int? week;
  final int? blockWeeks;

  /// Digest for local identity comparison; not anonymous or authenticated.
  final String? auditFingerprint;

  MesocycleReview(this.status, {
    this.reason, Map<String, MuscleTrend> decisions = const {},
    List<String> eligibleTargets = const [], List<int> checkpointWeeks = const [],
    this.week, this.blockWeeks, this.auditFingerprint,
  }) : decisions = Map.unmodifiable(decisions),
       eligibleTargets = List.unmodifiable(eligibleTargets),
       checkpointWeeks = List.unmodifiable(checkpointWeeks);

  bool get planChanged => false;
  bool get endOfBlock => week != null && week == blockWeeks;
}

class MesocycleIntelligence {
  const MesocycleIntelligence();

  static const _logKeys = {
    'week', 'audit_fingerprint', 'target', 'comparable', 'pain',
    'recovery', 'fatigue', 'adherence', 'performance_index',
  };

  static bool _validNumber(Object? x, {required bool adherence}) =>
      x is num && x.isFinite &&
      (adherence ? x >= 0 && x <= 1 : x > 0);

  MuscleTrend _trend(List<Map> logs, String target, String snapshot) {
    if (logs.length < 4) {
      return const MuscleTrend('collect_history', 'four consecutive weeks required');
    }
    final window = logs.skip(logs.length - 4).toList();
    for (var i = 1; i < window.length; i++) {
      if ((window[i]['week'] as int) != (window[i - 1]['week'] as int) + 1) {
        return const MuscleTrend('collect_history', 'nonconsecutive weeks');
      }
    }
    if (window.any((x) => x['pain'] != false)) {
      return const MuscleTrend('collect_screening', 'pain status missing');
    }
    if (window.any((x) => x['audit_fingerprint'] != snapshot ||
        x['target'] != target || x['comparable'] != true)) {
      return const MuscleTrend('collect_comparable_history',
          'changed prescription, target or measurement protocol');
    }
    for (final x in window) {
      if (x.length != _logKeys.length || !x.keys.every(_logKeys.contains) ||
          !{'good', 'poor'}.contains(x['recovery']) ||
          !{'normal', 'high'}.contains(x['fatigue']) ||
          !_validNumber(x['adherence'], adherence: true) ||
          !_validNumber(x['performance_index'], adherence: false)) {
        return const MuscleTrend('collect_history', 'missing or invalid check-in');
      }
    }
    if (window.skip(2).any((x) =>
        x['recovery'] == 'poor' || x['fatigue'] == 'high')) {
      return const MuscleTrend('review_recovery', 'recent poor recovery or high fatigue');
    }
    if (window.any((x) => (x['adherence'] as num) < 0.85)) {
      return const MuscleTrend('review_adherence', 'adherence below operational threshold');
    }
    double average(int a, int b) =>
        (window[a]['performance_index'] as num).toDouble() / 2 +
        (window[b]['performance_index'] as num).toDouble() / 2;
    final delta = (average(2, 3) / average(0, 1) - 1) * 100;
    if (!delta.isFinite) {
      return const MuscleTrend('collect_history', 'nonfinite change');
    }
    if (delta < -2) {
      return MuscleTrend('review_decline', 'review technique, loading and recovery', delta);
    }
    if (delta > 2) {
      return MuscleTrend('maintain', 'improving performance; no automatic increase', delta);
    }
    return MuscleTrend('review_possible_plateau',
        'stable performance is not proof of absent hypertrophy', delta);
  }

  /// Four-week performance window in a 4–8 week block. The index must be
  /// computed consistently by a trusted caller; not a growth measurement.
  MesocycleReview review(Object? payload) {
    if (payload is! Map ||
        payload.length != 4 ||
        !payload.keys.every({'prescription', 'weeks', 'current_week', 'logs'}.contains)) {
      return MesocycleReview('blocked', reason: 'invalid mesocycle fields');
    }
    final weeks = payload['weeks'];
    final now = payload['current_week'];
    final logs = payload['logs'];
    if (weeks is! int || weeks < 4 || weeks > 8 ||
        now is! int || now < 1 || now > weeks || logs is! Map ||
        logs.isEmpty ||
        !logs.keys.every((k) => k is String && scientificMuscles.contains(k)) ||
        !logs.values.every((v) => v is List && v.length <= now &&
            v.every((x) => x is Map))) {
      return MesocycleReview('blocked', reason: 'invalid block or target logs');
    }
    final grouped = <String, List<Map>>{
      for (final e in logs.entries) e.key as String: (e.value as List).cast<Map>(),
    };
    for (final items in grouped.values) {
      if (items.skip(items.length > 4 ? items.length - 4 : 0)
          .any((x) => x['pain'] == true)) {
        return MesocycleReview('stop_and_review', reason: 'pain reported in review window');
      }
    }

    final checked = const PrescriptionAudit().audit(payload['prescription']);
    if (checked.volume == null || checked.inputSnapshot == null) {
      return MesocycleReview('blocked', reason: checked.issues.join('; '));
    }
    final exposed = checked.volume!.fractional().entries
        .where((e) => e.value > 0).map((e) => e.key).toSet();
    final decisions = <String, MuscleTrend>{};
    final keys = grouped.keys.toList()..sort();
    for (final m in keys) {
      final items = grouped[m]!;
      if (!exposed.contains(m) ||
          items.any((x) => x['week'] is! int || (x['week'] as int) < 1 ||
              (x['week'] as int) > now) ||
          (items.isNotEmpty && items.last['week'] != now)) {
        return MesocycleReview('blocked', reason: 'unexposed target or stale/future check-in');
      }
      decisions[m] = _trend(items, m, checked.fingerprint!);
    }
    final states = decisions.values.map((d) => d.decision).toSet();
    const concerns = {
      'review_recovery', 'review_decline', 'review_adherence',
      'stop_and_review', 'collect_screening',
    };
    const incomplete = {'collect_history', 'collect_comparable_history'};
    final String status;
    final eligible = <String>[];
    if (states.intersection(concerns).isNotEmpty) {
      status = 'review_before_any_change';
    } else if (states.intersection(incomplete).isNotEmpty ||
        !grouped.keys.toSet().containsAll(exposed)) {
      status = 'collect_complete_history';
    } else if (states.contains('review_possible_plateau')) {
      status = 'discuss_one_bounded_change_no_automatic_increase';
      eligible.addAll(decisions.entries
          .where((e) => e.value.decision == 'review_possible_plateau').map((e) => e.key));
    } else {
      status = 'maintain_and_monitor';
    }
    return MesocycleReview(status, decisions: decisions, eligibleTargets: eligible,
      week: now, blockWeeks: weeks,
      checkpointWeeks: List.generate(weeks, (i) => i + 1),
      auditFingerprint: checked.fingerprint);
  }
}
