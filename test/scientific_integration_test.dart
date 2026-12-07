import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gymapp/ai_coach/local_llm_engine.dart';
import 'package:gymapp/ai_coach/scientific_coach_service.dart';
import 'package:gymapp/exercise_catalog.dart';
import 'package:gymapp/models/exercise.dart';
import 'package:gymapp/models/schedule_version.dart';
import 'package:gymapp/models/workout.dart';
import 'package:gymapp/scientific_core/coach_tools.dart';
import 'package:gymapp/scientific_core/history_adapter.dart';

import 'scientific_crosswalk_test.dart' as catalog_fixture;

final now = DateTime.utc(2026, 12, 7, 12);
const adapter = ScientificHistoryAdapter();
const tools = ScientificCoachTools();

ExerciseSet set(String id, {bool completed = true, int? rir = 2,
    SetType type = SetType.normal, int reps = 10, double weight = 20}) =>
    ExerciseSet(id: id, weight: weight, reps: reps, isCompleted: completed,
      type: type, rir: rir);

WorkoutExercise exercise(String id, List<ExerciseSet> sets, {
  String? catalogId = '0025', String name = 'Barbell Bench Press',
  String equipment = 'barbell', IntensityTechnique technique = IntensityTechnique.none,
  int? supersetGroup,
}) => WorkoutExercise(id: id, catalogId: catalogId, name: name,
    equipment: equipment, notes: 'private-workout-note', technique: technique,
    supersetGroup: supersetGroup, sets: sets);

WorkoutSession session(String id, List<WorkoutExercise> exercises, {
  String? version = 'v1', String schedule = 's1', int offsetDays = 1,
  bool invalid = false,
}) => WorkoutSession(id: id, scheduleId: schedule, scheduleVersionId: version,
    scheduleTitle: 'private-schedule-name', exercises: exercises,
    startTime: now.subtract(Duration(days: offsetDays, hours: 2)),
    endTime: now.subtract(Duration(days: offsetDays, hours: invalid ? 3 : 1)));

ScheduleVersion version({String schedule = 's1'}) => ScheduleVersion(
    id: 'v1', scheduleId: schedule, versionNumber: 1,
    createdAt: now.subtract(const Duration(days: 20)),
    source: ScheduleVersionSource.user, snapshot: {});

Map<String, Object> coverage(List<WorkoutSession> history, {
  List<ScheduleVersion>? versions,
}) => adapter.coverage(history: history, versions: versions ?? [version()],
    catalog: [catalog_fixture.entry()], now: now);

Map<String, Object> execute(String raw, {List<WorkoutSession> history = const []}) =>
    tools.execute(raw, history: history, versions: [version()],
      catalog: [catalog_fixture.entry()], now: now);

class FakeEngine extends HeuristicLocalLlmEngine {
  final String raw;
  int initializations = 0;
  int selections = 0;
  String? lastPrompt;
  FakeEngine(this.raw);

  @override
  Future<void> initialize() async { initializations++; }

  @override
  Future<String> generateStructuredJson(String prompt, Map<String, dynamic> schema) async {
    selections++;
    lastPrompt = prompt;
    expect(schema, ScientificCoachTools.schema);
    return raw;
  }
}

