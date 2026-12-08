import 'package:sqflite/sqflite.dart';

import '../exercise_catalog.dart';
import 'integrity.dart';
import 'scientific_program_store.dart';
import 'prescription_audit.dart';
import 'workout_observation_store.dart';

/// Additive schema v4. No foreign keys into mutable legacy tables:
/// legacy replaceScheduleState deletes and reinserts version rows.
/// Drafts are deliberately not activated, and never authenticate consent.
class ScientificPersistence {
  final Database db;
  const ScientificPersistence(this.db);

  WorkoutObservationStore get observations => WorkoutObservationStore(db);

  ScientificProgramStore programs(Iterable<ExerciseCatalogEntry> catalog) =>
      ScientificProgramStore(db, catalog);

  static Future<void> createSchema(DatabaseExecutor db) async {
    await db.execute("""
      CREATE TABLE scientific_drafts (
        fingerprint TEXT PRIMARY KEY NOT NULL CHECK(length(fingerprint) = 64),
        canonical_json TEXT NOT NULL,
        created_at TEXT NOT NULL,
        state TEXT NOT NULL CHECK(state = 'review_required')
      )
    """);
    await db.execute("""
      CREATE TABLE scientific_daily_checkins (
        date TEXT PRIMARY KEY NOT NULL,
        revision INTEGER NOT NULL CHECK(revision >= 1),
        pain INTEGER NOT NULL CHECK(pain IN (0,1)),
        concerning_symptoms INTEGER NOT NULL CHECK(concerning_symptoms IN (0,1)),
        sleep_quality INTEGER NOT NULL CHECK(sleep_quality BETWEEN 1 AND 5),
        readiness INTEGER NOT NULL CHECK(readiness BETWEEN 1 AND 5),
        stress INTEGER NOT NULL CHECK(stress BETWEEN 1 AND 5),
        soreness INTEGER NOT NULL CHECK(soreness BETWEEN 1 AND 5),
        updated_at TEXT NOT NULL
      )
    """);
  }

