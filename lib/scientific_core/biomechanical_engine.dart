import 'dart:convert';

import 'catalog.dart';
import 'engine.dart';
import 'exercise_knowledge.dart';
import 'prescription_audit.dart';
import 'regional_exposure.dart';

class ExerciseComparison {
  final List<String> sharedDirect;
  final bool samePattern;
  final bool sameBookkeeping;
  final bool differentJointContext;
  final ExerciseMechanics original;
  final ExerciseMechanics alternative;
  final List<String> regionalDifferences;

  ExerciseComparison._(this.sharedDirect, this.samePattern,
      this.sameBookkeeping, this.differentJointContext, this.original,
      this.alternative, List<String> differences)
    : regionalDifferences = List.unmodifiable(differences);

  String get interpretation =>
    'Qualitative differences may justify variation, not proven additive hypertrophy; similar pattern does not prove redundancy or equivalence.';
}

class SubstitutionReview {
  final String status;
  final List<String> issues;
  final ExerciseComparison? comparison;
  final PrescriptionAuditResult? audit;

  SubstitutionReview._(this.status, {List<String> issues = const [],
    this.comparison, this.audit}) : issues = List.unmodifiable(issues);

  bool get loadTransfer => false;
  bool get planChanged => false;
  Map<String, dynamic>? get candidate => audit?.inputSnapshot == null
      ? null : jsonDecode(audit!.inputSnapshot!) as Map<String, dynamic>;
}

class BiomechanicalEngine {
  const BiomechanicalEngine();

  static bool _same<T>(Set<T> a, Set<T> b) =>
      a.length == b.length && a.containsAll(b);
  static bool _sameCounts(Map<String, int> a, Map<String, int> b) =>
      a.length == b.length && a.entries.every((e) => b[e.key] == e.value);

  ExerciseComparison compare(String a, String b) {
    const knowledge = ExerciseKnowledge();
    final x = scientificCatalog[a];
    final y = scientificCatalog[b];
    if (x == null || y == null) throw const FormatException('unknown exercise');
    final m = knowledge.mechanics(a);
    final n = knowledge.mechanics(b);
    return ExerciseComparison._(
      List.unmodifiable(x.direct.intersection(y.direct).toList()..sort()),
      m.pattern == n.pattern,
      _same(x.direct, y.direct) && _same(x.indirect, y.indirect),
      m.jointContext != n.jointContext &&
          ![m.jointContext, n.jointContext].contains('unspecified'),
      m, n,
      [for (final e in regionalExposureRules.entries)
        if ((a == e.value.exercise) != (b == e.value.exercise)) e.key],
    );
  }

  /// 1-based day and row indices, unlike the zero-based legacy Python CLI.
  /// Only the audited, unchanged profile is supported here.
  SubstitutionReview substitute(Object? payload) {
    const keys = {'prescription', 'day', 'row', 'replacement', 'confirmed'};
    if (payload is! Map || payload.length != keys.length ||
        !payload.keys.every(keys.contains) || payload['confirmed'] != true) {
      return SubstitutionReview._('blocked', issues: ['explicit confirmed substitution required']);
    }
    const gate = PrescriptionAudit();
    final original = gate.audit(payload['prescription']);
    if (original.inputSnapshot == null || original.volume == null) {
      return SubstitutionReview._('blocked', issues: original.issues);
    }
    final rx = jsonDecode(original.inputSnapshot!) as Map<String, dynamic>;
    final plan = rx['plan'] as List;
    final d = payload['day'];
    final i = payload['row'];
    final b = payload['replacement'];
    if (d is! int || d < 1 || d > plan.length ||
        i is! int || i < 1 || i > (plan[d - 1] as List).length ||
        b is! String || !scientificCatalog.containsKey(b)) {
      return SubstitutionReview._('blocked', issues: ['invalid row or replacement']);
    }
    final row = plan[d - 1][i - 1] as Map;
    final a = row['exercise'] as String;
    if (a == b) {
      return SubstitutionReview._('blocked', issues: ['replacement must differ']);
    }
    final relation = compare(a, b);
    if (!relation.samePattern || !relation.sameBookkeeping ||
        relation.regionalDifferences.isNotEmpty) {
      return SubstitutionReview._('blocked', comparison: relation,
        issues: ['pattern, muscle bookkeeping or tracked regional exposure would change']);
    }
    row['exercise'] = b;
    row['evidence'] = const ScientificCore().expectedEvidence(b).toList()..sort();
    final checked = gate.audit(rx);
    if (checked.inputSnapshot == null || checked.volume == null) {
      return SubstitutionReview._('blocked', comparison: relation, issues: checked.issues);
    }
    final v = checked.volume!;
    final old = original.volume!;
    if (v.totalSets != old.totalSets || v.extendedSets != old.extendedSets ||
        !_sameCounts(v.direct, old.direct) || !_sameCounts(v.indirect, old.indirect) ||
        !_sameCounts(checked.regionalExposure, original.regionalExposure)) {
      throw StateError('substitution accounting invariant failed');
    }
    return SubstitutionReview._('substitution_requires_review',
      comparison: relation, audit: checked);
  }
}