void main() {
  test('real model classes: counts completed straight sets and explicit candidate coverage', () {
    final history = [
      session('w1', [
        exercise('e1', [set('a'), set('b', rir: null), set('c', type: SetType.warmup),
          set('d', completed: false), set('e', type: SetType.drop)]),
        exercise('e2', [set('f')], catalogId: null),
        exercise('e3', [set('g')], technique: IntensityTechnique.restPause),
        exercise('e4', [set('h')], name: 'renamed bench'),
        exercise('e5', [set('i')], supersetGroup: 1),
        exercise('e6', [set('j', reps: 0), set('k', weight: double.nan)]),
      ]),
      session('w2', [exercise('e7', [set('l')])], version: null),
      session('old', [exercise('e8', [set('m')])], offsetDays: 40),
      session('future', [exercise('e9', [set('n')])], offsetDays: -1),
    ];
    final r = coverage(history);
    expect(r['sessions'], 2);
    expect(r['exact_version_links'], 1);
    expect(r['unresolved_version_links'], 1);
    expect(r['valid_completed_sets'], 9);
    expect(r['normal_straight_sets'], 5);
    expect(r['candidate_linked_straight_sets'], 3);
    expect(r['unresolved_straight_sets'], 2);
    expect(r['normal_sets_missing_valid_rir'], 1);
    expect(r['invalid_completed_sets_excluded'], 2);
    expect(r['candidate_counts_by_scientific_id'], {'bench': 3});
    expect(r['progression_eligible'], isFalse);
    expect(history.first.exercises.first.notes, 'private-workout-note');
  });

  test('duplicate session IDs and duplicate set IDs are excluded', () {
    final a = session('duplicate', [exercise('a', [set('a')])]);
    final b = session('unique', [exercise('b', [set('b'), set('b')])]);
    final r = coverage([a, a, b, session('bad', [], invalid: true)]);
    expect(r['duplicate_session_records_excluded'], 2);
    expect(r['invalid_session_records_excluded'], 1);
    expect(r['sessions'], 1);
    expect(r['invalid_completed_sets_excluded'], 2);
    expect(r['normal_straight_sets'], 0);
  });

  test('no version inference from title or mismatched schedule', () {
    final s = session('w', [exercise('e', [set('a')])]);
    expect(coverage([s], versions: [version(schedule: 'other')])['exact_version_links'], 0);
    expect(coverage([s], versions: [version(), version()])['exact_version_links'], 0);
    expect(coverage([s], versions: [])['exact_version_links'], 0);
  });

  test('candidate identity must match stable catalog ID and metadata', () {
    final s = session('w', [
      exercise('e1', [set('a')], catalogId: 'made_up'),
      exercise('e2', [set('b')], equipment: 'dumbbell'),
      exercise('e3', [set('c')], catalogId: null),
    ]);
    final r = coverage([s]);
    expect(r['unresolved_straight_sets'], 3);
    expect(r['candidate_linked_straight_sets'], 0);
  });

  test('lookup and compare are deterministic knowledge, not prescription', () {
    final r = execute('{"tool":"lookup","args":{"ids":["incline_curl"]}}');
    expect(r['status'], 'knowledge_only');
    expect(r['name'], 'Incline dumbbell curl');
    expect(r['read_only'], isTrue);
    final c = execute('{"tool":"compare","args":{"ids":["incline_curl","preacher"]}}');
    expect(c['status'], 'knowledge_only');
    expect(c['regional_differences'], contains('biceps_brachii'));
    expect(c.containsKey('plan'), isFalse);
  });

  test('unusable bibliography remains documentary-only', () {
    final r = execute('{"tool":"evidence","args":{"ids":["E43"]}}');
    expect(r['status'], 'documentary_only_not_for_rules');
    expect((r['record'] as Map)['usable_in_reference'], isFalse);
    expect(execute('{"tool":"evidence","args":{"ids":["E01"]}}')['status'], 'reference_only');
  });

  test('history coverage is computed locally and redacts free text and IDs', () {
    final s = session('private-id', [exercise('e', [set('a')])]);
    final r = execute('{"tool":"history_coverage","args":{"ids":[]}}', history: [s]);
    final encoded = jsonEncode(r);
    expect(r['candidate_linked_straight_sets'], 1);
    expect(r['progression_eligible'], isFalse);
    expect(encoded, isNot(contains('private-')));
    expect(encoded, isNot(contains('audit_snapshot')));
  });

  for (final raw in [
    '{"tool":"save","args":{"ids":[]}}',
    '{"tool":"optimize","args":{"ids":[]}}',
    '{"tool":"lookup","tool":"compare","args":{"ids":["bench","curl"]}}',
    '{"tool":"lookup","args":{"ids":["invented"]}}',
    '{"tool":"compare","args":{"ids":["bench","bench"]}}',
    '{"tool":"lookup","args":{"ids":["bench"],"confirmed":true}}',
    '{"tool":"history_coverage","args":{"ids":[],"history":[]}}',
    '{"tool":"evidence","args":{"ids":["E999"]}}',
    '{"tool":"none","args":{"ids":[]}}',
    '{"tool":"lookup","args":{"ids":[1]}}',
    'not JSON',
  ]) {
    test('tool rejects unsupported or malformed request: $raw', () {
      final r = execute(raw);
      expect(r['status'], 'blocked');
      expect(r['read_only'], isTrue);
    });
  }

  test('local LLM selection sees static IDs and query, not history', () async {
    final engine = FakeEngine('{"tool":"history_coverage","args":{"ids":[]}}');
    final svc = ScientificCoachService(engine: engine,
      catalogLoader: () async => [catalog_fixture.entry()], clock: () => now);
    final answer = await svc.respond(query: 'Copertura dello storico',
      history: [session('private-id', [exercise('e', [set('a')])])],
      versions: [version()]);
    expect(engine.initializations, 1);
    expect(engine.selections, 1);
    expect(engine.lastPrompt, contains('Copertura dello storico'));
    expect(engine.lastPrompt, isNot(contains('private-')));
    expect(answer, contains('descriptive_coverage_only'));
    expect(answer, contains('"candidate_linked_straight_sets": 1'));
    expect(answer, contains('nessuna scheda modificata'));
  });

  test('model-generated mutation cannot execute or retry with more privileges', () async {
    final engine = FakeEngine('{"tool":"modify_program","args":{"ids":[]}}');
    final svc = ScientificCoachService(engine: engine,
      catalogLoader: () async => [], clock: () => now);
    final answer = await svc.respond(query: 'Modifica i carichi',
        history: [], versions: []);
    expect(engine.selections, 1);
    expect(answer, contains('"status": "blocked"'));
  });

  test('empty query rejected without inference', () async {
    final engine = FakeEngine('{}');
    final svc = ScientificCoachService(engine: engine);
    final result = await svc.respond(query: '', history: [], versions: []);
    expect(result, contains('blocked'));
    expect(engine.initializations, 0);
  });
}
