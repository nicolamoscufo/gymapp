import 'dart:convert';

import '../exercise_catalog.dart';
import '../models/schedule_version.dart';
import '../models/workout.dart';
import 'biomechanical_engine.dart';
import 'catalog.dart';
import 'evidence.dart';
import 'exercise_knowledge.dart';
import 'history_adapter.dart';
import 'integrity.dart';

/// Explicitly experimental read-only tool boundary. No proposal, load change,
/// database mutation or user consent can be supplied by a model.
class ScientificCoachTools {
  const ScientificCoachTools();

  static const schema = <String, dynamic>{
    'tool': 'lookup|compare|evidence|history_coverage|none',
    'args': <String, dynamic>{
      'ids': ['exact ID strings; one for lookup/evidence, two for compare, empty otherwise'],
    },
  };

  static Map<String, Object> blocked([String reason = 'invalid tool request']) =>
      {'status': 'blocked', 'reason': reason, 'read_only': true};

  static Map<String, Object> _evidence(ScientificEvidence r) => {
    'id': r.id, 'url': r.url, 'finding': r.finding,
    'limitation': r.limitation, 'review_status': r.reviewStatus,
    'usable_in_reference': r.usable,
  };

  static Map<String, Object> _mechanics(ExerciseMechanics m) => {
    'exercise': m.exercise, 'pattern': m.pattern,
    'joint_context': m.jointContext, 'resistance_family': m.resistanceFamily,
    'torque_curve': m.torqueCurve, 'basis': m.basis,
    'related_studies': m.relatedStudies.map(_evidence).toList(),
  };

  Map<String, Object> execute(String raw, {
    required List<WorkoutSession> history,
    required List<ScheduleVersion> versions,
    required Iterable<ExerciseCatalogEntry> catalog,
    required DateTime now,
  }) {
    try {
      final x = StrictScientificJson.decode(raw);
      if (x is! Map || x.length != 2 || !x.keys.every({'tool', 'args'}.contains)) {
        return blocked();
      }
      final tool = x['tool'];
      final args = x['args'];
      if (tool is! String || !{'lookup','compare','evidence','history_coverage','none'}.contains(tool) ||
          args is! Map || args.length != 1 || !args.containsKey('ids')) {
        return blocked();
      }
      final ids = args['ids'];
      final required = switch (tool) {
        'compare' => 2,
        'lookup' || 'evidence' => 1,
        _ => 0,
      };
      if (ids is! List || ids.length != required ||
          !ids.every((id) => id is String && id.length <= 64) ||
          ids.toSet().length != ids.length) {
        return blocked();
      }
      const kb = ExerciseKnowledge();
      switch (tool) {
        case 'lookup':
          final id = ids.single as String;
          if (!scientificCatalog.containsKey(id)) return blocked('unknown scientific exercise');
          final c = kb.execution(id);
          return {
            'status': 'knowledge_only', 'read_only': true,
            'name': scientificCatalog[id]!.name,
            'setup': c.setup, 'execution': c.execution, 'avoid': c.avoid,
            'variant_note': c.variantNote, 'specific_variant_cue': c.specificVariantCue,
            'basis': c.basis, 'general_evidence': c.generalEvidence.map(_evidence).toList(),
            'mechanics': _mechanics(kb.mechanics(id)),
          };
        case 'compare':
          final a = ids[0] as String;
          final b = ids[1] as String;
          if (!scientificCatalog.containsKey(a) || !scientificCatalog.containsKey(b)) {
            return blocked('unknown scientific exercise');
          }
          final c = const BiomechanicalEngine().compare(a, b);
          return {
            'status': 'knowledge_only', 'read_only': true,
            'shared_direct': c.sharedDirect, 'same_pattern': c.samePattern,
            'same_bookkeeping': c.sameBookkeeping,
            'different_joint_context': c.differentJointContext,
            'regional_differences': c.regionalDifferences,
            'original': _mechanics(c.original), 'alternative': _mechanics(c.alternative),
            'interpretation': c.interpretation,
          };
        case 'evidence':
          final r = scientificEvidence[ids.single];
          if (r == null) return blocked('unknown source');
          return {
            'status': r.usable ? 'reference_only' : 'documentary_only_not_for_rules',
            'read_only': true, 'record': _evidence(r),
          };
        case 'history_coverage':
          return {
            ...const ScientificHistoryAdapter().coverage(
              history: history, versions: versions, catalog: catalog, now: now,
            ),
            'read_only': true,
          };
        default:
          return blocked('no supported read-only tool selected');
      }
    } on FormatException {
      return blocked('invalid JSON or unsupported values');
    }
  }

  /// Human-readable deterministic response; the LLM is not allowed to
  /// invent conclusions after execution. Keep the underlying record visible.
  String render(Map<String, Object> result) {
    final status = result['status'];
    final heading = switch (status) {
      'knowledge_only' => 'Consultazione scientifica (qualitativa).',
      'reference_only' => 'Riferimento bibliografico ereditato; verifica i limiti.',
      'documentary_only_not_for_rules' => 'Fonte documentale non utilizzabile per prescrizioni.',
      'local_review_only' => 'Revisione locale del programma e dei prerequisiti (nessuna prescrizione attiva).',
      'descriptive_coverage_only' => 'Copertura dello storico (28 giorni). Non autorizza progressioni.',
      _ => 'Richiesta non supportata o bloccata.',
    };
    return '$heading\nSola lettura: nessuna scheda modificata.\n\n${const JsonEncoder.withIndent("  ").convert(result)}';
  }
}
