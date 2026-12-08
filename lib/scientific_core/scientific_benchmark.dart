import 'dart:isolate';

import 'mathematical_optimizer.dart';

/// Synthetic, opt-in performance probe. No actual user data, model inference,
/// networking, persistence, or assertion that a node limit is a time limit.
class ScientificBenchmark {
  const ScientificBenchmark();

  static Map<String, Object> input(int budget, int limit) => {
    'profile': {
      'adult': true, 'health_clear': true, 'acute_pain': false,
      'experience': 'intermediate', 'days': 4, 'minutes': 90,
      'equipment': ['dumbbell', 'bench', 'cable', 'pulldown', 'seated_curl'],
      'excluded': [], 'recovery': 'good',
    },
    'agreement': {
      'confirmed': true, 'weekly_sets': budget, 'priorities': [],
      'direct_floors': {}, 'fractional_floors': {}, 'direct_ceilings': {},
      'regional_floors': {}, 'age_band': '18-64',
      'history': null, 'familiar': ['db_press', 'row', 'curl'],
    },
    'template': [
      [['db_press', 'pushup'], ['row'], ['pulldown'], ['lateral'], ['curl'], ['pushdown']],
      [['goblet'], ['rdl'], ['leg_curl'], ['calf'], ['crunch']],
      [['db_press'], ['row'], ['pulldown'], ['lateral'], ['curl'], ['pushdown']],
      [['goblet'], ['rdl'], ['leg_curl'], ['calf'], ['crunch']],
    ],
    'direct_targets': {'chest': budget == 24 ? 3 : 6,
      'biceps': budget == 24 ? 3 : 5, 'triceps': budget == 24 ? 2 : 5},
    'preferred': ['db_press', 'curl'],
    'balance_sessions': true,
    'session_fractional_caps': {},
    'node_limit': limit,
  };

  static Map<String, Object> runSync({int repeats = 3, int nodeLimit = 20000}) {
    if (repeats < 1 || repeats > 5 || nodeLimit < 1 || nodeLimit > 20000) {
      throw const FormatException('invalid benchmark controls');
    }
    const optimizer = MathematicalOptimizer();
    final cases = <Map<String, Object>>[];
    for (final budget in [24, 40]) {
      final timings = <int>[];
      final results = <Map<String, Object>>[];
      for (var i = 0; i < repeats; i++) {
        final x = input(budget, nodeLimit);
        final stopwatch = Stopwatch()..start();
        final result = optimizer.optimize(x);
        stopwatch.stop();
        timings.add(stopwatch.elapsedMicroseconds);
        results.add({
          'status': result.status, 'visited_nodes': result.visitedNodes,
          'audited_leaves': result.auditedLeaves,
          'search_exhausted': result.searchExhausted,
          'candidate_verified': result.audit?.volume?.totalSets == budget,
        });
      }
      final sorted = [...timings]..sort();
      cases.add({
        'budget': budget, 'node_limit': nodeLimit,
        'elapsed_microseconds': timings,
        'median_microseconds': sorted.length.isOdd
            ? sorted[sorted.length ~/ 2].toDouble()
            : (sorted[sorted.length ~/ 2 - 1] + sorted[sorted.length ~/ 2]) / 2,
        'max_microseconds': sorted.last,
        'decisions': results,
      });
    }
    return {
      'status': 'synthetic_probe_only',
      'repeats_per_case': repeats, 'cases': cases,
      'limitations': 'Measured on the executing device and runtime only. Cold/warm samples mixed; no UI FPS, memory, battery, thermal or LLM latency measurement. No real training data.',
    };
  }

  /// Keep the CPU-intensive search off the Flutter UI isolate.
  Future<Map<String, Object>> run() => Isolate.run(() => runSync());
}
