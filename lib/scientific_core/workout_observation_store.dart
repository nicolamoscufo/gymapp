import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:sqflite/sqflite.dart';

import 'integrity.dart';

/// Supplemental local observations on completed legacy workouts.
/// A legacy version link is NOT an audited scientific prescription binding.
class WorkoutObservationSource {
  final String sessionId;
  final String exerciseId;
  final String fingerprint;
  final Map<String, Object?> session;
  final Map<String, Object?> exercise;
  final List<Map<String, Object?>> sets;
  final bool exactVersionLink;
  final bool versionExerciseMatches;

  WorkoutObservationSource._(this.sessionId, this.exerciseId, this.fingerprint,
      Map<String, Object?> session, Map<String, Object?> exercise,
      List<Map<String, Object?>> sets, this.exactVersionLink, this.versionExerciseMatches)
    : session = Map.unmodifiable(session),
      exercise = Map.unmodifiable(exercise),
      sets = List.unmodifiable(sets.map((s) => Map<String, Object?>.unmodifiable(s)));

  bool get progressionEligible => false;
}

class WorkoutObservation {
  final String status;
  final int revision;
  final WorkoutObservationSource? source;
  final Map<String, Object?>? values;

  WorkoutObservation._(this.status, this.revision, this.source,
      Map<String, Object?>? values)
    : values = values == null ? null : Map.unmodifiable(values);

  bool get progressionEligible => false;
}

class ObservationComparison {
  final String status;
  final List<String> issues;
  final List<int> earlierReps, laterReps, earlierRir, laterRir;
  ObservationComparison._(this.status, List<String> issues, {
    List<int> earlierReps = const [], List<int> laterReps = const [],
    List<int> earlierRir = const [], List<int> laterRir = const [],
  }) : issues = List.unmodifiable(issues),
       earlierReps = List.unmodifiable(earlierReps), laterReps = List.unmodifiable(laterReps),
       earlierRir = List.unmodifiable(earlierRir), laterRir = List.unmodifiable(laterRir);
  bool get progressionEligible => false;
}

/// Uses the same database transaction for source verification and observation
/// write. No foreign keys into replace-all legacy history; revalidate on read.
/// Never writes a schedule, workout, load, or scientific prescription.
class WorkoutObservationStore {
  final Database db;
  const WorkoutObservationStore(this.db);

  static Future<void> createSchema(DatabaseExecutor db) async {
    await db.execute("""
      CREATE TABLE scientific_workout_observations (
        session_id TEXT NOT NULL,
        exercise_id TEXT NOT NULL,
        source_fingerprint TEXT NOT NULL CHECK(length(source_fingerprint) = 64),
        observation_json TEXT NOT NULL,
        revision INTEGER NOT NULL CHECK(revision >= 1),
        updated_at TEXT NOT NULL,
        PRIMARY KEY(session_id, exercise_id)
      )
    """);
  }

  static String _digest(Object? data) => sha256.convert(utf8.encode(
      'gymapp-workout-observation-source:v1\n${jsonEncode(data)}')).toString();

  static Never _fail(String reason) => throw FormatException(reason);

  /// Recent exercise occurrences, not inferred matches or eligible logs.
  Future<List<Map<String, Object?>>> recentExercises() => db.rawQuery("""
    SELECT s.id AS session_id, s.end_time, e.id AS exercise_id, e.name
    FROM workout_sessions s JOIN workout_exercises e ON e.session_id = s.id
    WHERE s.session_kind = 'history'
    ORDER BY s.end_time DESC, s.id ASC, e.position ASC, e.id ASC LIMIT 100
  """);

