import 'dart:convert';
import 'dart:math' as math;

import 'catalog.dart';
import 'engine.dart';
import 'evidence.dart';
import 'integrity.dart';
import 'regional_exposure.dart';

/// Independent acceptance gate for straight-set proposals.
/// Port of Python v0.13 prescription_audit.py. It accepts decoded objects,
/// not raw JSON, and does not authorize persistence or clinical claims.
class PrescriptionAuditResult {
  final List<String> issues;
  final ScientificVolume? volume;
  final List<int> minutes;
  final Map<String, int> regionalExposure;
  final List<String> reviewFlags;

  /// Canonical immutable copy of the exact accepted input. Not a hash,
  /// signature or authorization token. Never persist it in logs.
  final String? inputSnapshot;
  /// Versioned digest of the accepted input, not authorization or anonymity.
  String? get fingerprint => inputSnapshot == null
      ? null : scientificFingerprint(inputSnapshot!);

  PrescriptionAuditResult._({
    required List<String> issues,
    this.volume,
    List<int> minutes = const [],
    Map<String, int> regionalExposure = const {},
    List<String> reviewFlags = const [],
    this.inputSnapshot,
  }) : issues = List.unmodifiable(issues),
       minutes = List.unmodifiable(minutes),
       regionalExposure = Map.unmodifiable(regionalExposure),
       reviewFlags = List.unmodifiable(reviewFlags);

  String get status => issues.isEmpty
      ? 'constraints_pass_review_required'
      : 'blocked';
}

class PrescriptionAudit {
  const PrescriptionAudit();

  static const _agreementKeys = {
    'confirmed', 'weekly_sets', 'priorities', 'direct_floors',
    'fractional_floors', 'direct_ceilings', 'regional_floors',
    'age_band', 'history', 'familiar',
  };
  static const _historyKeys = {
    'weekly_sets', 'weeks', 'stable', 'adherence_good', 'fractional',
  };
  static const _rowKeys = {
    'exercise', 'sets', 'reps', 'rir', 'rest', 'technique', 'evidence',
  };
  static const _profileKeys = {
    'adult', 'health_clear', 'acute_pain', 'experience', 'days',
    'minutes', 'equipment', 'excluded', 'recovery',
  };

  static Never _fail(String reason) => throw FormatException(reason);

  static Map<String, Object?> _object(Object? value, Set<String> keys,
      String reason) {
    if (value is! Map ||
        value.length != keys.length ||
        !value.keys.every((k) => k is String && keys.contains(k))) {
      _fail(reason);
    }
    return Map<String, Object?>.from(value);
  }

  static int _integer(Object? value, int lo, int hi, String reason) {
    if (value is! int || value < lo || value > hi) _fail(reason);
    return value;
  }

  static String _string(Object? value, String reason) {
    if (value is! String) _fail(reason);
    return value;
  }

  static bool _bool(Object? value, String reason) {
    if (value is! bool) _fail(reason);
    return value;
  }

  static List<String> _strings(Object? value, String reason, {
    Set<String>? allowed, int? max, bool unique = true,
  }) {
    if (value is! List || (max != null && value.length > max) ||
        !value.every((s) => s is String &&
            (allowed == null || allowed.contains(s)))) {
      _fail(reason);
    }
    final result = List<String>.from(value);
    if (unique && result.toSet().length != result.length) _fail(reason);
    return result;
  }

  static Map<String, num> _constraints(Object? value, Set<String> keys,
      {bool integer = false}) {
    if (value is! Map) _fail('invalid constraint mapping');
    final result = <String, num>{};
    for (final entry in value.entries) {
      final k = entry.key;
      final n = entry.value;
      if (k is! String || !keys.contains(k)) {
        _fail('invalid constraint mapping');
      }
      if (n is! num || !n.isFinite || n < 0 || n > 100 ||
          (integer && n is! int)) {
        _fail('invalid constraint number');
      }
      result[k] = n;
    }
    return result;
  }

  static Object? _canonical(Object? value) {
    if (value is Map) {
      final keys = value.keys.cast<String>().toList()..sort();
      return {for (final k in keys) k: _canonical(value[k])};
    }
    if (value is List) return value.map(_canonical).toList();
    return value;
  }

  PrescriptionAuditResult auditJson(String raw) {
    try {
      return audit(StrictScientificJson.decode(raw));
    } on FormatException catch (err) {
      return PrescriptionAuditResult._(issues: [err.message]);
    }
  }

