import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gymapp/local_sqlite_store.dart';
import 'package:gymapp/models/exercise.dart';
import 'package:gymapp/models/schedule_version.dart';
import 'package:gymapp/models/workout.dart';
import 'package:gymapp/scientific_core/scientific_persistence.dart';
import 'package:gymapp/scientific_core/workout_observation_store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

final now = DateTime(2026,12,7,12);
Map<String,Object> values() => {
  'setup_id':'bench-A', 'resistance_mode':'external', 'unit':'kg', 'load_basis':'total',
  'rom':'consistent', 'technique':'consistent', 'comparable':'yes', 'pain':'no',
};

WorkoutSession session(String id, int day, {int reps = 10, int? rir = 2,
    double load = 20, bool completed = true, SetType type = SetType.normal,
    String? version = 'v1', String? catalog = '0025',
    IntensityTechnique technique = IntensityTechnique.none}) =>
  WorkoutSession(id:id, scheduleId:'s1', scheduleVersionId:version,
    scheduleTitle:'Legacy', startTime:DateTime(2026,12,day,8),
    endTime:DateTime(2026,12,day,9), exercises:[
      WorkoutExercise(id:'e-$id', sourceExerciseId:'ex1', catalogId:catalog,
        name:'Barbell Bench Press', equipment:'barbell', notes:'',
        technique:technique, sets:[
          ExerciseSet(id:'set-$id', weight:load, reps:reps, rir:rir,
            isCompleted:completed, type:type),
        ]),
    ]);

