import 'dart:convert';
import 'dart:math' as math;

import 'catalog.dart';
import 'engine.dart';
import 'prescription_audit.dart';

/// Fixed-slot, bounded integer search. No SciPy dependency, no claim of
/// equivalence to the full Python MILP search space.
const _patterns = <String, String>{
  'adduction': 'fly,pec_deck',
  'elbow_extension': 'overhead_tri,pushdown,db_tri,band_pushdown,single_pushdown',
  'elbow_flexion': 'curl,incline_curl,preacher,hammer,cable_curl,ez_curl,band_curl,db_concentration',
  'hip_abduction': 'abduction,machine_abduction',
  'hip_adduction': 'adduction,machine_adduction',
  'hip_extension': 'hip_thrust,glute_bridge,machine_hip_thrust',
  'hip_hinge': 'rdl,barbell_rdl',
  'horizontal_pull': 'row,db_row,chest_supported_row,machine_row,band_row,single_cable_row',
  'horizontal_push': 'bench,db_press,pushup,machine_press,floor_press,smith_bench',
  'incline_push': 'incline,db_incline,machine_incline,smith_incline',
  'knee_dominant': 'leg_press,squat,goblet,split_squat,hack_squat,bodyweight_squat,smith_squat',
  'knee_extension': 'leg_ext',
  'knee_flexion': 'leg_curl,prone_curl,slider_curl,single_leg_curl',
  'lateral_raise': 'lateral,cable_lateral,machine_lateral,band_lateral',
  'plantarflexion': 'calf,calf_machine,seated_calf,bodyweight_calf',
  'rear_raise': 'rear_fly,reverse_pec_deck,db_rear_supported,cable_rear_fly',
  'scapular_elevation': 'shrug',
  'trunk_flexion': 'crunch,cable_crunch,db_weighted_crunch,machine_crunch',
  'vertical_pull': 'pulldown,pullup,neutral_pulldown,assisted_pullup,band_pulldown,single_pulldown',
  'vertical_push': 'ohp,machine_ohp',
  'wrist_flexion': 'wrist_curl,cable_wrist_curl,barbell_wrist_curl',
};
final exercisePatterns = Map<String, String>.unmodifiable({
  for (final p in _patterns.entries)
    for (final id in p.value.split(',')) id: p.key,
});
const _upper = [
  'horizontal_push', 'horizontal_pull', 'vertical_pull', 'lateral_raise',
  'elbow_flexion', 'elbow_extension',
];
const _lower = [
  'knee_dominant', 'hip_hinge', 'knee_flexion', 'plantarflexion', 'trunk_flexion',
];
const _push = ['horizontal_push', 'lateral_raise', 'elbow_extension'];
const _pull = ['horizontal_pull', 'vertical_pull', 'elbow_flexion'];
const _upperExtra = [
  'incline_push', 'adduction', 'rear_raise', 'vertical_push',
  'scapular_elevation', 'wrist_flexion',
];
const _lowerExtra = [
  'knee_extension', 'hip_extension', 'hip_abduction', 'hip_adduction',
];

List<List<String>> _groups(int days) => switch (days) {
  2 => [[..._upper, ..._lower], [..._upper, ..._lower]],
  3 => [
    [..._upper.take(5), ..._lower.take(2)],
    [..._upper.take(2), _upper[5], ..._lower.skip(2)],
    [..._upper.skip(2), ..._lower.take(2), ..._lower.skip(3)],
  ],
  4 => [_upper, _lower, _upper, _lower],
  5 => [_push, _pull, _lower, _upper, _lower],
  6 => [_push, _pull, _lower, _push, _pull, _lower],
  _ => throw const FormatException('invalid days'),
};

/// Immutable copy of the mandatory fixed-slot template used by the search.
List<List<String>> requiredScientificPatterns(int days) => List.unmodifiable(
  _groups(days).map((day) => List<String>.unmodifiable(day)),
);

