import 'dart:convert';

import 'catalog.dart';
import 'evidence.dart';
import 'prescription_audit.dart';
import 'regional_exposure.dart';

typedef _Json = Map<String, dynamic>;

/// An experimental, one-working-set reallocation. No automatic application.
/// Low-level search with an explicit eligibility attestation. For longitudinal
/// trials call LongitudinalVolumeTrial, which recomputes eligibility from the
/// supplied logs. All accepted candidates still undergo independent audit.
class SpecializationResult {
  final String status;
  final List<String> issues;
  final int examined;
  final int feasible;
  final String? donor;
  final String? recipient;
  final int? donorDay;
  final int? recipientDay;
  final Map<String, double> fractionalDelta;
  final Map<String, int> directDelta;
  final PrescriptionAuditResult? audit;
  final int? reviewInWeeks;
  final String? _candidateJson;

  SpecializationResult._(this.status, {
    List<String> issues = const [],
    this.examined = 0,
    this.feasible = 0,
    this.donor,
    this.recipient,
    this.donorDay,
    this.recipientDay,
    Map<String, double> fractionalDelta = const {},
    Map<String, int> directDelta = const {},
    this.audit,
    this.reviewInWeeks,
    String? candidateJson,
  }) : issues = List.unmodifiable(issues),
       fractionalDelta = Map.unmodifiable(fractionalDelta),
       directDelta = Map.unmodifiable(directDelta),
       _candidateJson = candidateJson;

  /// A fresh copy of the exact reviewed candidate, never the baseline.
  Map<String, dynamic>? get candidate =>
      _candidateJson == null ? null : jsonDecode(_candidateJson) as _Json;
  bool get planChanged => false;

  /// Context for maintenance policy, not proof of an individual dose.
  List<ScientificEvidence> get evidence => audit == null
      ? const [] : resolveScientificEvidence(['E15', 'E56']);
}

class _Transfer {
  final int toDay, toRow, fromDay, fromRow;
  final double collateral;
  final int minutes;
  final PrescriptionAuditResult audit;
  final String candidateJson;

  const _Transfer(this.toDay, this.toRow, this.fromDay, this.fromRow,
      this.collateral, this.minutes, this.audit, this.candidateJson);

  int compareTo(_Transfer other) {
    final comparisons = [
      collateral.compareTo(other.collateral),
      minutes.compareTo(other.minutes),
      toDay.compareTo(other.toDay),
      toRow.compareTo(other.toRow),
      fromDay.compareTo(other.fromDay),
      fromRow.compareTo(other.fromRow),
    ];
    return comparisons.firstWhere((n) => n != 0, orElse: () => 0);
  }
}

class WeakPointSpecialization {
  const WeakPointSpecialization();

  static Never _fail(String reason) => throw FormatException(reason);
  static _Json _map(Object? x) {
    if (x is! Map || !x.keys.every((k) => k is String)) {
      _fail('expected object');
    }
    return _Json.from(x);
  }

  static _Json _exact(Object? x, Set<String> keys) {
    final map = _map(x);
    if (map.length != keys.length || !keys.containsAll(map.keys)) {
      _fail('unexpected or missing fields');
    }
    return map;
  }

  static Map<String, num> _floors(
      Object? raw, Set<String> keys, Map<String, num> ceiling,
      {required bool fractional}) {
    final map = _map(raw);
    if (map.length != keys.length || !keys.containsAll(map.keys)) {
      _fail('explicit direct and fractional floors for every nonpriority muscle required');
    }
    final result = <String, num>{};
    for (final e in map.entries) {
      final v = e.value;
      if (v is! num || !v.isFinite || v < 0 || v > ceiling[e.key]! ||
          (fractional ? (2 * v) % 1 != 0 : v is! int)) {
        _fail('invalid maintenance floor: ${e.key}');
      }
      result[e.key] = v;
    }
    return result;
  }

  static bool _sameNumbers(Object? raw, Map<String, num> expected) {
    final m = _map(raw);
    return m.length == expected.length &&
        expected.entries.every((e) => m[e.key] is num && m[e.key] == e.value);
  }

  static Map<String, int> _allExposure(List<dynamic> plan) {
    final result = {for (final k in regionalExposureRules.keys) k: 0};
    for (final day in plan) {
      for (final row in day as List) {
        final r = row as Map;
        for (final rule in regionalExposureRules.entries) {
          if (r['exercise'] == rule.value.exercise) {
            result[rule.key] = result[rule.key]! + (r['sets'] as int);
          }
        }
      }
    }
    return result;
  }

