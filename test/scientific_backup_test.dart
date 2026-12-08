import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymapp/local_sqlite_store.dart';
import 'package:gymapp/scientific_core/prescription_audit.dart';
import 'package:gymapp/scientific_core/scientific_backup.dart';
import 'package:gymapp/scientific_core/scientific_program_store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'scientific_observation_test.dart' as obs;
import 'scientific_prescription_audit_test.dart' as fixture;

final now=DateTime(2026,12,8,12);

void main(){
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  late LocalSqliteStore source;
  late ScientificBackup backup;
  late String raw;
  late String digest;
  late String revisionId;

  setUp(() async {
    source=LocalSqliteStore(factoryOverride:databaseFactoryFfi,databasePath:inMemoryDatabasePath);
    final s=await source.scientific;
    final draft=jsonEncode(fixture.fixture());
    digest=const PrescriptionAudit().auditJson(draft).fingerprint!;
    await s.saveDraft(draft,reviewedFingerprint:digest,now:now);
    await s.saveDailyCheckin(jsonEncode({
      'date':'2026-12-08','pain':false,'concerning_symptoms':false,
      'sleep_quality':4,'readiness':4,'stress':2,'soreness':2,
    }),localToday:'2026-12-08',expectedRevision:0,now:now);
    await source.replaceScheduleVersions([obs.version()]);
    await source.replaceHistory([obs.session('a',1)]);
    final observation=await s.observations.read('a','e-a',now:now);
    await s.observations.save('a','e-a',jsonEncode(obs.values()),
      reviewedSourceFingerprint:observation.source!.fingerprint,expectedRevision:0,now:now);
    final programs=ScientificProgramStore(s.db,[],clock:()=>now);
    final review=await programs.prepare(digest);
    revisionId=(await programs.stage(review,confirmedReviewFingerprint:review.reviewFingerprint)).id;
    backup=ScientificBackup(s.db,programs);
    raw=await backup.exportJson();
  });
  tearDown(()=>source.close());

  Future<LocalSqliteStore> fresh() async {
    // Separate in-memory connection: sqflite defaults to singleInstance for a path.
    // Close source once the snapshot has been produced.
    await source.close();
    final db=LocalSqliteStore(factoryOverride:databaseFactoryFfi,databasePath:inMemoryDatabasePath);
    addTearDown(db.close);
    return db;
  }

  test('full scientific archive export contains all four tables and stable fingerprint', () async {
    final r=ScientificBackup.inspect(raw);
    expect(r.counts.values,[1,1,1,1]);
    expect(r.fingerprint,hasLength(64));
    expect(await backup.exportJson(),raw);
    expect(()=>r.counts.clear(),throwsUnsupportedError);
  });

  test('restore all four tables in one transaction; missing legacy source remains stale', () async {
    final dest=await fresh();
    final s=await dest.scientific;
    final b=ScientificBackup(s.db,s.programs([]));
    final r=ScientificBackup.inspect(raw);
    await b.restore(r,confirmedFingerprint:r.fingerprint);
    expect((await s.loadDraft(digest))!.fingerprint,digest);
    expect(await s.dailyRevision('2026-12-08'),1);
    expect((await s.programs([]).read(revisionId)).id,revisionId);
    expect((await s.observations.read('a','e-a',now:now)).status,'stale_source');
    expect(await dest.loadHistory(),isEmpty);
    expect(await dest.loadSchedules(),isEmpty);
    await dest.replaceScheduleVersions([obs.version()]);
    await dest.replaceHistory([obs.session('a',1)]);
    expect((await s.observations.read('a','e-a',now:now)).status,'recorded');
    expect(await b.exportJson(),raw);
  });

  test('restore refuses nonempty archive without modifying it', () async {
    final r=ScientificBackup.inspect(raw);
    await expectLater(backup.restore(r,confirmedFingerprint:r.fingerprint),throwsStateError);
    expect(await backup.exportJson(),raw);
  });

  test('wrong confirmation and malformed backup rejected', () async {
    final r=ScientificBackup.inspect(raw);
    await expectLater(backup.restore(r,confirmedFingerprint:'wrong'),throwsFormatException);
    expect(()=>ScientificBackup.inspect(raw.replaceFirst('"format":','"format":"duplicate","format":')),throwsFormatException);
    final x=jsonDecode(raw) as Map;
    x['fingerprint']='bad';
    expect(()=>ScientificBackup.inspect(jsonEncode(x)),throwsFormatException);
  });

  test('forged outer digest cannot bypass inner revision validation; restore rolls back', () async {
    final x=jsonDecode(raw) as Map;
    x['tables']['scientific_program_revisions'][0]['manifest_json']='[]';
    x['fingerprint']=sha256.convert(utf8.encode(jsonEncode([x['format'],x['tables']]))).toString();
    final review=ScientificBackup.inspect(jsonEncode(x));
    final dest=await fresh();
    final s=await dest.scientific;
    final b=ScientificBackup(s.db,s.programs([]));
    await expectLater(b.restore(review,confirmedFingerprint:review.fingerprint),throwsStateError);
    expect(await s.listDrafts(),isEmpty);
    expect(await s.dailyRevision('2026-12-08'),0);
    expect(await s.programs([]).history(),isEmpty);
    expect(await s.db.query('scientific_workout_observations'),isEmpty);
  });
}
