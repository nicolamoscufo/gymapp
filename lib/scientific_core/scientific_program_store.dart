import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:sqflite/sqflite.dart';

import '../exercise_catalog.dart';
import 'engine.dart';
import 'prescription_audit.dart';
import 'recovery_intelligence.dart';
import 'variant_registry.dart';

/// Staging only. No ordinary schedule or workout is created here. A reviewed
/// draft is not clinical clearance, variant approval, or permission to train.
class ScientificProgramReview {
  final String draftFingerprint;
  final String? expectedHead;
  final String reviewFingerprint;
  final String localDate;
  final String? restoreFrom;
  final String _manifest;
  final String _recoveryFingerprint;
  final List<String> activationBlockers;

  ScientificProgramReview._(this.draftFingerprint, this.expectedHead,
    this.reviewFingerprint, this.localDate, this.restoreFrom, this._manifest,
    this._recoveryFingerprint, List<String> blockers)
    : activationBlockers = List.unmodifiable(blockers);

  /// Fresh decoded copy: modifying display data cannot modify the review.
  List<dynamic> get sessions => jsonDecode(_manifest) as List<dynamic>;
  bool get canActivate => false;
}

class ScientificProgramRevision {
  final String id;
  final String? parentId;
  final String? restoredFrom;
  final String draftFingerprint;
  final String createdAt;
  final String manifestFingerprint;
  final String _manifest;
  const ScientificProgramRevision._(this.id, this.parentId, this.restoredFrom,
    this.draftFingerprint, this.createdAt, this.manifestFingerprint, this._manifest);
  List<dynamic> get sessions => jsonDecode(_manifest) as List<dynamic>;
  bool get canActivate => false;
}

class ScientificProgramStore {
  final Database db;
  final List<ExerciseCatalogEntry> _catalog;
  final DateTime Function()? clock;

  ScientificProgramStore(this.db, Iterable<ExerciseCatalogEntry> catalog, {this.clock})
    : _catalog = List.unmodifiable(catalog);

  DateTime _now() => clock?.call() ?? DateTime.now();
  static String _day(DateTime now) => now.toLocal().toIso8601String().substring(0,10);
  static String _hash(String domain, Object? data) =>
    sha256.convert(utf8.encode(jsonEncode([domain,data]))).toString();

  static Future<void> createSchema(DatabaseExecutor db) async {
    await db.execute("""
      CREATE TABLE scientific_program_revisions (
        sequence INTEGER PRIMARY KEY AUTOINCREMENT,
        id TEXT UNIQUE NOT NULL,
        parent_id TEXT,
        restored_from TEXT,
        draft_fingerprint TEXT NOT NULL REFERENCES scientific_drafts(fingerprint) ON DELETE RESTRICT,
        manifest_json TEXT NOT NULL,
        manifest_fingerprint TEXT NOT NULL CHECK(length(manifest_fingerprint) = 64),
        revision_fingerprint TEXT NOT NULL CHECK(length(revision_fingerprint) = 64),
        created_at TEXT NOT NULL,
        state TEXT NOT NULL CHECK(state = 'staged_review_required')
      )
    """);
  }

  static Future<String?> _head(DatabaseExecutor txn) async {
    final rows = await txn.query('scientific_program_revisions',
      columns: ['id'], orderBy:'sequence DESC', limit:1);
    return rows.isEmpty ? null : rows.single['id'] as String;
  }

  Future<String?> head() => _head(db);

  /// Point-in-time read for the advisory Coach. The current head, audited
  /// draft and recovery window come from one SQLite transaction. No writes
  /// or permission to activate are implied by this snapshot.
  Future<({ScientificProgramRevision? revision, PrescriptionAuditResult? audit,
      List<Map<String,Object>> checkins})> localReviewSnapshot(String date) {
    final end = DateTime.tryParse('${date}T00:00:00Z');
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}

