import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gymapp/active_workout_session_builder.dart';
import 'package:gymapp/local_sqlite_store.dart';
import 'package:gymapp/models/exercise.dart';
import 'package:gymapp/models/scientific_row_binding.dart';
import 'package:gymapp/models/workout.dart';
import 'package:gymapp/scientific_core/prescription_audit.dart';
import 'package:gymapp/scientific_core/scientific_native_projection.dart';
import 'package:gymapp/scientific_core/scientific_program_store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'scientific_prescription_audit_test.dart' as fixture;

final now=DateTime(2026,12,8,12);
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  test('native row binding preserves target RIR without setting actual RIR', () {
    final b=ScientificRowBinding(revisionId:'scientific-program-${List.filled(32,'a').join()}',
      draftFingerprint:List.filled(64,'b').join(),variantFingerprint:List.filled(64,'c').join(),day:0,row:0,targetRir:3);
    final e=Exercise(name:'Test',reps:10,set:2,notes:'',weight:0,
      technique:IntensityTechnique.none,scientificBinding:b);
    final copy=Exercise.fromJson(e.toJson());
    expect(copy.scientificBinding!.toJson(),b.toJson());
    final w=WorkoutExercise(name:'Test',notes:'',technique:IntensityTechnique.none,
      scientificBinding:b,sets:[ExerciseSet(weight:20,reps:10)]);
    final restored=WorkoutExercise.fromJson(w.toJson());
    expect(restored.scientificBinding!.targetRir,3);
    expect(restored.sets.single.rir,isNull);
    expect(()=>ScientificRowBinding.fromJson({...b.toJson(),'targetRir':0}),throwsFormatException);
    final ordinary=Exercise(name:'Legacy',reps:10,set:2,notes:'',weight:20,
      technique:IntensityTechnique.none);
    expect(ordinary.toJson().containsKey('scientificBinding'),isFalse);
  });

  test('audited revision projects into native archived models and survives SQLite round trip', () async {
    final db=LocalSqliteStore(factoryOverride:databaseFactoryFfi,databasePath:inMemoryDatabasePath);
    addTearDown(db.close);
    final storage=await db.scientific;
    final raw=jsonEncode(fixture.fixture());
    final digest=const PrescriptionAudit().auditJson(raw).fingerprint!;
    await storage.saveDraft(raw,reviewedFingerprint:digest,now:now);
    await storage.saveDailyCheckin(jsonEncode({
      'date':'2026-12-08','pain':false,'concerning_symptoms':false,
      'sleep_quality':4,'readiness':4,'stress':2,'soreness':2,
    }),localToday:'2026-12-08',expectedRevision:0,now:now);
    final programs=ScientificProgramStore(storage.db,[],clock:()=>now);
    final review=await programs.prepare(digest);
    final revision=await programs.stage(review,confirmedReviewFingerprint:review.reviewFingerprint);
    const projector=ScientificNativeProjector();
    final projected=await projector.preview(programs,revision.id);
    expect(projected.canActivate,isFalse);
    expect(projected.schedules,hasLength(4));
    expect(await db.loadSchedules(),isEmpty);
    for(final s in projected.schedules) {
      expect(s.isArchived,isTrue);
      expect(s.trainingWeekdays,isEmpty);
      expect(s.exercises.every((e)=>e.scientificBinding!=null &&
        e.weight==0 && e.progressionScheme==ProgressionScheme.manual),isTrue);
    }
    final altered=projected.schedules;
    altered.first.exercises.first.set++;
    expect(projected.matches(altered),isFalse);
    // Test database only. No production path persists preview models.
    await db.replaceScheduleState(projected.schedules,projector.previewVersions(projected));
    expect(projected.matches(await db.loadSchedules()),isTrue);
    expect((await db.loadScheduleVersions()).first.snapshot['exercises'],isNotEmpty);
    final builder=ActiveWorkoutSessionBuilder(history:[],bodyLogs:[],now:()=>now);
    expect(()=>builder.buildFromSchedule(projected.schedules.first),throwsUnsupportedError);
  });

  test('unapproved namespace cannot bypass legacy builder by dropping metadata', () {
    final builder=ActiveWorkoutSessionBuilder(history:[],bodyLogs:[]);
    final e=Exercise(name:'Fake',catalogId:'scientific-v013-bench',reps:10,set:2,
      notes:'',weight:20,technique:IntensityTechnique.none);
    expect(()=>builder.workoutExerciseFromExercise(e,null),throwsUnsupportedError);
  });

  test('workout metadata persists separately from actual RIR', () async {
    final db=LocalSqliteStore(factoryOverride:databaseFactoryFfi,databasePath:inMemoryDatabasePath);
    addTearDown(db.close);
    final binding=ScientificRowBinding(revisionId:'scientific-program-${List.filled(32,'a').join()}',
      draftFingerprint:List.filled(64,'b').join(),variantFingerprint:List.filled(64,'c').join(),day:0,row:0,targetRir:3);
    await db.replaceHistory([WorkoutSession(id:'w',scheduleTitle:'Test',
      startTime:now.subtract(const Duration(hours:1)),endTime:now,
      exercises:[WorkoutExercise(id:'we',name:'Test',notes:'',
        scientificBinding:binding,technique:IntensityTechnique.none,
        sets:[ExerciseSet(weight:20,reps:10,rir:2,isCompleted:true)])])]);
    final row=(await db.loadHistory()).single.exercises.single;
    expect(row.scientificBinding!.targetRir,3);
    expect(row.sets.single.rir,2);
  });
}
