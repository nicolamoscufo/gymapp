import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gymapp/scientific_core/biomechanical_engine.dart';
import 'package:gymapp/scientific_core/catalog.dart';
import 'package:gymapp/scientific_core/engine.dart';
import 'package:gymapp/scientific_core/exercise_design_review.dart';
import 'package:gymapp/scientific_core/exercise_knowledge.dart';
import 'package:gymapp/scientific_core/prescription_audit.dart';

import 'scientific_prescription_audit_test.dart' as fixture;

typedef Json = Map<String, dynamic>;
const kb = ExerciseKnowledge();
const engine = BiomechanicalEngine();
const designer = ExerciseDesignReviewer();
const audit = PrescriptionAudit();

Json request({String replacement = 'pushup', int row = 1}) => {
  'prescription': fixture.fixture(),
  'day': 1, 'row': row, 'replacement': replacement, 'confirmed': true,
};

void main() {
  test('80 exact Python execution and biomechanics metadata records', () {
    final ids = scientificCatalog.keys.toList()..sort();
    var hash = 2166136261;
    var variants = 0;
    for (final id in ids) {
      final m = kb.mechanics(id);
      final c = kb.execution(id);
      if (c.specificVariantCue) variants++;
      expect(m.relatedStudies.length, m.relatedStudyIds.length);
      expect(m.generalEvidence.map((e) => e.id), ['E07', 'E08', 'E34']);
      expect(c.generalEvidence.map((e) => e.id), ['E01', 'E86']);
      final line = [
        id, m.pattern, m.jointContext, m.resistanceFamily,
        m.relatedStudyIds.join(','), m.torqueCurve, m.basis,
        c.setup, c.execution, c.avoid, c.variantNote, c.basis,
        c.specificVariantCue ? '1' : '0',
      ].join('|');
      for (final b in utf8.encode('$line\n')) {
        hash = ((hash ^ b) * 16777619) & 0xffffffff;
      }
    }
    expect(ids.length, 80);
    expect(variants, 16);
    expect(hash, 0xc8f13524);
  });

  test('Python comparison golden: incline curl versus preacher curl', () {
    final r = engine.compare('incline_curl', 'preacher');
    expect(r.sharedDirect, ['biceps']);
    expect(r.samePattern, isTrue);
    expect(r.sameBookkeeping, isTrue);
    expect(r.differentJointContext, isTrue);
    expect(r.original.jointContext, 'shoulder_extended');
    expect(r.alternative.jointContext, 'shoulder_flexed_supported');
    expect(r.regionalDifferences, ['biceps_brachii', 'brachialis', 'brachioradialis']);
    expect(r.interpretation, contains('does not prove'));
    expect(() => r.regionalDifferences.clear(), throwsUnsupportedError);
    expect(() => r.original.relatedStudyIds.clear(), throwsUnsupportedError);
  });

  test('unspecified context is not treated as a measured difference', () {
    final r = engine.compare('db_press', 'pushup');
    expect(r.sameBookkeeping, isTrue);
    expect(r.samePattern, isTrue);
    expect(r.differentJointContext, isFalse);
    expect(r.original.torqueCurve, 'unknown_without_setup_and_geometry');
  });

  test('unknown exercise never gets fabricated metadata', () {
    expect(() => kb.execution('invented'), throwsFormatException);
    expect(() => kb.mechanics('invented'), throwsFormatException);
    expect(() => engine.compare('curl', 'invented'), throwsFormatException);
  });

  test('Python substitution golden: push-up preserves plan accounting', () {
    final x = request();
    final before = jsonEncode(x);
    final old = audit.audit(x['prescription']);
    final r = engine.substitute(x);
    expect(r.status, 'substitution_requires_review', reason: r.issues.join('; '));
    expect(r.audit!.minutes, [27, 24, 27, 24]);
    expect(r.audit!.volume!.direct, old.volume!.direct);
    expect(r.audit!.volume!.indirect, old.volume!.indirect);
    expect(r.audit!.volume!.totalSets, 22);
    final row = r.candidate!['plan'][0][0] as Map;
    expect(row['exercise'], 'pushup');
    expect(row['sets'], 1);
    expect(row['reps'], [6, 12]);
    expect(row['rir'], 3);
    expect(row['rest'], 180);
    expect(r.loadTransfer, isFalse);
    expect(r.planChanged, isFalse);
    expect(jsonEncode(x), before);
    expect(audit.audit(r.candidate).inputSnapshot, r.audit!.inputSnapshot);
    row['sets'] = 999;
    expect(r.candidate!['plan'][0][0]['sets'], 1);
  });

  test('Python substitution golden: unilateral row increases time estimate', () {
    final r = engine.substitute(request(replacement: 'db_row', row: 2));
    expect(r.status, 'substitution_requires_review', reason: r.issues.join('; '));
    expect(r.audit!.minutes, [28, 24, 27, 24]);
  });

  test('all tracked regional exposures are preserved even without explicit floors', () {
    final x = request(replacement: 'incline_curl', row: 5);
    x['prescription']['profile']['equipment'].add('incline_bench');
    final r = engine.substitute(x);
    expect(r.status, 'blocked');
    expect(r.comparison!.regionalDifferences, ['biceps_brachii']);
    expect(r.candidate, isNull);
  });

  final invalid = <String, void Function(Json)>{
    'no consent': (x) { x['confirmed'] = false; },
    'bad baseline': (x) { x['prescription']['agreement']['confirmed'] = false; },
    'wrong day': (x) { x['day'] = 0; },
    'wrong row': (x) { x['row'] = 99; },
    'noninteger row': (x) { x['row'] = 1.0; },
    'unknown exercise': (x) { x['replacement'] = 'fake'; },
    'same exercise': (x) { x['replacement'] = 'db_press'; },
    'changed pattern': (x) { x['replacement'] = 'curl'; },
    'unavailable equipment': (x) { x['replacement'] = 'machine_press'; },
    'excluded replacement': (x) { x['prescription']['profile']['excluded'] = ['pushup']; },
    'injected load': (x) { x['load'] = 90; },
    'time budget': (x) {
      x['prescription']['profile']['minutes'] = 27;
      x['replacement'] = 'db_row';
      x['row'] = 2;
    },
  };
  for (final e in invalid.entries) {
    test('substitution blocks ${e.key}', () {
      final x = request();
      e.value(x);
      final r = engine.substitute(x);
      expect(r.status, 'blocked');
      expect(r.issues, isNotEmpty);
      expect(r.candidate, isNull);
      expect(r.loadTransfer, isFalse);
    });
  }

  test('Python design golden: descriptive session metrics only', () {
    final x = fixture.fixture();
    final before = jsonEncode(x);
    final r = designer.review(x);
    expect(r.status, 'design_review_required');
    expect(r.sessions.map((s) => s.estimatedMinutes), [27, 24, 27, 24]);
    expect(r.sessions.map((s) => s.workingSets), [6, 5, 6, 5]);
    expect(r.sessions.map((s) => s.setsPerEstimatedMinute), [.222, .208, .222, .208]);
    expect(r.sessions.every((s) => s.flags.isEmpty), isTrue);
    expect(r.sessions.first.execution.first.exercise, 'db_press');
    expect(r.planChanged, isFalse);
    expect(r.manualChecks.length, 4);
    expect(r.priorityExposure, isEmpty);
    expect(jsonEncode(x), before);
  });

  test('Python design golden: short time buffer', () {
    final x = fixture.fixture();
    x['profile']['minutes'] = 30;
    final r = designer.review(x);
    expect(r.sessions.map((s) => s.flags), [
      ['little_time_buffer_estimate'], [], ['little_time_buffer_estimate'], [],
    ]);
  });

  test('repeated movement flag does not assert redundancy', () {
    final x = fixture.fixture();
    final row = Map<String, dynamic>.from(x['plan'][0][0] as Map);
    row['exercise'] = 'floor_press';
    row['evidence'] = const ScientificCore().expectedEvidence('floor_press').toList();
    x['plan'][0].add(row);
    x['agreement']['weekly_sets'] = 23;
    final r = designer.review(x);
    expect(r.status, 'design_review_required', reason: r.issues.join('; '));
    expect(r.sessions.first.repeatedPatterns['horizontal_push'], ['db_press', 'floor_press']);
    expect(r.sessions.first.flags, contains('same_pattern_overlap_not_necessarily_redundant'));
    expect(() => r.sessions.first.repeatedPatterns['horizontal_push']!.clear(), throwsUnsupportedError);
  });

  test('priority order flagged as performance consideration only', () {
    final x = fixture.specialization();
    final r = designer.review(x);
    expect(r.status, 'design_review_required', reason: r.issues.join('; '));
    expect(r.priorityExposure['biceps']!.currentFractional, 4);
    expect(r.priorityExposure['biceps']!.historicalFractional, 3);
    expect(r.sessions.first.flags, contains('consider_priority_order_for_performance_not_growth'));
  });

  test('design and substitution reject malformed input', () {
    for (final x in [null, [], {'plan': []}]) {
      expect(designer.review(x).status, 'blocked');
      expect(engine.substitute(x).status, 'blocked');
    }
  });
}