  static Future<WorkoutObservationSource?> _source(DatabaseExecutor db,
      String sessionId, String exerciseId, DateTime now) async {
    if (sessionId.isEmpty || exerciseId.isEmpty) _fail('missing source ID');
    final sessions = await db.query('workout_sessions',
      columns: ['id','schedule_id','schedule_version_id','start_time','end_time'],
      where: "id = ? AND session_kind = 'history'", whereArgs: [sessionId]);
    if (sessions.isEmpty) return null;
    final session = sessions.single;
    final start = DateTime.tryParse(session['start_time'] as String);
    final end = DateTime.tryParse(session['end_time'] as String);
    if (start == null || end == null || !end.isAfter(start) || end.isAfter(now)) {
      return null;
    }
    final exercises = await db.query('workout_exercises',
      columns: ['id','session_id','position','source_exercise_id','catalog_id',
        'name','equipment','movement_pattern','technique','superset_group',
        'target_min_reps','target_max_reps','rest_seconds','scientific_binding_json'],
      where: 'id = ? AND session_id = ?', whereArgs: [exerciseId, sessionId]);
    if (exercises.isEmpty) return null;
    final exercise = Map<String,Object?>.of(exercises.single);
    // Preserve the v1 source fingerprint for ordinary historical workouts.
    if (exercise['scientific_binding_json'] == null) {
      exercise.remove('scientific_binding_json');
    }
    final sets = await db.query('exercise_sets',
      columns: ['id','position','weight','reps','is_completed','set_type','rir','rpe'],
      where: 'workout_exercise_id = ?', whereArgs: [exerciseId],
      orderBy: 'position ASC, id ASC');
    if (sets.isEmpty || sets.length > 100 ||
        sets.any((s) => s['id'] == '' || s['weight'] is! num ||
          !(s['weight'] as num).isFinite ||
          (s['rpe'] != null && (s['rpe'] is! num || !(s['rpe'] as num).isFinite)))) {
      return null;
    }
    final versions = await db.query('schedule_versions',
      columns: ['id','schedule_id','version_number','created_at','snapshot_json'],
      where: 'id = ? AND schedule_id = ?',
      whereArgs: [session['schedule_version_id'], session['schedule_id']]);
    final version = versions.isEmpty ? null : versions.single;
    final created = version == null ? null : DateTime.tryParse(version['created_at'] as String);
    final exact = created != null && !created.isAfter(start);
    var matches = false;
    if (exact) {
      try {
        final snapshot = StrictScientificJson.decode(version!['snapshot_json'] as String);
        if (snapshot is Map && snapshot['id'] == session['schedule_id'] &&
            snapshot['exercises'] is List && exercise['source_exercise_id'] != null) {
          final rows = (snapshot['exercises'] as List).where((r) =>
            r is Map && r['id'] == exercise['source_exercise_id']).toList();
          const fields = {
            'catalogId':'catalog_id', 'name':'name', 'equipment':'equipment',
            'movementPattern':'movement_pattern', 'technique':'technique',
            'targetMinReps':'target_min_reps', 'targetMaxReps':'target_max_reps',
            'restSeconds':'rest_seconds', 'supersetGroup':'superset_group',
          };
          if (rows.length == 1) {
            final row = rows.single as Map;
            matches = fields.entries.every((e) =>
              row.containsKey(e.key) && row[e.key] == exercise[e.value]);
          }
        }
      } on FormatException {
        // Old/incomplete snapshots remain recordable but not comparable.
      }
    }
    // Include the complete version snapshot in the digest, but never copy it
    // into the observation table or reveal it to a model.
    final fingerprint = _digest([session, exercise, sets, version]);
    return WorkoutObservationSource._(sessionId, exerciseId, fingerprint,
      session, exercise, sets, exact, matches);
  }