class OptimizerResult {
  final String status;
  final int visitedNodes;
  final int auditedLeaves;
  final bool searchExhausted;
  final List<String> issues;
  final List<int>? objective;
  final PrescriptionAuditResult? audit;
  final String? _candidateJson;

  OptimizerResult._(this.status, {
    this.visitedNodes = 0, this.auditedLeaves = 0,
    this.searchExhausted = false, List<String> issues = const [],
    List<int>? objective, this.audit,
  }) : issues = List.unmodifiable(issues),
       objective = objective == null ? null : List.unmodifiable(objective),
       _candidateJson = audit?.inputSnapshot;

  Map<String, dynamic>? get candidate =>
      _candidateJson == null ? null : jsonDecode(_candidateJson) as Map<String, dynamic>;
}

class _Slot {
  final int day;
  final List<String> ids;
  const _Slot(this.day, this.ids);
}

class _Choice {
  final ScientificSet row;
  final ScientificExercise exercise;
  final int seconds;
  final int penalty;
  const _Choice(this.row, this.exercise, this.seconds, this.penalty);
}

class MathematicalOptimizer {
  const MathematicalOptimizer();

  static Never _fail(String reason) => throw FormatException(reason);
  static Map<String, dynamic> _map(Object? x) {
    if (x is! Map || !x.keys.every((k) => k is String)) {
      _fail('expected object');
    }
    return Map<String, dynamic>.from(x);
  }

  static Map<String, int> _numbers(Object? x, {required bool half}) {
    final m = _map(x);
    final out = <String, int>{};
    for (final e in m.entries) {
      final n = e.value;
      if (!scientificMuscles.contains(e.key) || n is! num ||
          !n.isFinite || n < 0 || n > 30 ||
          (half ? (n * 2) % 1 != 0 : n % 1 != 0)) {
        _fail('invalid target or session cap');
      }
      out[e.key] = (half ? n * 2 : n).toInt();
    }
    return out;
  }

