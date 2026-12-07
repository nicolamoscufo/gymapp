import 'package:flutter_test/flutter_test.dart';
import 'package:gymapp/scientific_core/scientific_benchmark.dart';

void main() {
  test('synthetic performance probe reports actual timings and node bounds', () {
    final report = ScientificBenchmark.runSync(repeats: 2, nodeLimit: 100);
    expect(report['status'], 'synthetic_probe_only');
    expect(report['repeats_per_case'], 2);
    final cases = report['cases'] as List;
    expect(cases.map((c) => c['budget']), [24, 40]);
    for (final c in cases) {
      expect(c['elapsed_microseconds'], hasLength(2));
      expect(c['elapsed_microseconds'].every((n) => n is int && n >= 0), isTrue);
      for (final d in c['decisions'] as List) {
        expect(d['visited_nodes'], lessThanOrEqualTo(100));
        expect(d['status'], isIn([
          'restricted_model_optimal_requires_review',
          'feasible_not_proven_optimal_requires_review',
          'no_solution_verified', 'infeasible_restricted_template',
        ]));
      }
    }
  });

  test('probe rejects unbounded controls', () {
    expect(() => ScientificBenchmark.runSync(repeats: 0), throwsFormatException);
    expect(() => ScientificBenchmark.runSync(nodeLimit: 20001), throwsFormatException);
  });

  test('default probe executes on a separate isolate', () async {
    final report = await const ScientificBenchmark().run();
    expect(report['status'], 'synthetic_probe_only');
    expect(report['cases'], hasLength(2));
    // CI timing is not Android timing. Report raw data only.
    // ignore: avoid_print
    print(report);
  });
}