  static Map<String, Object?> _values(String raw) {
    final x = StrictScientificJson.decode(raw);
    const keys = {'setup_id','resistance_mode','unit','load_basis','rom','technique',
      'comparable','pain'};
    if (x is! Map || x.length != keys.length || !x.keys.every(keys.contains)) {
      _fail('explicit observation fields required');
    }
    final setup = x['setup_id'];
    final mode = x['resistance_mode'];
    final unit = x['unit'];
    final basis = x['load_basis'];
    if (setup is! String || setup.trim().isEmpty || setup.length > 256 ||
        !{'external','bodyweight','assisted','unknown'}.contains(mode) ||
        !{'kg','lb','none','unknown'}.contains(unit) ||
        !{'total','per_side','machine_display','not_applicable','unknown'}.contains(basis) ||
        (mode == 'bodyweight' && (unit != 'none' || basis != 'not_applicable')) ||
        (mode != 'bodyweight' && basis == 'not_applicable') ||
        (mode == 'unknown' && basis != 'unknown') ||
        ((mode == 'external' || mode == 'assisted') && !{'kg','lb','unknown'}.contains(unit)) ||
        (mode == 'unknown' && unit != 'unknown') ||
        !{'consistent','changed','unknown'}.contains(x['rom']) ||
        !{'consistent','changed','unknown'}.contains(x['technique']) ||
        !{'yes','no','unknown'}.contains(x['comparable']) ||
        !{'yes','no','unknown'}.contains(x['pain'])) {
      _fail('invalid observation values');
    }
    return {for (final k in keys) k: k == 'setup_id' ? setup.trim() : x[k]};
  }

  static Future<WorkoutObservation> _read(DatabaseExecutor db, String sessionId,
      String exerciseId, DateTime now) async {
    final source = await _source(db, sessionId, exerciseId, now);
    final rows = await db.query('scientific_workout_observations',
      where: 'session_id = ? AND exercise_id = ?', whereArgs: [sessionId, exerciseId]);
    if (rows.isEmpty) {
      return WorkoutObservation._(source == null ? 'source_missing' : 'not_recorded',
        0, source, null);
    }
    final r = rows.single;
    final revision = r['revision'] as int;
    if (source == null || source.fingerprint != r['source_fingerprint']) {
      return WorkoutObservation._('stale_source', revision, source, null);
    }
    try {
      return WorkoutObservation._('recorded', revision, source,
        _values(r['observation_json'] as String));
    } on FormatException {
      return WorkoutObservation._('invalid_record', revision, source, null);
    }
  }

  /// Validate record syntax without claiming the historical source exists.
  static void validateStoredValues(String raw) { _values(raw); }

  Future<WorkoutObservation> read(String sessionId, String exerciseId, {
    required DateTime now,
  }) => db.transaction((txn) => _read(txn, sessionId, exerciseId, now));

  /// No caller-supplied loads, sets, dates, scientific IDs or audit digest.
  /// A changed source must be reopened and explicitly reviewed again.
  Future<int> save(String sessionId, String exerciseId, String raw, {
    required String reviewedSourceFingerprint, required int expectedRevision,
    required DateTime now,
  }) async {
    final values = _values(raw);
    if (expectedRevision < 0 || expectedRevision >= 2147483647) {
      _fail('invalid revision');
    }
    return db.transaction((txn) async {
      final old = await _read(txn, sessionId, exerciseId, now);
      final source = old.source;
      if (source == null || source.fingerprint != reviewedSourceFingerprint) {
        throw StateError('workout changed or missing; reopen observation');
      }
      if (old.revision != expectedRevision) throw StateError('stale observation revision');
      final next = expectedRevision + 1;
      final data = <String, Object?>{
        'session_id': sessionId, 'exercise_id': exerciseId,
        'source_fingerprint': source.fingerprint,
        'observation_json': jsonEncode(values), 'revision': next,
        'updated_at': now.toUtc().toIso8601String(),
      };
      if (expectedRevision == 0) {
        await txn.insert('scientific_workout_observations', data);
      } else {
        final count = await txn.update('scientific_workout_observations', data,
          where: 'session_id = ? AND exercise_id = ? AND revision = ?',
          whereArgs: [sessionId, exerciseId, expectedRevision]);
        if (count != 1) throw StateError('stale observation revision');
      }
      return next;
    });
  }