  static bool _less(List<int> a, List<int> b) {
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return a[i] < b[i];
    }
    return false;
  }

  OptimizerResult optimize(Object? payload) {
    try {
      return _optimize(payload);
    } on FormatException catch (err) {
      return OptimizerResult._('blocked', issues: [err.message]);
    }
  }

  OptimizerResult _optimize(Object? payload) {
    const gate = PrescriptionAudit();
    const core = ScientificCore();
    final x = _map(payload);
    const keys = {
      'profile', 'agreement', 'template', 'direct_targets',
      'preferred', 'balance_sessions', 'session_fractional_caps', 'node_limit',
    };
    if (x.length != keys.length || !keys.containsAll(x.keys)) {
      _fail('unexpected or missing optimizer fields');
    }
    final preflight = gate.checkInputs(x['profile'], x['agreement']);
    if (preflight.isNotEmpty) {
      return OptimizerResult._('blocked', issues: preflight);
    }
    final p = _map(x['profile']);
    final a = _map(x['agreement']);
    final days = p['days'] as int;
    final maxMinutes = p['minutes'] as int;
    final budget = a['weekly_sets'] as int;
    final equipment = Set<String>.from(p['equipment'] as List);
    final excluded = Set<String>.from(p['excluded'] as List);
    final familiar = Set<String>.from(a['familiar'] as List);
    final priorities = Set<String>.from(a['priorities'] as List);
    final targets = _numbers(x['direct_targets'], half: false);
    final caps = _numbers(x['session_fractional_caps'], half: true);
    final preferredRaw = x['preferred'];
    final balance = x['balance_sessions'];
    final limit = x['node_limit'];
    if (preferredRaw is! List ||
        preferredRaw.length > scientificCatalog.length ||
        preferredRaw.toSet().length != preferredRaw.length ||
        !preferredRaw.every((v) => v is String && scientificCatalog.containsKey(v)) ||
        balance is! bool || limit is! int || limit < 1 || limit > 200000) {
      _fail('invalid optimization controls');
    }
    final preferred = Set<String>.from(preferredRaw);
    final groups = _groups(days);
    final template = x['template'];
    if (template is! List || template.length != days) {
      _fail('invalid template day count');
    }
    if (exercisePatterns.length != scientificCatalog.length ||
        !exercisePatterns.keys.toSet().containsAll(scientificCatalog.keys)) {
      throw StateError('pattern/catalog mismatch');
    }
    final slots = <_Slot>[];
    for (var d = 0; d < days; d++) {
      final raw = template[d];
      if (raw is! List || raw.isEmpty || raw.length > 21) {
        _fail('invalid template slots');
      }
      final required = groups[d].toSet();
      final allowed = {
        ...required,
        if (required.any(_upper.contains)) ..._upperExtra,
        if (required.any(_lower.contains)) ..._lowerExtra,
      };
      final seen = <String>{};
      for (final s in raw) {
        if (s is! List || s.isEmpty || s.length > 8 ||
            s.toSet().length != s.length ||
            !s.every((v) => v is String && scientificCatalog.containsKey(v))) {
          _fail('invalid exercise alternatives');
        }
        final ids = List<String>.from(s);
        final pattern = exercisePatterns[ids.first]!;
        if (!allowed.contains(pattern) || !seen.add(pattern) ||
            !ids.every((id) => exercisePatterns[id] == pattern)) {
          _fail('mixed, repeated or unsupported movement pattern');
        }
        final available = ids.where((id) =>
          !excluded.contains(id) && equipment.containsAll(scientificCatalog[id]!.equipment)
        ).toList()..sort();
        if (available.isEmpty) {
          return OptimizerResult._('infeasible_restricted_template',
            searchExhausted: true, issues: ['No available alternative for $pattern']);
        }
        slots.add(_Slot(d, available));
      }
      if (!seen.containsAll(required)) _fail('required movement pattern missing');
    }
    if (budget < slots.length || budget > slots.length * 4) {
      return OptimizerResult._('infeasible_restricted_template',
        searchExhausted: true, issues: ['Budget outside fixed-slot 1–4 set bounds']);
    }

    // Precompute local contributions, exact integer half-set caps, and
    // duration in seconds (same heuristic as Python, before rounding).
    final choices = <List<_Choice>>[];
    for (final slot in slots) {
      final options = <_Choice>[];
      for (final id in slot.ids) {
        final e = scientificCatalog[id]!;
        final penalty = 1 + (preferred.contains(id) ? 0 : 2) +
            (familiar.contains(id) ? 0 : 1);
        for (var n = 1; n <= 4; n++) {
          final row = ScientificSet(exercise: id, sets: n,
            minReps: e.compound ? 6 : 10, maxReps: e.compound ? 12 : 20,
            rir: p['experience'] == 'beginner' ? 3 : 2,
            rest: e.compound ? 180 : 120, technique: 'straight',
            evidence: core.expectedEvidence(id));
          final seconds = 120 + n * row.maxReps * 4 *
            (e.unilateral ? 2 : 1) + (n - 1) * row.rest;
          options.add(_Choice(row, e, seconds, penalty));
        }
      }
      choices.add(options);
    }
    final direct = {for (final m in scientificMuscles) m: 0};
    final half = List.generate(days, (_) => {for (final m in caps.keys) m: 0});
    final seconds = List.filled(days, 480);
    final plan = List.generate(days, (_) => <ScientificSet>[]);
    final ceilings = _map(a['direct_ceilings']);
    final floors = _map(a['direct_floors']);
    final suffix = List.generate(slots.length + 1, (_) => <String, int>{});
    final boundMuscles = {...floors.keys, ...targets.keys};
    for (final m in boundMuscles) {
      suffix.last[m] = 0;
      for (var i = slots.length - 1; i >= 0; i--) {
        suffix[i][m] = suffix[i + 1][m]! +
          (choices[i].any((c) => c.exercise.direct.contains(m)) ? 4 : 0);
      }
    }
    int penalty = 0;
    int visited = 0;
    int audited = 0;
    bool stopped = false;
    List<int>? best;
    PrescriptionAuditResult? accepted;

    void search(int index, int remaining) {
      if (stopped) return;
      if (visited >= limit) {
        stopped = true;
        return;
      }
      visited++;
      final left = slots.length - index;
      if (remaining < left || remaining > left * 4) return;
      for (final m in floors.keys) {
        if (direct[m]! + suffix[index][m]! < (floors[m] as int)) return;
      }
      var lowerError = 0;
      for (final t in targets.entries) {
        final lo = direct[t.key]!;
        final hi = lo + math.min(remaining, suffix[index][t.key]!).toInt();
        final dist = t.value < lo ? lo - t.value : (t.value > hi ? t.value - hi : 0);
        lowerError += dist * (priorities.contains(t.key) ? 2 : 1);
      }
      if (best != null && lowerError > best![0]) return;
      if (left == 0) {
        final spread = seconds.reduce(math.max) - seconds.reduce(math.min);
        final score = [lowerError, balance ? spread : 0, penalty];
        if (best != null && !_less(score, best!)) return;
        audited++;
        final result = gate.audit({
          'profile': p, 'agreement': a,
          'plan': [for (final day in plan) [for (final row in day) row.toJson()]],
        });
        if (result.volume == null || result.inputSnapshot == null) return;
        accepted = result;
        best = score;
        return;
      }
      final d = slots[index].day;
      // Try near-average set counts first to obtain an incumbent quickly.
      // Ordering changes traversal only, not the finite model.
      final average = remaining / left;
      final ordered = [...choices[index]]..sort((u, v) {
        final distance = (u.row.sets - average).abs().compareTo((v.row.sets - average).abs());
        if (distance != 0) return distance;
        final cost = u.penalty.compareTo(v.penalty);
        if (cost != 0) return cost;
        final id = u.row.exercise.compareTo(v.row.exercise);
        return id != 0 ? id : u.row.sets.compareTo(v.row.sets);
      });
      for (final c in ordered) {
        if (stopped) break;
        final n = c.row.sets;
        if (remaining - n < left - 1 || remaining - n > 4 * (left - 1) ||
            seconds[d] + c.seconds > maxMinutes * 60 ||
            c.exercise.direct.any((m) =>
              ceilings.containsKey(m) && direct[m]! + n > (ceilings[m] as int))) {
          continue;
        }
        int contribution(String m) => c.exercise.direct.contains(m) ? 2 * n :
          (c.exercise.indirect.contains(m) ? n : 0);
        if (caps.entries.any((e) => half[d][e.key]! + contribution(e.key) > e.value)) {
          continue;
        }
        for (final m in c.exercise.direct) {
          direct[m] = direct[m]! + n;
        }
        for (final m in caps.keys) {
          half[d][m] = half[d][m]! + contribution(m);
        }
        seconds[d] += c.seconds;
        penalty += c.penalty;
        plan[d].add(c.row);
        search(index + 1, remaining - n);
        plan[d].removeLast();
        penalty -= c.penalty;
        seconds[d] -= c.seconds;
        for (final m in caps.keys) {
          half[d][m] = half[d][m]! - contribution(m);
        }
        for (final m in c.exercise.direct) {
          direct[m] = direct[m]! - n;
        }
      }
    }

    search(0, budget);
    final status = accepted == null
      ? (stopped ? 'no_solution_verified' : 'infeasible_restricted_template')
      : (stopped ? 'feasible_not_proven_optimal_requires_review' :
          'restricted_model_optimal_requires_review');
    return OptimizerResult._(status, visitedNodes: visited, auditedLeaves: audited,
      searchExhausted: !stopped, objective: best, audit: accepted,
      issues: accepted == null ? [
        stopped ? 'Node limit reached; no verified candidate.' :
          'No solution within the fixed slots and constraints; not global infeasibility.',
      ] : const []);
  }
}