  static DateTime _date(String text) {
    final d = DateTime.tryParse('${text}T00:00:00Z');
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(text) ||
        d == null || d.year < 1 ||
        d.toIso8601String().substring(0, 10) != text) {
      throw const FormatException('invalid calendar date');
    }
    return d;
  }

  /// Strict ingress, independent audit, atomic idempotent insert.
  /// Only invoke from an explicit local user action, not an LLM tool.
  Future<String> saveDraft(String raw, {required String reviewedFingerprint,
      required DateTime now}) async {
    final report = const PrescriptionAudit().auditJson(raw);
    final canonical = report.inputSnapshot;
    final digest = report.fingerprint;
    if (canonical == null || digest == null ||
        reviewedFingerprint != digest) {
      throw const FormatException('draft audit or reviewed fingerprint mismatch');
    }
    await db.transaction((txn) async {
      final existing = await txn.query('scientific_drafts',
          where: 'fingerprint = ?', whereArgs: [digest]);
      if (existing.isNotEmpty) {
        if (existing.single['canonical_json'] != canonical ||
            existing.single['state'] != 'review_required') {
          throw StateError('stored draft integrity mismatch');
        }
        return;
      }
      await txn.insert('scientific_drafts', {
        'fingerprint': digest, 'canonical_json': canonical,
        'created_at': now.toUtc().toIso8601String(), 'state': 'review_required',
      });
    });
    return digest;
  }

  /// Re-audit on every retrieval; stale or corrupted data is not usable.
  Future<PrescriptionAuditResult?> loadDraft(String digest) async {
    if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(digest)) {
      throw const FormatException('invalid fingerprint');
    }
    final rows = await db.query('scientific_drafts',
        where: 'fingerprint = ?', whereArgs: [digest]);
    if (rows.isEmpty) return null;
    final raw = rows.single['canonical_json'] as String;
    final report = const PrescriptionAudit().auditJson(raw);
    if (report.fingerprint != digest ||
        report.inputSnapshot != raw ||
        rows.single['state'] != 'review_required') {
      throw StateError('stored draft requires integrity review');
    }
    return report;
  }

  /// Metadata only, no screening or prescription contents.
  Future<List<Map<String, Object?>>> listDrafts() => db.query(
    'scientific_drafts', columns: ['fingerprint', 'created_at', 'state'],
    orderBy: 'created_at DESC, fingerprint ASC',
  );

  Future<void> deleteDraft(String digest) async {
    await db.delete('scientific_drafts',
      where: 'fingerprint = ?', whereArgs: [digest]);
  }

  /// Local calendar date chosen by caller; no backdating or future entry.
  /// Explicit revision prevents overwriting a concurrently edited check-in.
  /// Revisions are optimistic concurrency guards, not historical attestations.
  Future<int> saveDailyCheckin(String raw, {
    required String localToday, required int expectedRevision,
    required DateTime now,
  }) async {
    _date(localToday);
    if (localToday != now.toLocal().toIso8601String().substring(0, 10)) {
      throw const FormatException('check-in date differs from local clock');
    }
    final x = StrictScientificJson.decode(raw);
    const fields = {'date', 'pain', 'concerning_symptoms', 'sleep_quality',
      'readiness', 'stress', 'soreness'};
    if (x is! Map || x.length != fields.length ||
        !x.keys.every(fields.contains) || x['date'] != localToday ||
        x['pain'] is! bool || x['concerning_symptoms'] is! bool ||
        expectedRevision < 0 || expectedRevision >= 2147483647) {
      throw const FormatException('complete current daily check-in required');
    }
    for (final k in ['sleep_quality', 'readiness', 'stress', 'soreness']) {
      final v = x[k];
      if (v is! int || v < 1 || v > 5) {
        throw const FormatException('invalid ordinal rating');
      }
    }
    final next = expectedRevision + 1;
    final record = <String, Object?>{
      'date': localToday, 'revision': next,
      'pain': x['pain'] == true ? 1 : 0,
      'concerning_symptoms': x['concerning_symptoms'] == true ? 1 : 0,
      for (final k in ['sleep_quality', 'readiness', 'stress', 'soreness']) k: x[k],
      'updated_at': now.toUtc().toIso8601String(),
    };
    return db.transaction((txn) async {
      final rows = await txn.query('scientific_daily_checkins',
          columns: ['revision'], where: 'date = ?', whereArgs: [localToday]);
      final current = rows.isEmpty ? 0 : rows.single['revision'] as int;
      if (current != expectedRevision) throw StateError('stale check-in revision');
      if (current == 0) {
        await txn.insert('scientific_daily_checkins', record);
      } else {
        final count = await txn.update('scientific_daily_checkins', record,
          where: 'date = ? AND revision = ?', whereArgs: [localToday, current]);
        if (count != 1) throw StateError('stale check-in revision');
      }
      return next;
    });
  }

  /// Read values and revision together for safe editing.
  Future<({int revision, Map<String, Object>? values})> loadDailyCheckin(String date) async {
    _date(date);
    final rows = await db.query('scientific_daily_checkins',
      where: 'date = ?', whereArgs: [date]);
    if (rows.isEmpty) return (revision: 0, values: null);
    final r = rows.single;
    return (revision: r['revision'] as int, values: {
      'date': r['date'] as String,
      'pain': r['pain'] == 1,
      'concerning_symptoms': r['concerning_symptoms'] == 1,
      for (final k in ['sleep_quality', 'readiness', 'stress', 'soreness'])
        k: r[k] as int,
    });
  }

  Future<int> dailyRevision(String date) async {
    _date(date);
    final rows = await db.query('scientific_daily_checkins',
      columns: ['revision'], where: 'date = ?', whereArgs: [date]);
    return rows.isEmpty ? 0 : rows.single['revision'] as int;
  }

  /// No synthesized missing days. Explicit screen flags are retained.
  Future<List<Map<String, Object>>> recoveryWindow(String localToday) async {
    final end = _date(localToday);
    final start = end.subtract(const Duration(days: 6))
        .toIso8601String().substring(0, 10);
    final rows = await db.query('scientific_daily_checkins',
      where: 'date BETWEEN ? AND ?', whereArgs: [start, localToday],
      orderBy: 'date ASC');
    return [
      for (final r in rows) {
        'date': r['date'] as String,
        'pain': r['pain'] == 1,
        'concerning_symptoms': r['concerning_symptoms'] == 1,
        for (final k in ['sleep_quality', 'readiness', 'stress', 'soreness'])
          k: r[k] as int,
      },
    ];
  }

  /// Explicit user-requested deletion; legacy application data untouched.
  Future<void> clearScientificData() async {
    await db.transaction((txn) async {
      await txn.delete('scientific_program_revisions');
      await txn.delete('scientific_drafts');
      await txn.delete('scientific_daily_checkins');
      await txn.delete('scientific_workout_observations');
    });
  }
}
