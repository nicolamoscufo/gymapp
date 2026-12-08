import 'dart:convert';

import '../models/exercise.dart';
import '../models/schedule.dart';
import '../models/schedule_version.dart';
import '../models/scientific_row_binding.dart';
import 'scientific_program_store.dart';

/// Native model projection for review and round-trip testing only. No
/// activation, native persistence, calendar or initial resistance prescription.
class ScientificNativeProjection {
  final String revisionId;
  final String _snapshot;
  ScientificNativeProjection._(this.revisionId, this._snapshot);

  List<Schedule> get schedules => (jsonDecode(_snapshot) as List)
    .map((r)=>Schedule.fromJson(Map<String,dynamic>.from(r as Map))).toList();

  bool get canActivate => false;

  /// Accepts only an exact snapshot of the projected native model. A copied
  /// binding or imported JSON is not evidence that a workout was authorized.
  bool matches(Iterable<Schedule> models) =>
    jsonEncode(models.map((s)=>s.toJson()).toList()) == _snapshot;
}

class ScientificNativeProjector {
  const ScientificNativeProjector();

  /// The revision is re-audited by ScientificProgramStore before projection.
  Future<ScientificNativeProjection> preview(
      ScientificProgramStore store, String revisionId) async {
    final revision = await store.read(revisionId);
    final created = DateTime.parse(revision.createdAt);
    final result = <Schedule>[];
    for (final day in revision.sessions) {
      final dayIndex = day['day'] as int;
      final sid = '${revision.id}-day-$dayIndex';
      final rows = <Exercise>[];
      for (final raw in day['rows'] as List) {
        final row = raw as Map;
        final rowIndex = row['row'] as int;
        final binding = ScientificRowBinding(
          revisionId: revision.id, draftFingerprint: revision.draftFingerprint,
          variantFingerprint: row['variant_fingerprint'] as String,
          day: dayIndex, row: rowIndex, targetRir: row['target_rir'] as int,
        );
        final reps = List<int>.from(row['reps'] as List);
        if (row['technique'] != 'straight' || row['prescribed_load'] != null) {
          throw StateError('unexpected staged technique or load');
        }
        rows.add(Exercise(
          id:'$sid-row-$rowIndex', catalogId:row['catalog_id'] as String,
          name:row['name'] as String, reps:reps.first, set:row['sets'] as int,
          notes:'ANTEPRIMA NON ATTIVA. Carico non prescritto. ${row['definition']}',
          weight:0, // Required native placeholder, never an actual prescribed load.
          equipment:(row['equipment'] as List).join(', '),
          movementPattern:row['pattern'] as String,
          targetMinReps:reps.first,targetMaxReps:reps.last,
          scientificBinding:binding, technique:IntensityTechnique.none,
          restSeconds:row['rest_seconds'] as int,
          progressionScheme:ProgressionScheme.manual,
        ));
      }
      final schedule = Schedule(id:sid,title:'Anteprima scientifica · Seduta ${dayIndex+1}',
        week:1,createdAt:created,exercises:rows,isArchived:true,
        deloadEveryWeeks:0,trainingWeekdays:[],goal:'Scientific preview only',
        programBlock:revision.id,cycleNotes:'Non attivabile; carico, calendario e setup da confermare.');
      schedule.currentVersionId = '$sid-preview-version';
      schedule.currentVersionNumber = 1;
      result.add(schedule);
    }
    return ScientificNativeProjection._(revision.id,
      jsonEncode(result.map((s)=>s.toJson()).toList()));
  }

  /// Native snapshot capture for verifying dose/provenance compatibility.
  /// Preview versions must never be treated as active historical bindings.
  List<ScheduleVersion> previewVersions(ScientificNativeProjection projection) => [
    for (final s in projection.schedules)
      ScheduleVersion(id:s.currentVersionId,scheduleId:s.id,versionNumber:1,
        createdAt:s.createdAt,source:ScheduleVersionSource.system,
        reason:'Non-active scientific preview',snapshot:canonicalScheduleSnapshot(s)),
  ];
}