  /// Conservative descriptive comparison, not AdaptiveProgression input.
  /// Both observations are reloaded atomically, never accepted from an LLM.
  Future<ObservationComparison> compare({
    required String earlierSession, required String earlierExercise,
    required String laterSession, required String laterExercise,
    required DateTime now,
  }) => db.transaction((txn) async {
    final a = await _read(txn, earlierSession, earlierExercise, now);
    final b = await _read(txn, laterSession, laterExercise, now);
    ObservationComparison blocked(String why) => ObservationComparison._('blocked', [why]);
    if (a.status != 'recorded' || b.status != 'recorded') {
      return blocked('missing or stale observations');
    }
    final x = a.source!, y = b.source!;
    final av = a.values!, bv = b.values!;
    if (av['pain'] != 'no' || bv['pain'] != 'no') {
      return blocked('pain reported or not explicitly excluded');
    }
    final first = DateTime.parse(x.session['end_time'] as String).toLocal();
    final last = DateTime.parse(y.session['end_time'] as String).toLocal();
    if (earlierSession == laterSession || !first.isBefore(last) ||
        first.toIso8601String().substring(0,10) == last.toIso8601String().substring(0,10) ||
        now.difference(last) > const Duration(days: 14) ||
        last.difference(first) > const Duration(days: 28)) {
      return blocked('distinct recent exposures required');
    }
    if (!x.exactVersionLink || !y.exactVersionLink ||
        !x.versionExerciseMatches || !y.versionExerciseMatches ||
        x.session['schedule_version_id'] != y.session['schedule_version_id'] ||
        x.session['schedule_id'] != y.session['schedule_id']) {
      return blocked('same exact legacy version required');
    }
    if (x.exercise['scientific_binding_json'] != null || y.exercise['scientific_binding_json'] != null ||
        (x.exercise['catalog_id'] as String? ?? '').startsWith('scientific-v013-') ||
        (y.exercise['catalog_id'] as String? ?? '').startsWith('scientific-v013-')) {
      return blocked('scientific activation and historical binding not verified');
    }
    for (final k in ['source_exercise_id','catalog_id','name','equipment',
      'movement_pattern','target_min_reps','target_max_reps','rest_seconds']) {
      if (x.exercise[k] != y.exercise[k]) return blocked('exercise identity or target changed');
    }
    if (x.exercise['source_exercise_id'] == null || x.exercise['source_exercise_id'] == '' ||
        x.exercise['catalog_id'] == null || x.exercise['catalog_id'] == '') {
      return blocked('explicit legacy exercise identities required');
    }
    for (final v in [av,bv]) {
      if (v['rom'] != 'consistent' || v['technique'] != 'consistent' ||
          v['comparable'] != 'yes' || v['resistance_mode'] != 'external' ||
          !{'kg','lb'}.contains(v['unit']) ||
          !{'total','per_side','machine_display'}.contains(v['load_basis'])) {
        return blocked('comparable external-load protocol required');
      }
    }
    if (av['setup_id'] != bv['setup_id'] || av['unit'] != bv['unit'] ||
        av['load_basis'] != bv['load_basis']) {
      return blocked('setup, unit or load convention changed');
    }
    List<Map<String,Object?>> normal(WorkoutObservationSource s) =>
        s.sets.where((r) => r['set_type'] == 'normal').toList();
    bool valid(WorkoutObservationSource s) =>
      s.exercise['technique'] == 'none' && s.exercise['superset_group'] == null &&
      s.sets.every((r) => {'normal','warmup'}.contains(r['set_type'])) &&
      normal(s).isNotEmpty && normal(s).every((r) =>
        r['is_completed'] == 1 && r['weight'] is num &&
        (r['weight'] as num) > 0 && (r['weight'] as num) <= 10000 &&
        r['reps'] is int && (r['reps'] as int) >= 1 && (r['reps'] as int) <= 100 &&
        r['rir'] is int && (r['rir'] as int) >= 0 && (r['rir'] as int) <= 10);
    if (!valid(x) || !valid(y)) return blocked('incomplete or nonstraight sets');
    final xs = normal(x), ys = normal(y);
    if (xs.length != ys.length ||
        [...xs,...ys].any((r) => r['weight'] != xs.first['weight'])) {
      return blocked('set count or load changed');
    }
    return ObservationComparison._('descriptive_only', const [],
      earlierReps: xs.map((r) => r['reps'] as int).toList(),
      laterReps: ys.map((r) => r['reps'] as int).toList(),
      earlierRir: xs.map((r) => r['rir'] as int).toList(),
      laterRir: ys.map((r) => r['rir'] as int).toList());
  });
}
