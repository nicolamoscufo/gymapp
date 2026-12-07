import 'catalog.dart';
import 'evidence.dart';
import 'prescription_audit.dart';

/// Advisory decisions only. No write, no automatic change, no fatigue diagnosis.
class ProgressionResult {
  final String status;
  final List<String> issues;
  final List<ScientificEvidence> evidence;
  final double? currentLoad;
  final double? candidateLoad;
  final double? candidateAssistance;
  final String? unit;
  final String? candidateVariant;

  ProgressionResult._(this.status, {
    List<String> issues = const [],
    List<String> evidenceIds = const [],
    this.currentLoad,
    this.candidateLoad,
    this.candidateAssistance,
    this.unit,
    this.candidateVariant,
  }) : issues = List.unmodifiable(issues),
       evidence = resolveScientificEvidence(evidenceIds);

  bool get planChanged => false;
  String get limitation =>
      'Estimated RIR; two exposures, 14/28-day windows and 10% step cap '
      'are conservative software policies, not validated biological thresholds. '
      'Counterweight is not effective resistance. Confirm technique, setup and tolerance.';
}

typedef _Json = Map<String, dynamic>;

class AdaptiveProgression {
  const AdaptiveProgression();

  static Never _fail(String message) => throw FormatException(message);

  static _Json _object(Object? value, Set<String> keys, String message) {
    if (value is! Map ||
        value.length != keys.length ||
        !value.keys.every((k) => k is String && keys.contains(k))) {
      _fail(message);
    }
    return _Json.from(value);
  }

  static DateTime _date(Object? x) {
    if (x is! String || !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(x)) {
      _fail('canonical date required');
    }
    final d = DateTime.tryParse('${x}T00:00:00Z');
    if (d == null || d.year < 1 ||
        d.toIso8601String().substring(0, 10) != x) {
      _fail('invalid calendar date');
    }
    return d;
  }

  static double _load(Object? x) {
    if (x is! num || !x.isFinite || x <= 0 || x > 10000) {
      _fail('finite positive load within supported range required');
    }
    return x.toDouble();
  }

  static List<double> _loads(Object? x) {
    if (x is! List || x.length > 256) _fail('invalid load options');
    final values = x.map(_load).toList();
    if (values.toSet().length != values.length) {
      _fail('duplicate load options');
    }
    return values..sort();
  }

  static List<int> _sets(Object? value, int count, int lo, int hi) {
    if (value is! List || value.length != count ||
        !value.every((n) => n is int && n >= lo && n <= hi)) {
      _fail('invalid per-set observations');
    }
    return List<int>.from(value);
  }

  /// Logs are bound to the exact canonical audit snapshot in memory.
  /// This differs from Python SHA-256 and is not an authenticated record.
  /// Do not persist the snapshot in logs or send it to a model.
  ProgressionResult externalLoad(Object? payload) => _run(payload, false);

  /// Supports knee/toe push-ups and machine-counterweight assisted pull-ups.
  ProgressionResult nonLoad(Object? payload) => _run(payload, true);

  ProgressionResult _run(Object? payload, bool nonLoad) {
    try {
      return _review(payload, nonLoad);
    } on FormatException catch (err) {
      return ProgressionResult._('blocked', issues: [err.message]);
    }
  }