  static Future<PrescriptionAuditResult> _draft(DatabaseExecutor txn, String digest) async {
    if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(digest)) {
      throw const FormatException('invalid draft fingerprint');
    }
    final rows = await txn.query('scientific_drafts',
      where:'fingerprint = ?',whereArgs:[digest]);
    if (rows.length != 1) throw StateError('draft missing');
    final raw = rows.single['canonical_json'] as String;
    final audit = const PrescriptionAudit().auditJson(raw);
    if (audit.fingerprint != digest || audit.inputSnapshot != raw ||
        rows.single['state'] != 'review_required') {
      throw StateError('draft integrity or audit changed');
    }
    return audit;
  }

  /// No default external load, progression step, weekday or deload schedule.
  /// Preserve the complete audited dose and exact proposed variant definition.
  String _manifest(PrescriptionAuditResult audit) {
    final registry = ScientificVariantRegistry(_catalog);
    final plan = (jsonDecode(audit.inputSnapshot!) as Map)['plan'] as List;
    final days = <Object>[];
    for (var day = 0; day < plan.length; day++) {
      final rows = <Object>[];
      final session = plan[day] as List;
      for (var i = 0; i < session.length; i++) {
        final row = session[i] as Map;
        final id = row['exercise'] as String;
        final variant = registry.byCatalogId('$scientificVariantNamespace$id');
        if (variant == null) throw StateError('scientific variant collision or missing definition');
        rows.add({
          'row':i, 'scientific_id':id, 'catalog_id':variant.catalogId,
          'variant_fingerprint':variant.fingerprint,
          'definition':variant.definition,
          'name':variant.name, 'pattern':variant.pattern,
          'equipment':variant.exercise.equipment.toList()..sort(),
          'unilateral':variant.exercise.unilateral,
          'sets':row['sets'], 'reps':row['reps'], 'target_rir':row['rir'],
          'rest_seconds':row['rest'], 'technique':row['technique'],
          'evidence':row['evidence'], 'prescribed_load':null,
        });
      }
      days.add({'day':day,'estimated_minutes':audit.minutes[day], 'rows':rows});
    }
    return jsonEncode(days);
  }

  /// Match the existing builder recovery policy, with revisions for every day
  /// included in the review. Read in the same transaction as the journal write.
  static Future<String> _recovery(DatabaseExecutor txn, PrescriptionAuditResult audit,
      String date) async {
    final start = DateTime.parse('${date}T00:00:00Z').subtract(const Duration(days:6))
      .toIso8601String().substring(0,10);
    final rows = await txn.query('scientific_daily_checkins',
      where:'date BETWEEN ? AND ?',whereArgs:[start,date],orderBy:'date ASC');
    if (rows.isEmpty || rows.last['date'] != date) {
      throw StateError('current daily check-in required');
    }
    if (rows.any((r) => r['pain'] != 0 || r['concerning_symptoms'] != 0)) {
      throw StateError('pain or concerning symptoms recorded');
    }
    final p = (jsonDecode(audit.inputSnapshot!) as Map)['profile'] as Map;
    if (rows.length == 7) {
      final profile = ScientificProfile(
        adult:p['adult'] as bool,healthClear:p['health_clear'] as bool,
        acutePain:p['acute_pain'] as bool,experience:p['experience'] as String,
        days:p['days'] as int,minutes:p['minutes'] as int,
        equipment:Set<String>.from(p['equipment'] as List),
        excluded:Set<String>.from(p['excluded'] as List),recovery:p['recovery'] as String,
      );
      final logs = [
        for (final r in rows) {
          'date':r['date'], 'pain':r['pain'] == 1,
          'concerning_symptoms':r['concerning_symptoms'] == 1,
          for (final k in ['sleep_quality','readiness','stress','soreness']) k:r[k],
        },
      ];
      if (const RecoveryIntelligence().review(profile, logs,asOf:date).decision !=
          'no_persistent_flag_detected') {
        throw StateError('recovery requires review');
      }
    }
    return _hash('gymapp-program-recovery:v1', rows);
  }

  Future<ScientificProgramRevision> _read(DatabaseExecutor txn,String id) async {
    final records = await txn.query('scientific_program_revisions',
      where:'id = ?',whereArgs:[id]);
    if (records.length != 1) throw StateError('revision missing');
    final r = records.single;
    final raw = r['manifest_json'] as String;
    final draft = r['draft_fingerprint'] as String;
    final audit = await _draft(txn,draft);
    final expected = _hash('gymapp-program-revision:v1', [
      id, r['parent_id'], r['restored_from'], draft,
      r['manifest_fingerprint'], r['created_at'], r['state'],
    ]);
    if (r['revision_fingerprint'] != expected ||
        r['state'] != 'staged_review_required' ||
        r['manifest_fingerprint'] != _hash('gymapp-program-manifest:v1',raw) ||
        raw != _manifest(audit)) {
      throw StateError('revision or variant integrity changed');
    }
    final previous = await txn.query('scientific_program_revisions',
      columns:['id'], where:'sequence < ?', whereArgs:[r['sequence']],
      orderBy:'sequence DESC',limit:1);
    if (r['parent_id'] != (previous.isEmpty ? null : previous.single['id'])) {
      throw StateError('revision parent lineage changed');
    }
    if (r['restored_from'] != null) {
      final restored = await txn.query('scientific_program_revisions',
        columns:['draft_fingerprint','manifest_fingerprint'],
        where:'id = ? AND sequence < ?',whereArgs:[r['restored_from'],r['sequence']]);
      if (restored.length != 1 || restored.single['draft_fingerprint'] != draft ||
          restored.single['manifest_fingerprint'] != r['manifest_fingerprint']) {
        throw StateError('rollback lineage changed');
      }
    }
    return ScientificProgramRevision._(id,r['parent_id'] as String?,
      r['restored_from'] as String?,draft,r['created_at'] as String,
      r['manifest_fingerprint'] as String,raw);
  }

  /// Transaction-aware validation for scientific backup restore. Does not write.
  Future<void> validateJournal(DatabaseExecutor txn) async {
    final rows = await txn.query('scientific_program_revisions', columns:['id'], orderBy:'sequence ASC');
    for (final row in rows) {
      await _read(txn,row['id'] as String);
    }
  }

  Future<ScientificProgramRevision> read(String id) =>
    db.transaction((txn)=>_read(txn,id));

  Future<List<Map<String,Object?>>> history() => db.query(
    'scientific_program_revisions',
    columns:['id','parent_id','restored_from','draft_fingerprint','created_at','state'],
    orderBy:'sequence DESC',
  );

  Future<ScientificProgramReview> _prepare(DatabaseExecutor txn,String digest,
      String? restoreFrom,DateTime now) async {
    final parent = await _head(txn);
    if (parent != null) await _read(txn,parent);
    final audit = await _draft(txn,digest);
    final manifest = _manifest(audit);
    if (restoreFrom != null) {
      final old = await _read(txn,restoreFrom);
      if (old.draftFingerprint != digest || old._manifest != manifest ||
          old.id == parent) {
        throw StateError('invalid or unchanged rollback target');
      }
    }
    final date = _day(now);
    final recovery = await _recovery(txn,audit,date);
    final fingerprint = _hash('gymapp-program-review:v1',
      [digest,parent,restoreFrom,date,recovery,manifest]);
    return ScientificProgramReview._(digest,parent,fingerprint,date,restoreFrom,
      manifest,recovery,[
        'independent_variant_approval_missing',
        'current_screening_and_exact_setup_confirmation_required',
        'native_schedule_binding_not_implemented',
        'initial_load_and_weekday_agreement_required',
      ]);
  }

  Future<ScientificProgramReview> prepare(String digest) =>
    db.transaction((txn)=>_prepare(txn,digest,null,_now()));

  Future<ScientificProgramReview> prepareRollback(String revisionId) =>
    db.transaction((txn) async {
      final old = await _read(txn,revisionId);
      return _prepare(txn,old.draftFingerprint,revisionId,_now());
    });

  /// CAS against the reviewed head, check-in window and complete projection.
  /// Appends one immutable revision; rollback appends, never deletes history.
  /// No calls from Gemma. No write to ordinary schedules or workouts.
  Future<ScientificProgramRevision> stage(ScientificProgramReview review,{
    required String confirmedReviewFingerprint,
  }) async {
    if (confirmedReviewFingerprint != review.reviewFingerprint) {
      throw const FormatException('explicit review fingerprint mismatch');
    }
    return db.transaction((txn) async {
      final now = _now();
      final current = await _prepare(txn,review.draftFingerprint,review.restoreFrom,now);
      if (current.expectedHead != review.expectedHead ||
          current.reviewFingerprint != review.reviewFingerprint ||
          current._recoveryFingerprint != review._recoveryFingerprint ||
          current._manifest != review._manifest || _day(_now()) != review.localDate) {
        throw StateError('stale program review; prepare again');
      }
      final rng = Random.secure();
      final id = 'scientific-program-${List.generate(16, (_) => rng.nextInt(256).toRadixString(16).padLeft(2,'0')).join()}';
      final manifestDigest = _hash('gymapp-program-manifest:v1',current._manifest);
      final createdAt = now.toUtc().toIso8601String();
      const state = 'staged_review_required';
      final revisionDigest = _hash('gymapp-program-revision:v1', [
        id, current.expectedHead, current.restoreFrom, current.draftFingerprint,
        manifestDigest, createdAt, state,
      ]);
      await txn.insert('scientific_program_revisions',{
        'id':id,'parent_id':current.expectedHead,'restored_from':current.restoreFrom,
        'draft_fingerprint':current.draftFingerprint,
        'manifest_json':current._manifest,'manifest_fingerprint':manifestDigest,
        'revision_fingerprint':revisionDigest, 'created_at':createdAt,'state':state,
      });
      // A failure in post-insert validation aborts the same transaction.
      return _read(txn,id);
    });
  }

  /// Explicitly unavailable in this build. No test-only approval bypass.
  Future<void> activate(String id) async {
    await read(id);
    throw UnsupportedError('Scientific activation is not approved in this build');
  }
}
).hasMatch(date) ||
        end == null || end.year < 1 ||
        end.toIso8601String().substring(0,10) != date) {
      throw const FormatException('invalid local review date');
    }
    final start = end.subtract(const Duration(days:6))
        .toIso8601String().substring(0,10);
    return db.transaction((txn) async {
      final head = await _head(txn);
      final revision = head == null ? null : await _read(txn,head);
      final audit = revision == null ? null :
          await _draft(txn,revision.draftFingerprint);
      final rows = await txn.query('scientific_daily_checkins',
          where:'date BETWEEN ? AND ?',whereArgs:[start,date],orderBy:'date ASC');
      final checkins = <Map<String,Object>>[];
      for (final row in rows) {
        if (![0,1].contains(row['pain']) ||
            ![0,1].contains(row['concerning_symptoms'])) {
          throw StateError('invalid stored symptom flags');
        }
        checkins.add({
          'date':row['date'] as String,
          'pain':row['pain'] == 1,
          'concerning_symptoms':row['concerning_symptoms'] == 1,
          for (final k in ['sleep_quality','readiness','stress','soreness'])
            k:row[k] as int,
        });
      }
      return (revision:revision,audit:audit,checkins:checkins);
    });
  }


  static Future<PrescriptionAuditResult> _draft(DatabaseExecutor txn, String digest) async {
    if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(digest)) {
      throw const FormatException('invalid draft fingerprint');
    }
    final rows = await txn.query('scientific_drafts',
      where:'fingerprint = ?',whereArgs:[digest]);
    if (rows.length != 1) throw StateError('draft missing');
    final raw = rows.single['canonical_json'] as String;
    final audit = const PrescriptionAudit().auditJson(raw);
    if (audit.fingerprint != digest || audit.inputSnapshot != raw ||
        rows.single['state'] != 'review_required') {
      throw StateError('draft integrity or audit changed');
    }
    return audit;
  }

  /// No default external load, progression step, weekday or deload schedule.
  /// Preserve the complete audited dose and exact proposed variant definition.
  String _manifest(PrescriptionAuditResult audit) {
    final registry = ScientificVariantRegistry(_catalog);
    final plan = (jsonDecode(audit.inputSnapshot!) as Map)['plan'] as List;
    final days = <Object>[];
    for (var day = 0; day < plan.length; day++) {
      final rows = <Object>[];
      final session = plan[day] as List;
      for (var i = 0; i < session.length; i++) {
        final row = session[i] as Map;
        final id = row['exercise'] as String;
        final variant = registry.byCatalogId('$scientificVariantNamespace$id');
        if (variant == null) throw StateError('scientific variant collision or missing definition');
        rows.add({
          'row':i, 'scientific_id':id, 'catalog_id':variant.catalogId,
          'variant_fingerprint':variant.fingerprint,
          'definition':variant.definition,
          'name':variant.name, 'pattern':variant.pattern,
          'equipment':variant.exercise.equipment.toList()..sort(),
          'unilateral':variant.exercise.unilateral,
          'sets':row['sets'], 'reps':row['reps'], 'target_rir':row['rir'],
          'rest_seconds':row['rest'], 'technique':row['technique'],
          'evidence':row['evidence'], 'prescribed_load':null,
        });
      }
      days.add({'day':day,'estimated_minutes':audit.minutes[day], 'rows':rows});
    }
    return jsonEncode(days);
  }

  /// Match the existing builder recovery policy, with revisions for every day
  /// included in the review. Read in the same transaction as the journal write.
  static Future<String> _recovery(DatabaseExecutor txn, PrescriptionAuditResult audit,
      String date) async {
    final start = DateTime.parse('${date}T00:00:00Z').subtract(const Duration(days:6))
      .toIso8601String().substring(0,10);
    final rows = await txn.query('scientific_daily_checkins',
      where:'date BETWEEN ? AND ?',whereArgs:[start,date],orderBy:'date ASC');
    if (rows.isEmpty || rows.last['date'] != date) {
      throw StateError('current daily check-in required');
    }
    if (rows.any((r) => r['pain'] != 0 || r['concerning_symptoms'] != 0)) {
      throw StateError('pain or concerning symptoms recorded');
    }
    final p = (jsonDecode(audit.inputSnapshot!) as Map)['profile'] as Map;
    if (rows.length == 7) {
      final profile = ScientificProfile(
        adult:p['adult'] as bool,healthClear:p['health_clear'] as bool,
        acutePain:p['acute_pain'] as bool,experience:p['experience'] as String,
        days:p['days'] as int,minutes:p['minutes'] as int,
        equipment:Set<String>.from(p['equipment'] as List),
        excluded:Set<String>.from(p['excluded'] as List),recovery:p['recovery'] as String,
      );
      final logs = [
        for (final r in rows) {
          'date':r['date'], 'pain':r['pain'] == 1,
          'concerning_symptoms':r['concerning_symptoms'] == 1,
          for (final k in ['sleep_quality','readiness','stress','soreness']) k:r[k],
        },
      ];
      if (const RecoveryIntelligence().review(profile, logs,asOf:date).decision !=
          'no_persistent_flag_detected') {
        throw StateError('recovery requires review');
      }
    }
    return _hash('gymapp-program-recovery:v1', rows);
  }

  Future<ScientificProgramRevision> _read(DatabaseExecutor txn,String id) async {
    final records = await txn.query('scientific_program_revisions',
      where:'id = ?',whereArgs:[id]);
    if (records.length != 1) throw StateError('revision missing');
    final r = records.single;
    final raw = r['manifest_json'] as String;
    final draft = r['draft_fingerprint'] as String;
    final audit = await _draft(txn,draft);
    final expected = _hash('gymapp-program-revision:v1', [
      id, r['parent_id'], r['restored_from'], draft,
      r['manifest_fingerprint'], r['created_at'], r['state'],
    ]);
    if (r['revision_fingerprint'] != expected ||
        r['state'] != 'staged_review_required' ||
        r['manifest_fingerprint'] != _hash('gymapp-program-manifest:v1',raw) ||
        raw != _manifest(audit)) {
      throw StateError('revision or variant integrity changed');
    }
    final previous = await txn.query('scientific_program_revisions',
      columns:['id'], where:'sequence < ?', whereArgs:[r['sequence']],
      orderBy:'sequence DESC',limit:1);
    if (r['parent_id'] != (previous.isEmpty ? null : previous.single['id'])) {
      throw StateError('revision parent lineage changed');
    }
    if (r['restored_from'] != null) {
      final restored = await txn.query('scientific_program_revisions',
        columns:['draft_fingerprint','manifest_fingerprint'],
        where:'id = ? AND sequence < ?',whereArgs:[r['restored_from'],r['sequence']]);
      if (restored.length != 1 || restored.single['draft_fingerprint'] != draft ||
          restored.single['manifest_fingerprint'] != r['manifest_fingerprint']) {
        throw StateError('rollback lineage changed');
      }
    }
    return ScientificProgramRevision._(id,r['parent_id'] as String?,
      r['restored_from'] as String?,draft,r['created_at'] as String,
      r['manifest_fingerprint'] as String,raw);
  }

  /// Transaction-aware validation for scientific backup restore. Does not write.
  Future<void> validateJournal(DatabaseExecutor txn) async {
    final rows = await txn.query('scientific_program_revisions', columns:['id'], orderBy:'sequence ASC');
    for (final row in rows) {
      await _read(txn,row['id'] as String);
    }
  }

  Future<ScientificProgramRevision> read(String id) =>
    db.transaction((txn)=>_read(txn,id));

  Future<List<Map<String,Object?>>> history() => db.query(
    'scientific_program_revisions',
    columns:['id','parent_id','restored_from','draft_fingerprint','created_at','state'],
    orderBy:'sequence DESC',
  );

  Future<ScientificProgramReview> _prepare(DatabaseExecutor txn,String digest,
      String? restoreFrom,DateTime now) async {
    final parent = await _head(txn);
    if (parent != null) await _read(txn,parent);
    final audit = await _draft(txn,digest);
    final manifest = _manifest(audit);
    if (restoreFrom != null) {
      final old = await _read(txn,restoreFrom);
      if (old.draftFingerprint != digest || old._manifest != manifest ||
          old.id == parent) {
        throw StateError('invalid or unchanged rollback target');
      }
    }
    final date = _day(now);
    final recovery = await _recovery(txn,audit,date);
    final fingerprint = _hash('gymapp-program-review:v1',
      [digest,parent,restoreFrom,date,recovery,manifest]);
    return ScientificProgramReview._(digest,parent,fingerprint,date,restoreFrom,
      manifest,recovery,[
        'independent_variant_approval_missing',
        'current_screening_and_exact_setup_confirmation_required',
        'native_schedule_binding_not_implemented',
        'initial_load_and_weekday_agreement_required',
      ]);
  }

  Future<ScientificProgramReview> prepare(String digest) =>
    db.transaction((txn)=>_prepare(txn,digest,null,_now()));

  Future<ScientificProgramReview> prepareRollback(String revisionId) =>
    db.transaction((txn) async {
      final old = await _read(txn,revisionId);
      return _prepare(txn,old.draftFingerprint,revisionId,_now());
    });

  /// CAS against the reviewed head, check-in window and complete projection.
  /// Appends one immutable revision; rollback appends, never deletes history.
  /// No calls from Gemma. No write to ordinary schedules or workouts.
  Future<ScientificProgramRevision> stage(ScientificProgramReview review,{
    required String confirmedReviewFingerprint,
  }) async {
    if (confirmedReviewFingerprint != review.reviewFingerprint) {
      throw const FormatException('explicit review fingerprint mismatch');
    }
    return db.transaction((txn) async {
      final now = _now();
      final current = await _prepare(txn,review.draftFingerprint,review.restoreFrom,now);
      if (current.expectedHead != review.expectedHead ||
          current.reviewFingerprint != review.reviewFingerprint ||
          current._recoveryFingerprint != review._recoveryFingerprint ||
          current._manifest != review._manifest || _day(_now()) != review.localDate) {
        throw StateError('stale program review; prepare again');
      }
      final rng = Random.secure();
      final id = 'scientific-program-${List.generate(16, (_) => rng.nextInt(256).toRadixString(16).padLeft(2,'0')).join()}';
      final manifestDigest = _hash('gymapp-program-manifest:v1',current._manifest);
      final createdAt = now.toUtc().toIso8601String();
      const state = 'staged_review_required';
      final revisionDigest = _hash('gymapp-program-revision:v1', [
        id, current.expectedHead, current.restoreFrom, current.draftFingerprint,
        manifestDigest, createdAt, state,
      ]);
      await txn.insert('scientific_program_revisions',{
        'id':id,'parent_id':current.expectedHead,'restored_from':current.restoreFrom,
        'draft_fingerprint':current.draftFingerprint,
        'manifest_json':current._manifest,'manifest_fingerprint':manifestDigest,
        'revision_fingerprint':revisionDigest, 'created_at':createdAt,'state':state,
      });
      // A failure in post-insert validation aborts the same transaction.
      return _read(txn,id);
    });
  }

  /// Explicitly unavailable in this build. No test-only approval bypass.
  Future<void> activate(String id) async {
    await read(id);
    throw UnsupportedError('Scientific activation is not approved in this build');
  }
}
