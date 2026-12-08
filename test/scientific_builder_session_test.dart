import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gymapp/local_sqlite_store.dart';
import 'package:gymapp/scientific_core/scientific_builder_session.dart';
import 'package:gymapp/scientific_core/scientific_persistence.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'scientific_intake_test.dart' as fixture;

final now = DateTime(2026,12,7,12);
Map<String,Object> checkin(String date, {bool pain = false, int sleep = 4}) => {
  'date': date, 'pain': pain, 'concerning_symptoms': false,
  'sleep_quality': sleep, 'readiness': 4, 'stress': 2, 'soreness': 2,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  late LocalSqliteStore db;
  late ScientificPersistence storage;
  late ScientificBuilderSession builder;

  setUp(() async {
    db = LocalSqliteStore(factoryOverride: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath);
    storage = await db.scientific;
    builder = ScientificBuilderSession(storage, clock: () => now);
  });
  tearDown(() => db.close());

  Future<void> put(int day, {bool pain = false, int sleep = 4, int rev = 0}) async {
    final date = '2026-12-0$day';
    await storage.saveDailyCheckin(jsonEncode(checkin(date, pain: pain, sleep: sleep)),
      localToday: date, expectedRevision: rev, now: DateTime(2026,12,day,12));
  }

  test('missing current check-in blocks the local builder', () async {
    final r = await builder.generate(fixture.intake(), []);
    expect(r.preview.status, 'blocked');
    expect(r.preview.issues.single, contains('check-in'));
    expect(await storage.listDrafts(), isEmpty);
  });

  test('recorded current or recent pain overrides favorable intake', () async {
    await put(6, pain: true);
    await put(7);
    final r = await builder.generate(fixture.intake(), []);
    expect(r.preview.status, 'blocked');
    expect(r.preview.issues.single, contains('Dolore'));
  });

  test('complete seven-day recovery review blocks repeated low sleep', () async {
    for (var day=1; day<=7; day++) {
      await put(day, sleep: day >= 6 ? 2 : 4);
    }
    final r = await builder.generate(fixture.intake(), []);
    expect(r.preview.status, 'blocked');
    expect(r.preview.issues.single, contains('Recupero'));
  });

  test('current check-in plus explicit intake archives only after user action', () async {
    await put(7);
    final intake = fixture.intake();
    final r = await builder.generate(intake, []);
    expect(r.preview.status, 'draft_review_required', reason: r.preview.issues.join('; '));
    expect(r.preview.canActivate, isFalse);
    expect(await storage.listDrafts(), isEmpty);
    final digest = await builder.archive(r, intake);
    expect((await storage.loadDraft(digest))!.fingerprint, digest);
    expect(await db.loadSchedules(), isEmpty);
  });

  test('changed intake or check-in revision invalidates archive', () async {
    await put(7);
    final original = fixture.intake();
    final r = await builder.generate(original, []);
    expect(r.preview.audit, isNotNull);
    await expectLater(builder.archive(r, fixture.intake(minutes: 90)), throwsFormatException);
    await expectLater(builder.archive(r, fixture.intake(targets: {'biceps':3})), throwsFormatException);
    await put(7, rev: 1);
    await expectLater(builder.archive(r, original), throwsFormatException);
    expect(await storage.listDrafts(), isEmpty);
  });

  test('local date rollover invalidates archive', () async {
    await put(7);
    final input = fixture.intake();
    final r = await builder.generate(input, []);
    expect(r.preview.audit, isNotNull);
    final next = ScientificBuilderSession(storage, clock: () => DateTime(2026,12,8,1));
    await expectLater(next.archive(r, input), throwsFormatException);
    expect(await storage.listDrafts(), isEmpty);
  });
}