  ProgressionResult _review(Object? payload, bool nonLoad) {
    final x = _object(payload, {
      'prescription', 'day', 'exercise', 'checkin', 'logs',
      if (nonLoad) ...{'available_assistance', 'next_variant_confirmed'}
      else 'available_loads',
    }, 'invalid progression fields');
    final prescription = x['prescription'];
    final report = const PrescriptionAudit().audit(prescription);
    if (report.volume == null || report.inputSnapshot == null) {
      _fail('prescription audit failed');
    }
    final plan = (prescription as Map)['plan'] as List;
    final day = x['day'];
    final exerciseId = x['exercise'];
    if (day is! int || day < 1 || day > plan.length ||
        exerciseId is! String || !scientificCatalog.containsKey(exerciseId)) {
      _fail('invalid session or exercise');
    }
    final exercise = scientificCatalog[exerciseId]!;
    if (nonLoad && !{'pushup', 'assisted_pullup'}.contains(exerciseId)) {
      _fail('unsupported non-load progression; manual review');
    }
    // A positive number alone does not establish an external-resistance
    // protocol. Bands, bodyweight, sliders and assisted machines excluded.
    if (!nonLoad && (exercise.equipment.isEmpty ||
        exercise.equipment.contains('band') ||
        exercise.equipment.contains('pullup_bar') ||
        exercise.equipment.contains('sliders') ||
        exerciseId == 'assisted_pullup')) {
      _fail('unsupported external-load mode; manual review');
    }
    final rows = (plan[day - 1] as List).where((r) =>
        (r as Map)['exercise'] == exerciseId).toList();
    if (rows.length != 1) _fail('exercise not in audited session');
    final row = rows.single as Map;
    final targetReps = List<int>.from(row['reps'] as List);
    final targetRir = row['rir'] as int;
    final count = row['sets'] as int;
    final c = _object(x['checkin'], {
      'pain', 'recovery', 'systemic_fatigue', 'local_fatigue',
      'adherence_good', 'date',
    }, 'complete current check-in required');
    if (c['pain'] is! bool || c['adherence_good'] is! bool ||
        !{'good', 'poor', 'unknown'}.contains(c['recovery']) ||
        !{'normal', 'high', 'unknown'}.contains(c['systemic_fatigue']) ||
        !{'normal', 'high', 'unknown'}.contains(c['local_fatigue'])) {
      _fail('invalid check-in');
    }
    final now = _date(c['date']);
    final ids = nonLoad
        ? (exerciseId == 'pushup' ? ['E90', 'E91', 'E92'] : ['E92'])
        : ['E14', 'E04', 'E51', 'E85', 'E86', 'E88'];
    ProgressionResult result(String status, {
      double? current, double? candidate, double? assistance,
      String? unit, String? variant,
    }) => ProgressionResult._(status, evidenceIds: ids,
      currentLoad: current, candidateLoad: candidate,
      candidateAssistance: assistance, unit: unit, candidateVariant: variant);
    if (c['pain'] == true) return result('stop_and_review_pain');
    if (c['recovery'] != 'good' ||
        c['systemic_fatigue'] != 'normal' || c['adherence_good'] != true) {
      return result(nonLoad ? 'review_recovery_or_adherence' :
          'review_global_recovery_or_adherence');
    }
    if (c['local_fatigue'] != 'normal') {
      return result(nonLoad ? 'review_recovery_or_adherence' : 'review_local_fatigue');
    }

    final rawLogs = x['logs'];
    if (rawLogs is! List || rawLogs.length != 2) {
      _fail('two latest comparable exposures required');
    }
    final logs = <_Json>[];
    final dates = <DateTime>[];
    final repLists = <List<int>>[];
    final rirLists = <List<int>>[];
    for (final raw in rawLogs) {
      final log = _object(raw, {
        'date', 'audit_snapshot', 'day', 'exercise', 'setup_id', 'unit',
        'reps', 'rir', 'technique_consistent', 'rom_consistent',
        'pain', 'comparable', 'method',
        if (nonLoad) ...{'variant', 'assistance'} else 'load',
      }, 'invalid log fields');
      if (log['pain'] is! bool) _fail('explicit log pain required');
      if (log['pain'] == true) return result('stop_and_review_pain');
      dates.add(_date(log['date']));
      if (log['audit_snapshot'] != report.inputSnapshot ||
          log['day'] is! int || log['day'] != day ||
          log['exercise'] != exerciseId) {
        _fail('log not bound to audited session');
      }
      final setup = log['setup_id'];
      if (setup is! String || setup.trim().isEmpty || setup.length > 256 ||
          log['method'] != 'straight' ||
          log['comparable'] != true || log['technique_consistent'] != true ||
          log['rom_consistent'] != true) {
        _fail('noncomparable setup, technique, ROM or method');
      }
      repLists.add(_sets(log['reps'], count, 1, 100));
      rirLists.add(_sets(log['rir'], count, 0, 10));
      if (!nonLoad) {
        _load(log['load']);
        if (!{'kg', 'lb'}.contains(log['unit'])) _fail('unit required');
      } else if (exerciseId == 'pushup') {
        if (!{'knee', 'toe'}.contains(log['variant']) ||
            log['assistance'] != null || log['unit'] != null) {
          _fail('unsupported pushup setup');
        }
      } else {
        _load(log['assistance']);
        if (log['variant'] != 'machine_counterweight' ||
            !{'kg', 'lb'}.contains(log['unit'])) {
          _fail('explicit positive counterweight assistance required');
        }
      }
      logs.add(log);
    }
    if (!dates[0].isBefore(dates[1]) || dates[1].isAfter(now) ||
        now.difference(dates[1]).inDays > 14 ||
        dates[1].difference(dates[0]).inDays > 28) {
      _fail('duplicate, reversed, future or stale exposures');
    }
    for (final key in [
      'setup_id', 'unit', if (nonLoad) ...['variant', 'assistance'] else 'load',
    ]) {
      if (logs[0][key] != logs[1][key]) _fail('setup or resistance changed');
    }
    final latest = logs.last;
    final options = _loads(x[nonLoad ? 'available_assistance' : 'available_loads']);
    final confirmation = x['next_variant_confirmed'];
    if (nonLoad && confirmation is! bool) {
      _fail('explicit variant confirmation required');
    }
    final double? current = exerciseId == 'pushup' && nonLoad
        ? null : _load(latest[nonLoad ? 'assistance' : 'load']);
    final unit = latest['unit'] as String?;
    if (current == null ? options.isNotEmpty : !options.contains(current)) {
      _fail('confirm available current resistance and options');
    }
    ProgressionResult maintain(String status) => result(status,
        current: nonLoad ? null : current, unit: unit);

    final effort = repLists.last.any((r) => r < targetReps.first) ||
        rirLists.last.any((r) => r < targetRir);
    final decline = repLists.last.fold<int>(0, (a, b) => a + b) <
        repLists.first.fold<int>(0, (a, b) => a + b);
    if (effort || (nonLoad && decline)) {
      return maintain(nonLoad ? 'review_effort_or_performance' : 'review_effort_or_load');
    }
    if (decline) return maintain('review_performance_decline');
    final ready = repLists.every((r) => r.every((n) => n >= targetReps.last)) &&
        rirLists.every((r) => r.every((n) => n >= targetRir));
    if (!ready) {
      return maintain(nonLoad ? 'maintain_setup_progress_reps_if_tolerated' :
          'maintain_load_progress_reps_if_tolerated');
    }

    if (!nonLoad) {
      final higher = options.where((n) => n > current!).toList();
      if (higher.isEmpty || higher.first > current! * 1.1 + 1e-9) {
        return maintain('maintain_load_review_increment_availability');
      }
      return result('consider_confirmed_increment', current: current,
          candidate: higher.first, unit: unit);
    }
    if (exerciseId == 'pushup') {
      if (latest['variant'] == 'knee' && confirmation == true) {
        return result('consider_variant_trial', variant: 'toe');
      }
      return result('review_variant_or_external_loading_manually');
    }
    final lower = options.where((n) => n < current!).toList();
    if (lower.isEmpty || lower.last < current! * 0.9 - 1e-9 ||
        confirmation != true) {
      return maintain('review_assistance_options');
    }
    return result('consider_assistance_trial', assistance: lower.last, unit: unit);
  }
}
