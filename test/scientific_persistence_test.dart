import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gymapp/local_sqlite_store.dart';
import 'package:gymapp/models/schedule.dart';
import 'package:gymapp/scientific_core/prescription_audit.dart';
import 'package:gymapp/scientific_core/recovery_intelligence.dart';
import 'package:gymapp/scientific_core/engine.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'scientific_prescription_audit_test.dart' as fixture;

final now = DateTime(2026, 12, 7, 12);
const today = '2026-12-07';

Map<String, Object> checkin({String date = today, bool pain = false}) => {
  'date': date, 'pain': pain, 'concerning_symptoms': false,
  'sleep_quality': 4, 'readiness': 4, 'stress': 2, 'soreness': 2,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  late LocalSqliteStore store;
  setUp(() {
    store = LocalSqliteStore(factoryOverride: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath);
  });
  tearDown(() => store.close());

  test('audited drafts are immutable, idempotent and not active schedules', () async {
    final s = await store.scientific;
    final x = fixture.fixture();
    final digest = const PrescriptionAudit().audit(x).fingerprint!;
    await s.saveDraft(jsonEncode(x), reviewedFingerprint: digest, now: now);
    await s.saveDraft(jsonEncode(x), reviewedFingerprint: digest, now: now);
    expect((await s.listDrafts()).length, 1);
    expect((await s.listDrafts()).single['state'], 'review_required');
    expect((await s.loadDraft(digest))!.fingerprint, digest);
    expect(await store.loadSchedules(), isEmpty);
    expect(await store.loadScheduleVersions(), isEmpty);
    await s.deleteDraft(digest);
    expect(await s.loadDraft(digest), isNull);
  });

  test('stale fingerprint or malformed JSON cannot persist a draft', () async {
    final s = await store.scientific;
    final x = fixture.fixture();
    final digest = const PrescriptionAudit().audit(x).fingerprint!;
    x['plan'][0][0]['rir'] = 4;
    await expectLater(s.saveDraft(jsonEncode(x), reviewedFingerprint: digest, now: now),
      throwsFormatException);
    await expectLater(s.saveDraft('{"x":1,"x":2}', reviewedFingerprint: digest, now: now),
      throwsFormatException);
    expect(await s.listDrafts(), isEmpty);
  });

  test('read validates stored digest against canonical data', () async {
    final s = await store.scientific;
    final raw = jsonEncode(fixture.fixture());
    final digest = const PrescriptionAudit().auditJson(raw).fingerprint!;
    await s.saveDraft(raw, reviewedFingerprint: digest, now: now);
    await s.db.update('scientific_drafts', {'canonical_json': '{}'},
      where: 'fingerprint = ?', whereArgs: [digest]);
    await expectLater(s.loadDraft(digest), throwsStateError);
    await expectLater(s.saveDraft(raw, reviewedFingerprint: digest, now: now),
      throwsStateError);
  });

  test('daily check-in revision and negative/positive screen survive storage', () async {
    final s = await store.scientific;
    expect((await s.loadDailyCheckin(today)).values, isNull);
    expect(await s.saveDailyCheckin(jsonEncode(checkin()), localToday: today,
      expectedRevision: 0, now: now), 1);
    expect((await s.loadDailyCheckin(today)).values, checkin());
    expect(await s.saveDailyCheckin(jsonEncode(checkin(pain: true)),
      localToday: today, expectedRevision: 1, now: now), 2);
    expect((await s.loadDailyCheckin(today)).revision, 2);
    expect((await s.recoveryWindow(today)).single['pain'], isTrue);
    await expectLater(s.saveDailyCheckin(jsonEncode(checkin()), localToday: today,
      expectedRevision: 1, now: now), throwsStateError);
    expect((await s.recoveryWindow(today)).single['pain'], isTrue);
  });

  test('daily schema rejects unknown symptoms, invalid scores and backdating', () async {
    final s = await store.scientific;
    for (final x in [
      {...checkin(), 'pain': 0},
      {...checkin(), 'sleep_quality': 0},
      {...checkin(), 'concerning_symptoms': null},
      {...checkin(), 'extra': true},
      checkin(date: '2026-12-06'),
    ]) {
      await expectLater(s.saveDailyCheckin(jsonEncode(x), localToday: today,
        expectedRevision: 0, now: now), throwsFormatException);
    }
    await expectLater(s.saveDailyCheckin(jsonEncode(checkin(date: '2026-12-06')),
      localToday: '2026-12-06', expectedRevision: 0, now: now), throwsFormatException);
    expect(await s.dailyRevision(today), 0);
  });

  test('seven stored days feed recovery, missing days remain missing', () async {
    final s = await store.scientific;
    for (var i = 1; i <= 7; i++) {
      final date = '2026-12-0$i';
      final x = checkin(date: date);
      if (i >= 6) x['sleep_quality'] = 2;
      await s.saveDailyCheckin(jsonEncode(x), localToday: date,
        expectedRevision: 0, now: DateTime(2026,12,i,12));
    }
    final profile = ScientificProfile(adult: true, healthClear: true,
      acutePain: false, experience: 'intermediate', days: 4, minutes: 60,
      equipment: {'dumbbell'}, excluded: {}, recovery: 'good');
    final r = const RecoveryIntelligence().review(profile,
      await s.recoveryWindow(today), asOf: today);
    expect(r.decision, 'review_recovery');
    expect(r.recentFlags['sleep_quality'], 2);
    expect(await s.recoveryWindow('2026-12-08'), hasLength(6));
  });

  test('scientific deletion does not change existing schedules', () async {
    final s = await store.scientific;
    await store.replaceSchedules([Schedule(id: 'legacy', title: 'Legacy',
      week: 1, createdAt: now, exercises: [])]);
    await s.saveDailyCheckin(jsonEncode(checkin()), localToday: today,
      expectedRevision: 0, now: now);
    await s.clearScientificData();
    expect(await s.recoveryWindow(today), isEmpty);
    expect((await store.loadSchedules()).single.id, 'legacy');
  });

  test('v3 database upgrades additively and survives reopen', () async {
    final temp = await Directory.systemTemp.createTemp('gymapp-scientific-v3-');
    addTearDown(() => temp.delete(recursive: true));
    final path = '${temp.path}/gymapp.db';
    final legacy = await databaseFactoryFfi.openDatabase(path,
      options: OpenDatabaseOptions(version: 3, onCreate: (db, _) async {
        await db.execute('CREATE TABLE schedule_exercises (id TEXT PRIMARY KEY)');
        await db.execute('CREATE TABLE workout_exercises (id TEXT PRIMARY KEY)');
        await db.execute('CREATE TABLE meta (key TEXT PRIMARY KEY, value TEXT NOT NULL)');
        await db.execute('CREATE TABLE schedules (id TEXT PRIMARY KEY)');
        await db.insert('schedules', {'id': 'legacy'});
        await db.insert('meta', {'key': 'legacy_migrated_v1', 'value': '1'});
      }));
    await legacy.close();
    final upgraded = LocalSqliteStore(factoryOverride: databaseFactoryFfi,
      databasePath: path);
    try {
      final s = await upgraded.scientific;
      expect(await s.db.getVersion(),7);
      expect(await upgraded.migrationComplete, isTrue);
      expect((await s.db.query('schedules')).single['id'], 'legacy');
      await s.saveDailyCheckin(jsonEncode(checkin()), localToday: today,
        expectedRevision: 0, now: now);
    } finally {
      await upgraded.close();
    }
    final reopened = LocalSqliteStore(factoryOverride: databaseFactoryFfi,
      databasePath: path);
    try {
      final s = await reopened.scientific;
      expect((await s.loadDailyCheckin(today)).values, checkin());
      expect((await s.db.query('schedules')).single['id'], 'legacy');
    } finally {
      await reopened.close();
    }
  });
}
