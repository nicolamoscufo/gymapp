import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gymapp/local_sqlite_store.dart';
import 'package:gymapp/models/schedule.dart';
import 'package:gymapp/scientific_core/prescription_audit.dart';
import 'package:gymapp/scientific_core/scientific_persistence.dart';
import 'package:gymapp/scientific_core/scientific_local_review.dart';
import 'package:gymapp/scientific_core/scientific_program_store.dart';
import 'package:gymapp/scientific_core/workout_observation_store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'scientific_prescription_audit_test.dart' as fixture;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  late LocalSqliteStore db;
  late ScientificPersistence storage;
  late ScientificProgramStore programs;
  late DateTime now;
  late String digest;

  Future<String> draft({int rir = 3}) async {
    final x = fixture.fixture();
    x['plan'][0][0]['rir'] = rir;
    final raw = jsonEncode(x);
    final checked = const PrescriptionAudit().auditJson(raw);
    expect(checked.fingerprint,isNotNull,reason:checked.issues.join('; '));
    return storage.saveDraft(raw,reviewedFingerprint:checked.fingerprint!,now:now);
  }

  Future<void> checkin({bool pain = false,int revision = 0}) async {
    final date = now.toIso8601String().substring(0,10);
    await storage.saveDailyCheckin(jsonEncode({
      'date':date,'pain':pain,'concerning_symptoms':false,
      'sleep_quality':4,'readiness':4,'stress':2,'soreness':2,
    }),localToday:date,expectedRevision:revision,now:now);
  }

  Future<ScientificProgramRevision> stage(String d) async {
    final r = await programs.prepare(d);
    return programs.stage(r,confirmedReviewFingerprint:r.reviewFingerprint);
  }

  setUp(() async {
    now = DateTime(2026,12,8,12);
    db = LocalSqliteStore(factoryOverride:databaseFactoryFfi,
      databasePath:inMemoryDatabasePath);
    storage = await db.scientific;
    programs = ScientificProgramStore(storage.db,[],clock:()=>now);
    digest = await draft();
    await checkin();
  });
  tearDown(()=>db.close());

  test('staging preserves exact dose and variant identity but no native schedule', () async {
    final review = await programs.prepare(digest);
    expect(review.canActivate,isFalse);
    expect(review.activationBlockers,contains('independent_variant_approval_missing'));
    expect(await programs.head(),isNull);
    final original = review.sessions;
    final r = await programs.stage(review,confirmedReviewFingerprint:review.reviewFingerprint);
    expect(r.sessions,original);
    expect(r.parentId,isNull);
    expect(r.canActivate,isFalse);
    final row = r.sessions.first['rows'][0] as Map;
    expect(row['target_rir'],3);
    expect(row['prescribed_load'],isNull);
    expect(row['catalog_id'],startsWith('scientific-v013-'));
    expect(row['variant_fingerprint'],hasLength(64));
    expect(await programs.head(),r.id);
    expect((await programs.read(r.id)).manifestFingerprint,r.manifestFingerprint);
    expect(await db.loadSchedules(),isEmpty);
    expect(await db.loadScheduleVersions(),isEmpty);
    await expectLater(programs.activate(r.id),throwsUnsupportedError);
  });

  test('review display is a fresh copy; wrong confirmation writes nothing', () async {
    final r = await programs.prepare(digest);
    r.sessions.clear();
    expect(r.sessions,isNotEmpty);
    await expectLater(programs.stage(r,confirmedReviewFingerprint:'wrong'),throwsFormatException);
    expect(await programs.history(),isEmpty);
  });

  test('compare-and-swap rejects duplicate or concurrent stale review', () async {
    final a = await programs.prepare(digest);
    final b = await programs.prepare(digest);
    await programs.stage(a,confirmedReviewFingerprint:a.reviewFingerprint);
    await expectLater(programs.stage(b,confirmedReviewFingerprint:b.reviewFingerprint),throwsStateError);
    expect(await programs.history(),hasLength(1));
  });

  test('rollback appends a new revision and retains both previous revisions', () async {
    final a = await stage(digest);
    final other = await draft(rir:4);
    final b = await stage(other);
    expect(b.parentId,a.id);
    final review = await programs.prepareRollback(a.id);
    final c = await programs.stage(review,confirmedReviewFingerprint:review.reviewFingerprint);
    expect(c.parentId,b.id);
    expect(c.restoredFrom,a.id);
    expect(c.id,isNot(a.id));
    expect(c.sessions,a.sessions);
    expect(c.draftFingerprint,digest);
    expect(await programs.history(),hasLength(3));
    expect(await programs.head(),c.id);
    await expectLater(programs.prepareRollback(c.id),throwsStateError);
  });

  test('changed check-in revision invalidates review even with unchanged values', () async {
    final r = await programs.prepare(digest);
    await checkin(revision:1);
    await expectLater(programs.stage(r,confirmedReviewFingerprint:r.reviewFingerprint),throwsStateError);
    expect(await programs.history(),isEmpty);
  });

  test('recorded pain blocks staging', () async {
    final r = await programs.prepare(digest);
    await checkin(pain:true,revision:1);
    await expectLater(programs.stage(r,confirmedReviewFingerprint:r.reviewFingerprint),throwsStateError);
    await expectLater(programs.prepare(digest),throwsStateError);
  });

  test('local date change invalidates review', () async {
    final r = await programs.prepare(digest);
    now = now.add(const Duration(days:1));
    await checkin();
    await expectLater(programs.stage(r,confirmedReviewFingerprint:r.reviewFingerprint),throwsStateError);
    expect(await programs.history(),isEmpty);
  });

  test('deleted draft cannot be staged', () async {
    final r = await programs.prepare(digest);
    await storage.deleteDraft(digest);
    await expectLater(programs.stage(r,confirmedReviewFingerprint:r.reviewFingerprint),throwsStateError);
    expect(await programs.history(),isEmpty);
  });

  test('tampered stored projection cannot be restored or activated', () async {
    final a = await stage(digest);
    await storage.db.update('scientific_program_revisions',{'manifest_json':'[]'},
      where:'id = ?',whereArgs:[a.id]);
    await expectLater(programs.read(a.id),throwsStateError);
    await expectLater(programs.prepareRollback(a.id),throwsStateError);
    await expectLater(programs.activate(a.id),throwsStateError);
  });

  test('tampered metadata and corrupt head prevent additional revision', () async {
    final a = await stage(digest);
    await storage.db.update('scientific_program_revisions',{'parent_id':'fake'},
      where:'id = ?',whereArgs:[a.id]);
    await expectLater(programs.read(a.id),throwsStateError);
    await expectLater(programs.prepare(digest),throwsStateError);
    expect(await programs.history(),hasLength(1));
  });

  test('deleted predecessor breaks revision lineage', () async {
    final a = await stage(digest);
    final b = await stage(await draft(rir:4));
    await storage.db.delete('scientific_program_revisions',
      where:'id = ?',whereArgs:[a.id]);
    await expectLater(programs.read(b.id),throwsStateError);
    await expectLater(programs.prepare(digest),throwsStateError);
  });

  test('missing current check-in blocks review', () async {
    await storage.db.delete('scientific_daily_checkins');
    await expectLater(programs.prepare(digest),throwsStateError);
    expect(await programs.history(),isEmpty);
  });

  test('dependent draft cannot be removed individually; clear leaves native data', () async {
    await db.replaceSchedules([Schedule(id:'legacy',title:'Legacy',week:1,
      createdAt:now,exercises:[])]);
    await stage(digest);
    await expectLater(storage.deleteDraft(digest),throwsA(isA<DatabaseException>()));
    await storage.clearScientificData();
    expect(await programs.history(),isEmpty);
    expect(await storage.listDrafts(),isEmpty);
    expect((await db.loadSchedules()).single.id,'legacy');
  });

  test('SQLite transaction rolls back failed insert without partial revision', () async {
    await storage.db.execute("""
      CREATE TRIGGER reject_scientific_revision AFTER INSERT ON scientific_program_revisions
      BEGIN SELECT RAISE(ABORT,'test failure'); END
    """);
    final review = await programs.prepare(digest);
    await expectLater(programs.stage(review,confirmedReviewFingerprint:review.reviewFingerprint),
      throwsA(isA<DatabaseException>()));
    expect(await programs.history(),isEmpty);
    expect(await programs.head(),isNull);
    expect(await storage.listDrafts(),hasLength(1));
  });

  test('local review reports symptoms even without a staged program', () async {
    await checkin(pain:true,revision:1);
    final result=await ScientificLocalReview(storage,[],clock:()=>now)
        .review('recovery_review');
    expect(result['program_state'],'no_staged_program');
    expect(result['recovery_decision'],'stop_and_seek_assessment');
    expect(result['symptom_flag_present'],isTrue);
    expect(result['progression_eligible'],isFalse);
    expect(await programs.history(),isEmpty);
  });

  test('local review without enough observations does not imply clearance', () async {
    final result=await ScientificLocalReview(storage,[],clock:()=>now)
        .review('recovery_review');
    expect(result['recovery_decision'],'collect_history');
    expect(result['recorded_days_last_7'],1);
    expect(result['specialization_eligible'],isFalse);
  });

  test('snapshot holds exact staged audit and check-ins, without native writes', () async {
    final staged=await stage(digest);
    final date=now.toIso8601String().substring(0,10);
    final result=await programs.localReviewSnapshot(date);
    expect(result.revision?.id,staged.id);
    expect(result.audit?.fingerprint,digest);
    expect(result.checkins.single['date'],date);
    expect(await db.loadSchedules(),isEmpty);
    expect(await db.loadScheduleVersions(),isEmpty);
    await checkin(pain:true,revision:1);
    final review=await ScientificLocalReview(storage,[],clock:()=>now)
        .review('recovery_review');
    expect(review['program_state'],'staged_not_active');
    expect(review['recovery_decision'],'stop_and_seek_assessment');
    expect(review['active_scientific_program'],isFalse);
  });

  test('local snapshot rejects a corrupted staged revision', () async {
    final staged=await stage(digest);
    await storage.db.update('scientific_program_revisions',{'manifest_json':'[]'},
      where:'id = ?',whereArgs:[staged.id]);
    await expectLater(ScientificLocalReview(storage,[],clock:()=>now)
        .review('program_status'),throwsStateError);
  });

  test('local review rejects midnight rollover during read', () async {
    var calls=0;
    final review=await ScientificLocalReview(storage,[],
      clock:()=>now.add(Duration(days:calls++))).review('program_status');
    expect(review['status'],'blocked');
    expect(review['read_only'],isTrue);
  });

  test('v5 upgrades additively and retains existing draft', () async {
    final dir = await Directory.systemTemp.createTemp('gymapp-program-v5-');
    addTearDown(()=>dir.delete(recursive:true));
    final path = '${dir.path}/legacy.db';
    final legacy = await databaseFactoryFfi.openDatabase(path,
      options:OpenDatabaseOptions(version:5,onCreate:(db,_) async {
        await db.execute('CREATE TABLE schedule_exercises (id TEXT PRIMARY KEY)');
        await db.execute('CREATE TABLE workout_exercises (id TEXT PRIMARY KEY)');
        await ScientificPersistence.createSchema(db);
        await WorkoutObservationStore.createSchema(db);
      }));
    final raw = jsonEncode(fixture.fixture());
    await ScientificPersistence(legacy).saveDraft(raw,
      reviewedFingerprint:const PrescriptionAudit().auditJson(raw).fingerprint!,now:now);
    await legacy.close();
    final migrated = LocalSqliteStore(factoryOverride:databaseFactoryFfi,databasePath:path);
    try {
      final s = await migrated.scientific;
      expect(await s.db.getVersion(),7);
      expect(await s.listDrafts(),hasLength(1));
      expect(await s.programs([]).history(),isEmpty);
    } finally {
      await migrated.close();
    }
  });
}
