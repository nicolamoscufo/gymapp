import '../exercise_catalog.dart';
import '../models/exercise.dart';
import '../models/schedule_version.dart';
import '../models/workout.dart';
import 'crosswalk.dart';

/// Describes the actual stored workout history without manufacturing
/// screening, equipment setup, comparability, or a hypertrophy measure.
/// Candidate crosswalk links are not approved exercise mappings.
class ScientificHistoryAdapter {
  const ScientificHistoryAdapter();

  Map<String, Object> coverage({
    required List<WorkoutSession> history,
    required List<ScheduleVersion> versions,
    required Iterable<ExerciseCatalogEntry> catalog,
    required DateTime now,
  }) {
    final crosswalk = ScientificCrosswalk(catalog);
    final start = now.subtract(const Duration(days: 28));
    final sessionCounts = <String, int>{};
    for (final s in history) {
      sessionCounts[s.id] = (sessionCounts[s.id] ?? 0) + 1;
    }
    final versionIndex = <String, List<ScheduleVersion>>{};
    for (final v in versions) {
      (versionIndex[v.id] ??= []).add(v);
    }

    var sessions = 0;
    var duplicates = 0;
    var invalidSessions = 0;
    var linkedVersions = 0;
    var completed = 0;
    var normal = 0;
    var candidate = 0;
    var missingRir = 0;
    var invalidSets = 0;
    final byId = <String, int>{};

    for (final s in history) {
      if (s.endTime.isBefore(start) || s.endTime.isAfter(now)) continue;
      if (s.id.isEmpty || !s.endTime.isAfter(s.startTime)) {
        invalidSessions++;
        continue;
      }
      if (sessionCounts[s.id] != 1) {
        duplicates++;
        continue;
      }
      sessions++;
      final linked = versionIndex[s.scheduleVersionId];
      if (linked != null && linked.length == 1 &&
          linked.single.scheduleId == s.scheduleId &&
          !linked.single.createdAt.isAfter(s.startTime)) {
        linkedVersions++;
      }

      final setIds = <String, int>{};
      for (final e in s.exercises) {
        for (final set in e.sets) {
          setIds[set.id] = (setIds[set.id] ?? 0) + 1;
        }
      }
      for (final e in s.exercises) {
        final link = crosswalk.reverse(e.catalogId ?? '');
        final entry = link.entry;
        final identityMatches = link.status == ScientificLinkStatus.candidate &&
            entry != null && e.name.trim() == entry.name &&
            e.equipment.trim() == entry.equipment;
        for (final set in e.sets) {
          if (!set.isCompleted) continue;
          if (set.id.isEmpty || setIds[set.id] != 1 ||
              set.reps <= 0 || !set.weight.isFinite || set.weight < 0) {
            invalidSets++;
            continue;
          }
          completed++;
          if (set.type != SetType.normal ||
              e.technique != IntensityTechnique.none ||
              e.supersetGroup != null) {
            continue;
          }
          normal++;
          if (set.rir == null || set.rir! < 0 || set.rir! > 10) missingRir++;
          if (identityMatches) {
            candidate++;
            byId[link.scientificId] = (byId[link.scientificId] ?? 0) + 1;
          }
        }
      }
    }
    return {
      'status': 'descriptive_coverage_only',
      'window_days': 28,
      'sessions': sessions,
      'exact_version_links': linkedVersions,
      'unresolved_version_links': sessions - linkedVersions,
      'duplicate_session_records_excluded': duplicates,
      'invalid_session_records_excluded': invalidSessions,
      'valid_completed_sets': completed,
      'normal_straight_sets': normal,
      'candidate_linked_straight_sets': candidate,
      'unresolved_straight_sets': normal - candidate,
      'normal_sets_missing_valid_rir': missingRir,
      'invalid_completed_sets_excluded': invalidSets,
      'candidate_counts_by_scientific_id': Map<String, int>.unmodifiable(byId),
      'progression_eligible': false,
      'missing_required_observations': const [
        'confirmed_catalog_mapping', 'audit_fingerprint',
        'setup_and_unit_confirmations', 'comparable_rom_and_technique',
        'current_screening_and_daily_recovery',
      ],
      'limitation': 'Candidate linkage is provisional; counts are not a muscle growth measurement or permission to change a plan.',
    };
  }
}