  /// Request contains an audited baseline payload, target, separate
  /// confirmed agreement, confirmed maintenance floors and review interval.
  /// Eligibility is explicitly reviewed, not inferred from a plateau claim.
  SpecializationResult propose(Object? payload) {
    try {
      return _propose(payload);
    } on FormatException catch (err) {
      return SpecializationResult._('blocked', issues: [err.message]);
    }
  }

  SpecializationResult _propose(Object? payload) {
    const gate = PrescriptionAudit();
    final x = _exact(payload, {
      'baseline', 'agreement', 'target', 'confirmed', 'review_in_weeks',
      'direct_maintenance_floors', 'fractional_maintenance_floors',
      'eligibility_reviewed',
    });
    if (x['confirmed'] != true || x['eligibility_reviewed'] != true) {
      _fail('explicit trial consent and eligibility review required');
    }
    final interval = x['review_in_weeks'];
    if (interval is! int || interval < 1 || interval > 4) {
      _fail('review interval must be 1–4 weeks (software policy)');
    }
    final target = x['target'];
    if (target is! String || !scientificMuscles.contains(target)) {
      _fail('invalid single muscle target');
    }
    final baseline = _map(x['baseline']);
    final prior = gate.audit(baseline);
    if (prior.volume == null || prior.inputSnapshot == null) {
      _fail('baseline audit blocked: ${prior.issues.join("; ")}');
    }
    final old = prior.volume!;
    final oldFractional = old.fractional();
    final p = _map(baseline['profile']);
    if (p['experience'] == 'beginner' || p['recovery'] != 'good') {
      _fail('experienced trainee and good recovery required');
    }
    final agreement = _exact(x['agreement'], {
      'confirmed', 'weekly_sets', 'priorities', 'direct_floors',
      'fractional_floors', 'direct_ceilings', 'regional_floors',
      'age_band', 'history', 'familiar',
    });
    final priorities = agreement['priorities'];
    if (agreement['confirmed'] != true ||
        agreement['weekly_sets'] is! int ||
        agreement['weekly_sets'] != old.totalSets ||
        priorities is! List || priorities.length != 1 || priorities.single != target) {
      _fail('separate confirmed equal-budget single-target agreement required');
    }
    final oldAgreement = _map(baseline['agreement']);
    if (agreement['age_band'] != oldAgreement['age_band']) {
      _fail('age band changed; baseline requires review');
    }
    final history = _exact(agreement['history'], {
      'weekly_sets', 'weeks', 'stable', 'adherence_good', 'fractional',
    });
    final weeks = history['weeks'];
    if (history['weekly_sets'] is! int || history['weekly_sets'] != old.totalSets ||
        weeks is! int || weeks < 4 || weeks > 104 ||
        history['stable'] != true || history['adherence_good'] != true ||
        !_sameNumbers(history['fractional'], oldFractional)) {
      _fail('confirmed stable history must match audited baseline exposure');
    }
    final nonpriority = scientificMuscles.difference({target});
    final directFloors = _floors(x['direct_maintenance_floors'],
        nonpriority, old.direct, fractional: false);
    final fractionalFloors = _floors(x['fractional_maintenance_floors'],
        nonpriority, oldFractional, fractional: true);

    // Every new agreement must preserve old constraints; no renegotiation
    // of existing floors/ceilings is performed by this operation.
    for (final key in ['direct_floors', 'fractional_floors', 'regional_floors',
      'direct_ceilings']) {
      final before = _map(oldAgreement[key]);
      final after = _map(agreement[key]);
      final allowed = key == 'regional_floors'
          ? regionalExposureRules.keys.toSet() : scientificMuscles;
      if (key == 'regional_floors' && after.length > 2) {
        _fail('too many regional floors');
      }
      for (final e in after.entries) {
        final v = e.value;
        if (!allowed.contains(e.key) || v is! num || !v.isFinite ||
            v < 0 || v > 100 ||
            (key != 'fractional_floors' && v is! int) ||
            (key == 'regional_floors' && v < 1)) {
          _fail('invalid agreement constraint: $key');
        }
      }
      for (final e in before.entries) {
        final value = after[e.key];
        if (value is! num ||
            (key == 'direct_ceilings' ? value > (e.value as num) :
              value < (e.value as num))) {
          _fail('cannot relax old $key');
        }
      }
    }
    final familiar = agreement['familiar'];
    final oldFamiliar = oldAgreement['familiar'] as List;
    if (familiar is! List || familiar.length > scientificCatalog.length ||
        familiar.toSet().length != familiar.length ||
        !familiar.every((v) => v is String && oldFamiliar.contains(v))) {
      _fail('new familiarity claims require separate review');
    }
    final df = _map(agreement['direct_floors']);
    final ff = _map(agreement['fractional_floors']);
    final dc = _map(agreement['direct_ceilings']);
    final rf = _map(agreement['regional_floors']);
    if ((df[target] ?? 0) < 1 ||
        !ff.keys.toSet().containsAll(nonpriority) ||
        dc.entries.any((e) => (df[e.key] ?? 0) > e.value) ||
        rf.keys.any((r) => (df[regionalExposureRules[r]!.parent] ?? 0) < 1) ||
        nonpriority.any((m) =>
          (df[m] ?? 0) < directFloors[m]! ||
          ff[m] < fractionalFloors[m]! || ff[m] > oldFractional[m]!)) {
      _fail('new agreement must include explicit compatible maintenance floors');
    }

    final plan = baseline['plan'] as List;
    final originalExposure = _allExposure(plan);
    final baselineJson = prior.inputSnapshot!;
    var examined = 0;
    var feasible = 0;
    _Transfer? best;
    for (var k = 0; k < plan.length; k++) {
      final day = plan[k] as List;
      for (var j = 0; j < day.length; j++) {
        final row = day[j] as Map;
        final exercise = scientificCatalog[row['exercise']]!;
        if (!exercise.direct.contains(target) || (row['sets'] as int) >= 5) continue;
        for (var l = 0; l < plan.length; l++) {
          final donors = plan[l] as List;
          for (var i = 0; i < donors.length; i++) {
            final donor = donors[i] as Map;
            final donorExercise = scientificCatalog[donor['exercise']]!;
            if ((donor['sets'] as int) <= 1 ||
                donorExercise.direct.contains(target) ||
                donorExercise.indirect.contains(target)) {
              continue;
            }
            examined++;
            final candidate = jsonDecode(baselineJson) as _Json;
            candidate['agreement'] = agreement;
            final candidatePlan = candidate['plan'] as List;
            candidatePlan[k][j]['sets'] = (row['sets'] as int) + 1;
            candidatePlan[l][i]['sets'] = (donor['sets'] as int) - 1;
            final exposure = _allExposure(candidatePlan);
            if (originalExposure.entries.any((e) => exposure[e.key]! < e.value)) {
              continue;
            }
            final checked = gate.audit(candidate);
            if (checked.volume == null || checked.inputSnapshot == null) continue;
            final v = checked.volume!;
            final f = v.fractional();
            if (v.totalSets != old.totalSets ||
                v.direct[target] != old.direct[target]! + 1 ||
                f[target]! <= oldFractional[target]! ||
                nonpriority.any((m) =>
                    v.direct[m]! < directFloors[m]! ||
                    f[m]! < fractionalFloors[m]!)) {
              continue;
            }
            feasible++;
            final collateral = nonpriority.fold<double>(
                0, (sum, m) => sum + (f[m]! - oldFractional[m]!).abs());
            final minutes = checked.minutes.fold<int>(0, (a, b) => a + b);
            final t = _Transfer(k, j, l, i, collateral, minutes,
                checked, checked.inputSnapshot!);
            if (best == null || t.compareTo(best) < 0) best = t;
          }
        }
      }
    }
    if (best == null) {
      return SpecializationResult._('no_feasible_one_set_trial',
          examined: examined, feasible: feasible,
          issues: ['No valid transfer inside existing exercise rows and constraints; not global infeasibility.']);
    }
    final newVolume = best.audit.volume!;
    final newFractional = newVolume.fractional();
    return SpecializationResult._('trial_proposal_requires_review',
      examined: examined,
      feasible: feasible,
      donor: plan[best.fromDay][best.fromRow]['exercise'] as String,
      recipient: plan[best.toDay][best.toRow]['exercise'] as String,
      donorDay: best.fromDay + 1,
      recipientDay: best.toDay + 1,
      fractionalDelta: {
        for (final m in scientificMuscles) m: newFractional[m]! - oldFractional[m]!,
      },
      directDelta: {
        for (final m in scientificMuscles) m: newVolume.direct[m]! - old.direct[m]!,
      },
      audit: best.audit,
      reviewInWeeks: interval,
      candidateJson: best.candidateJson,
    );
  }
}