  PrescriptionAuditResult audit(Object? payload) {
    try {
      return _audit(payload);
    } on FormatException catch (err) {
      return PrescriptionAuditResult._(issues: [err.message]);
    }
  }

  /// Validates only the profile and agreement before a search. An empty
  /// list is not an accepted prescription; audit() must still check a plan.
  List<String> checkInputs(Object? profile, Object? agreement) {
    try {
      return _audit({'profile': profile, 'agreement': agreement, 'plan': null},
          inputsOnly: true).issues;
    } on FormatException catch (err) {
      return [err.message];
    }
  }

  PrescriptionAuditResult _audit(Object? payload, {bool inputsOnly = false}) {
    const core = ScientificCore();
    final x = _object(payload, {'profile', 'agreement', 'plan'},
        'expected profile, agreement, plan only');
    final p = _object(x['profile'], _profileKeys, 'invalid profile schema');
    final profile = ScientificProfile(
      adult: _bool(p['adult'], 'adult screening required'),
      healthClear: _bool(p['health_clear'], 'health screening required'),
      acutePain: _bool(p['acute_pain'], 'pain screening required'),
      experience: _string(p['experience'], 'experience required'),
      days: _integer(p['days'], 2, 6, 'invalid days'),
      minutes: _integer(p['minutes'], 20, 150, 'invalid minutes'),
      equipment: _strings(p['equipment'], 'equipment required',
          unique: false).toSet(),
      excluded: _strings(p['excluded'], 'explicit exclusions required',
          allowed: scientificCatalog.keys.toSet(), unique: false).toSet(),
      recovery: _string(p['recovery'], 'recovery required'),
    );
    profile.check();
    final a = _object(x['agreement'], _agreementKeys,
        'explicit complete agreement required');
    if (a['confirmed'] != true) _fail('explicit complete agreement required');
    if (profile.recovery != 'good') {
      _fail('review recovery before accepting a new proposal');
    }

    final budget = _integer(a['weekly_sets'], 1, 100, 'invalid budget');
    final age = _string(a['age_band'], 'adult age band required or not_disclosed');
    if (!{'18-64', '65+', 'not_disclosed'}.contains(age)) {
      _fail('adult age band required or not_disclosed');
    }
    final priorities = _strings(a['priorities'], 'invalid priorities',
        allowed: scientificMuscles, max: 2);
    final familiar = _strings(a['familiar'], 'invalid familiar exercises',
        allowed: scientificCatalog.keys.toSet(), max: scientificCatalog.length)
        .toSet();

    final df = _constraints(a['direct_floors'], scientificMuscles, integer: true);
    final ff = _constraints(a['fractional_floors'], scientificMuscles);
    final dc = _constraints(a['direct_ceilings'], scientificMuscles, integer: true);
    final rf = _constraints(a['regional_floors'],
        regionalExposureRules.keys.toSet(), integer: true);
    if (rf.length > 2 || rf.values.any((n) => n < 1)) {
      _fail('invalid regional floors');
    }
    if (dc.entries.any((e) => (df[e.key] ?? 0) > e.value)) {
      _fail('contradictory direct floors and ceilings');
    }

    final parents = <String>{
      ...priorities,
      for (final r in rf.keys) regionalExposureRules[r]!.parent,
    };
    final nonpriority = scientificMuscles.difference(parents);
    if (parents.any((m) => (df[m] ?? 0) < 1)) {
      _fail('priority direct floor missing');
    }
    if (parents.isNotEmpty && !ff.keys.toSet().containsAll(nonpriority)) {
      _fail('explicit fractional maintenance floors required for every nonpriority muscle');
    }

    final flags = <String>[];
    Map<String, num>? hf;
    if (a['history'] == null) {
      if (parents.isNotEmpty) {
        _fail('specialization requires confirmed stable history');
      }
      if (budget > (profile.experience == 'beginner' ? 24 : 40)) {
        _fail('unknown history provisional budget cap');
      }
      flags.add('unknown_history_provisional_introduction');
    } else {
      final h = _object(a['history'], _historyKeys, 'invalid history');
      final oldBudget = _integer(h['weekly_sets'], 1, 100, 'invalid history');
      final weeks = _integer(h['weeks'], 1, 10000, 'invalid history');
      final stable = _bool(h['stable'], 'invalid history');
      final adherence = _bool(h['adherence_good'], 'invalid history');
      hf = _constraints(h['fractional'], scientificMuscles);
      if (hf.length != scientificMuscles.length) {
        _fail('complete historical fractional exposure required');
      }
      // Conservative software policy, not a physiological threshold.
      if (budget > oldBudget + math.max(2, (oldBudget * 0.1).floor())) {
        _fail('budget increase exceeds conservative policy');
      }
      if (parents.isNotEmpty &&
          (profile.experience == 'beginner' || weeks < 4 ||
           !stable || !adherence || budget != oldBudget)) {
        _fail('specialization requires experienced stable equal-budget baseline');
      }
      for (final m in nonpriority) {
        if (parents.isNotEmpty && ff[m]! > hf[m]!) {
          _fail('maintenance floor exceeds historical exposure; revise agreement');
        }
      }
    }
    if (profile.experience == 'beginner' && budget > 24) {
      _fail('beginner provisional budget cap');
    }

    if (inputsOnly) return PrescriptionAuditResult._(issues: const []);
    final rawPlan = x['plan'];
    if (rawPlan is! List || rawPlan.length != profile.days) {
      _fail('invalid plan');
    }
    final plan = <List<ScientificSet>>[];
    for (final rawDay in rawPlan) {
      if (rawDay is! List || rawDay.isEmpty ||
          rawDay.length > scientificCatalog.length) {
        _fail('invalid plan day');
      }
      final day = <ScientificSet>[];
      for (final rawRow in rawDay) {
        final row = _object(rawRow, _rowKeys,
            'unexpected or missing prescription fields (no unverified loads or free text)');
        final ids = _strings(row['evidence'],
            'unrecognized, duplicate or unusable evidence reference',
            allowed: scientificEvidence.keys.toSet());
        resolveScientificEvidence(ids);
        final reps = row['reps'];
        if (reps is! List || reps.length != 2) _fail('invalid reps');
        day.add(ScientificSet(
          exercise: _string(row['exercise'], 'invalid exercise'),
          sets: _integer(row['sets'], 1, 5, 'invalid dose'),
          minReps: _integer(reps[0], 5, 30, 'invalid dose'),
          maxReps: _integer(reps[1], 5, 30, 'invalid dose'),
          rir: _integer(row['rir'], 1, 4, 'invalid dose'),
          rest: _integer(row['rest'], 90, 360, 'invalid dose'),
          technique: _string(row['technique'], 'invalid technique'),
          evidence: ids.toSet(),
        ));
      }
      plan.add(day);
    }

    final errors = core.validate(profile, plan);
    if (errors.isNotEmpty) return PrescriptionAuditResult._(issues: errors);
    final volume = core.volume(plan);
    final fractional = volume.fractional();
    final issues = <String>[];
    if (volume.totalSets != budget) issues.add('weekly budget mismatch');
    for (final e in df.entries) {
      if (volume.direct[e.key]! < e.value) issues.add('direct floor: ${e.key}');
    }
    for (final e in ff.entries) {
      if (fractional[e.key]! < e.value) issues.add('fractional floor: ${e.key}');
    }
    for (final e in dc.entries) {
      if (volume.direct[e.key]! > e.value) issues.add('direct ceiling: ${e.key}');
    }
    final exposure = <String, int>{
      for (final r in rf.keys)
        r: plan.expand((day) => day)
            .where((row) => row.exercise == regionalExposureRules[r]!.exercise)
            .fold(0, (int sum, row) => sum + row.sets),
    };
    for (final e in rf.entries) {
      if (exposure[e.key]! < e.value) {
        issues.add('regional exposure floor: ${e.key}');
      }
    }
    if (hf != null) {
      for (final m in priorities) {
        if (fractional[m]! <= hf[m]!) {
          issues.add('priority exposure not increased: $m');
        }
      }
    }
    if (issues.isNotEmpty) return PrescriptionAuditResult._(issues: issues);
    if (age == '65+') {
      flags.add('review_older_adult_function_tolerance_and_recovery');
    }
    if (age == 'not_disclosed') flags.add('age_specific_applicability_unknown');
    if (plan.expand((day) => day).any((row) => !familiar.contains(row.exercise))) {
      flags.add('confirm_unfamiliar_exercise_technique_and_load');
    }
    flags.addAll([
      'independent_professional_review_pending',
      'time_and_fractional_volume_are_estimates',
    ]);
    final canonical = jsonEncode(_canonical(payload));
    // Also bound typed callers before producing a stable fingerprint.
    StrictScientificJson.decode(canonical);
    return PrescriptionAuditResult._(
      issues: const [],
      volume: volume,
      minutes: plan.map(core.estimateMinutes).toList(),
      regionalExposure: exposure,
      reviewFlags: flags,
      inputSnapshot: canonical,
    );
  }
}
