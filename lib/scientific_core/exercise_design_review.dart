import 'dart:convert';

import 'catalog.dart';
import 'exercise_knowledge.dart';
import 'prescription_audit.dart';

class SessionDesignReview {
  final int session;
  final int estimatedMinutes;
  final int workingSets;
  final List<ExerciseExecutionCard> execution;
  final Map<String, List<String>> repeatedPatterns;
  final List<String> flags;

  SessionDesignReview._(this.session, this.estimatedMinutes, this.workingSets,
    List<ExerciseExecutionCard> execution,
    Map<String, List<String>> repeatedPatterns, List<String> flags)
    : execution = List.unmodifiable(execution),
      repeatedPatterns = Map<String, List<String>>.unmodifiable({
        for (final e in repeatedPatterns.entries) e.key: List<String>.unmodifiable(e.value),
      }),
      flags = List.unmodifiable(flags);

  double get setsPerEstimatedMinute =>
      (workingSets / estimatedMinutes * 1000).round() / 1000;
}

class PriorityExposure {
  final double currentFractional;
  final double? historicalFractional;

  const PriorityExposure(this.currentFractional, this.historicalFractional);
}

class DesignReview {
  final String status;
  final List<String> issues;
  final List<SessionDesignReview> sessions;
  final Map<String, PriorityExposure> priorityExposure;

  DesignReview._(this.status, {List<String> issues = const [],
    List<SessionDesignReview> sessions = const [],
    Map<String, PriorityExposure> priorityExposure = const {},
  }) : issues = List.unmodifiable(issues),
       sessions = List.unmodifiable(sessions),
       priorityExposure = Map.unmodifiable(priorityExposure);

  bool get planChanged => false;
  List<String> get manualChecks => const [
    'movement proficiency and comfort',
    'actual session duration including waiting and warm-up',
    'exercise order and progression feasibility',
    'independent professional review',
  ];
  String get limitation =>
      'Density and pattern overlap are descriptive only; no validated coaching quality score or predicted hypertrophy. Cues are provisional and not individualized.';
}

class ExerciseDesignReviewer {
  const ExerciseDesignReviewer();

  DesignReview review(Object? prescription) {
    final checked = const PrescriptionAudit().audit(prescription);
    if (checked.inputSnapshot == null || checked.volume == null) {
      return DesignReview._('blocked', issues: checked.issues);
    }
    final rx = jsonDecode(checked.inputSnapshot!) as Map;
    final p = rx['profile'] as Map;
    final a = rx['agreement'] as Map;
    final plan = rx['plan'] as List;
    final priorities = Set<String>.from(a['priorities'] as List);
    final history = a['history'] as Map?;
    final sessions = <SessionDesignReview>[];
    const knowledge = ExerciseKnowledge();
    for (var i = 0; i < plan.length; i++) {
      final rows = (plan[i] as List).cast<Map>();
      final patterns = <String, List<String>>{};
      final execution = <ExerciseExecutionCard>[];
      var sets = 0;
      for (final row in rows) {
        final id = row['exercise'] as String;
        final pattern = knowledge.mechanics(id).pattern;
        (patterns[pattern] ??= []).add(id);
        execution.add(knowledge.execution(id));
        sets += row['sets'] as int;
      }
      final repeated = {
        for (final e in patterns.entries)
          if (e.value.length > 1) e.key: e.value,
      };
      bool isPriority(Map row) =>
          scientificCatalog[row['exercise']]!.direct.intersection(priorities).isNotEmpty;
      final flags = <String>[
        if (repeated.isNotEmpty) 'same_pattern_overlap_not_necessarily_redundant',
        if (checked.minutes[i] >= (p['minutes'] as int) - 5) 'little_time_buffer_estimate',
        if (priorities.isNotEmpty && !isPriority(rows.first) &&
            rows.any(isPriority)) 'consider_priority_order_for_performance_not_growth',
      ];
      sessions.add(SessionDesignReview._(
        i + 1, checked.minutes[i], sets, execution, repeated, flags,
      ));
    }
    final v = checked.volume!.fractional();
    return DesignReview._('design_review_required', sessions: sessions,
      priorityExposure: {
        for (final m in priorities)
          m: PriorityExposure(v[m]!, history == null ? null :
            (history['fractional'][m] as num).toDouble()),
      });
  }
}