ScheduleVersion version() => ScheduleVersion(id:'v1', scheduleId:'s1',
  versionNumber:1, createdAt:DateTime(2026,11,30),
  source:ScheduleVersionSource.user, snapshot:{'id':'s1','exercises':[
    {'id':'ex1','catalogId':'0025','name':'Barbell Bench Press','equipment':'barbell',
      'movementPattern':'','technique':'none','targetMinReps':null,
      'targetMaxReps':null,'restSeconds':null,'supersetGroup':null},
  ]});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  late LocalSqliteStore db;
  late ScientificPersistence storage;
  late WorkoutObservationStore store;
  setUp(() async {
    db = LocalSqliteStore(factoryOverride:databaseFactoryFfi,
      databasePath:inMemoryDatabasePath);
    storage = await db.scientific;
    store = storage.observations;
    await db.replaceScheduleVersions([version()]);
    await db.replaceHistory([session('a',1),session('b',7,reps:12)]);
  });
  tearDown(() => db.close());

  Future<int> save(String id, {Map<String,Object>? data, int? revision}) async {
    final r = await store.read(id,'e-$id',now:now);
    return store.save(id,'e-$id',jsonEncode(data ?? values()),
      reviewedSourceFingerprint:r.source!.fingerprint,
      expectedRevision:revision ?? r.revision,now:now);
  }
  Future<ObservationComparison> compare() => store.compare(
    earlierSession:'a',earlierExercise:'e-a',
    laterSession:'b',laterExercise:'e-b',now:now);

  test('real persisted workout source, exact IDs, no fabricated scientific binding', () async {
    final recent = await store.recentExercises();
    expect(recent.map((r)=>r['session_id']), ['b','a']);
    final r = await store.read('a','e-a',now:now);
    expect(r.status,'not_recorded');
    expect(r.source!.sets.single['weight'],20);
    expect(r.source!.sets.single['reps'],10);
    expect(r.source!.sets.single['rir'],2);
    expect(r.source!.exactVersionLink,isTrue);
    expect(r.source!.versionExerciseMatches,isTrue);
    expect(r.source!.progressionEligible,isFalse);
    expect((await store.read('a','e-b',now:now)).status,'source_missing');
    expect(await save('a'),1);
    final persisted = await store.read('a','e-a',now:now);
    expect(persisted.values,values());
    expect(persisted.progressionEligible,isFalse);
    expect(()=>persisted.values!.clear(),throwsUnsupportedError);
    expect((await db.loadHistory()).length,2);
  });

  test('revision conflict cannot overwrite an observation', () async {
    await save('a');
    await save('a',data:{...values(),'pain':'yes'});
    await expectLater(save('a',revision:1),throwsStateError);
    expect((await store.read('a','e-a',now:now)).values!['pain'],'yes');
  });

  test('changed recorded set makes old review stale, even with same ID', () async {
    final old = await store.read('a','e-a',now:now);
    await save('a');
    await db.replaceHistory([session('a',1,reps:11),session('b',7,reps:12)]);
    final r = await store.read('a','e-a',now:now);
    expect(r.status,'stale_source');
    expect(r.values,isNull);
    await expectLater(store.save('a','e-a',jsonEncode(values()),
      reviewedSourceFingerprint:old.source!.fingerprint,
      expectedRevision:1,now:now),throwsStateError);
    expect(await save('a'),2);
    expect((await store.read('a','e-a',now:now)).source!.sets.single['reps'],11);
  });

  test('deleted source stays stale, no fuzzy reconstruction', () async {
    await save('a');
    await db.replaceHistory([session('b',7)]);
    final r = await store.read('a','e-a',now:now);
    expect(r.status,'stale_source');
    expect(r.source,isNull);
  });

  test('changed schedule-version snapshot invalidates capture', () async {
    await save('a');
    await db.replaceScheduleVersions([ScheduleVersion(id:'v1',scheduleId:'s1',
      versionNumber:1,createdAt:DateTime(2026,11,30),
      source:ScheduleVersionSource.user,snapshot:{'changed':true})]);
    expect((await store.read('a','e-a',now:now)).status,'stale_source');
  });

  test('pair reports actual reps and RIR, not a progression authorization', () async {
    await save('a'); await save('b');
    final r = await compare();
    expect(r.status,'descriptive_only',reason:r.issues.join('; '));
    expect(r.earlierReps,[10]);
    expect(r.laterReps,[12]);
    expect(r.earlierRir,[2]);
    expect(r.laterRir,[2]);
    expect(r.progressionEligible,isFalse);
  });

  final invalid = <Map<String,Object>>[
    {...values(),'pain':false}, {...values(),'setup_id':''},
    {...values(),'unit':'tons'}, {...values(),'rom':'invented'},
    {...values(),'audit_fingerprint':'fake'}, {...values(),'load':100},
    {...values(),'resistance_mode':'bodyweight'},
  ];
  for (var i=0;i<invalid.length;i++) {
    test('observation rejects invalid field set $i', () async {
      await expectLater(save('a',data:invalid[i]),throwsFormatException);
      expect((await store.read('a','e-a',now:now)).status,'not_recorded');
    });
  }

  final incomparable = <Map<String,Object>>[
    {...values(),'pain':'yes'}, {...values(),'pain':'unknown'},
    {...values(),'setup_id':'bench-B'}, {...values(),'unit':'lb'},
    {...values(),'rom':'changed'}, {...values(),'technique':'unknown'},
    {...values(),'comparable':'no'},
    {...values(),'resistance_mode':'bodyweight','unit':'none','load_basis':'not_applicable'},
    {...values(),'load_basis':'per_side'},
    {...values(),'load_basis':'unknown'},
  ];
  for (var i=0;i<incomparable.length;i++) {
    test('descriptive comparison rejects incompatibility $i', () async {
      await save('a'); await save('b',data:incomparable[i]);
      final r = await compare();
      expect(r.status,'blocked');
      expect(r.progressionEligible,isFalse);
    });
  }

  final badSessions = [
    session('b',7,rir:null), session('b',7,load:22),
    session('b',7,completed:false), session('b',7,type:SetType.drop),
    session('b',7,version:null), session('b',7,catalog:null),
    session('b',7,technique:IntensityTechnique.restPause),
    session('b',1),
  ];
  for (var i=0;i<badSessions.length;i++) {
    test('stored incompatible workout cannot be compared $i', () async {
      await db.replaceHistory([session('a',1),badSessions[i]]);
      await save('a'); await save('b');
      expect((await compare()).status,'blocked');
    });
  }

  test('historical version pointer without matching exercise is not enough', () async {
    await db.replaceScheduleVersions([ScheduleVersion(id:'v1',scheduleId:'s1',
      versionNumber:1,createdAt:DateTime(2026,11,30),
      source:ScheduleVersionSource.user,snapshot:{'id':'s1','exercises':[]})]);
    await save('a'); await save('b');
    final r = await store.read('a','e-a',now:now);
    expect(r.source!.exactVersionLink,isTrue);
    expect(r.source!.versionExerciseMatches,isFalse);
    expect((await compare()).status,'blocked');
  });

  test('active sessions excluded and scientific deletion preserves history', () async {
    await db.saveCurrentSession(session('active',7));
    expect((await store.read('active','e-active',now:now)).status,'source_missing');
    await save('a');
    await storage.clearScientificData();
    expect((await store.read('a','e-a',now:now)).status,'not_recorded');
    expect((await db.loadHistory()).length,2);
  });

  test('v4 to v6 migration preserves scientific check-ins and creates observations', () async {
    final dir = await Directory.systemTemp.createTemp('gymapp-observation-v4-');
    addTearDown(()=>dir.delete(recursive:true));
    final path = '${dir.path}/legacy.db';
    final legacy = await databaseFactoryFfi.openDatabase(path,
      options:OpenDatabaseOptions(version:4,onCreate:(db,_) async {
        await db.execute('CREATE TABLE schedule_exercises (id TEXT PRIMARY KEY)');
        await db.execute('CREATE TABLE workout_exercises (id TEXT PRIMARY KEY)');
        await ScientificPersistence.createSchema(db);
        await db.insert('scientific_daily_checkins',{
          'date':'2026-12-07','revision':1,'pain':0,'concerning_symptoms':0,
          'sleep_quality':4,'readiness':4,'stress':2,'soreness':2,
          'updated_at':now.toIso8601String(),
        });
      }));
    await legacy.close();
    final migrated = LocalSqliteStore(factoryOverride:databaseFactoryFfi,databasePath:path);
    try {
      final s = await migrated.scientific;
      expect(await s.db.getVersion(),7);
      expect(await s.dailyRevision('2026-12-07'),1);
      expect(await s.db.query('scientific_workout_observations'),isEmpty);
    } finally {
      await migrated.close();
    }
  });
}
