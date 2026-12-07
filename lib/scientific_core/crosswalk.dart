import '../exercise_catalog.dart';
import 'catalog.dart';

/// Candidate links curated against mobile catalog blob 61f8cb2f.
/// A link identifies a variant for review, not a proof of equivalent stimulus.
/// Never infer missing IDs from names or modify historical IDs.
const scientificCrosswalkRows = '''
bench|0025|Barbell Bench Press|barbell|pecs|chest
db_press|0289|Dumbbell Bench Press|dumbbell|pecs|chest
pushup|0662|Push-Up|body weight|pecs|chest
incline|0047|Barbell Incline Bench Press|barbell|pecs|chest
db_incline|0314|Dumbbell Incline Bench Press|dumbbell|pecs|chest
row|0861|Cable Seated Row|cable|upper back|back
db_row|0292|Dumbbell One Arm Bent-Over Row|dumbbell|upper back|back
pulldown|0198|Cable Pulldown|cable|lats|back
lateral|0334|Dumbbell Lateral Raise|dumbbell|delts|shoulders
cable_lateral|0178|Cable Lateral Raise|cable|delts|shoulders
curl|0294|Dumbbell Biceps Curl|dumbbell|biceps|upper arms
hammer|0313|Dumbbell Hammer Curl|dumbbell|biceps|upper arms
pushdown|0201|Cable Pushdown|cable|triceps|upper arms
goblet|1760|Dumbbell Goblet Squat|dumbbell|quads|upper legs
rdl|1459|Dumbbell Romanian Deadlift|dumbbell|glutes|upper legs
leg_curl|0599|Lever Seated Leg Curl|leverage machine|hamstrings|upper legs
prone_curl|0586|Lever Lying Leg Curl|leverage machine|hamstrings|upper legs
calf|0417|Dumbbell Standing Calf Raise|dumbbell|calves|lower legs
calf_machine|0605|Lever Standing Calf Raise|leverage machine|calves|lower legs
bodyweight_calf|1373|Bodyweight Standing Calf Raise|body weight|calves|lower legs
barbell_rdl|0085|Barbell Romanian Deadlift|barbell|glutes|upper legs
barbell_wrist_curl|0126|Barbell Wrist Curl|barbell|forearms|lower arms
db_concentration|0297|Dumbbell Concentration Curl|dumbbell|biceps|upper arms
''';

enum ScientificLinkStatus { candidate, unmapped, missing, ambiguous, changed }

class ScientificLinkResult {
  final ScientificLinkStatus status;
  final String scientificId;
  final ExerciseCatalogEntry? entry;
  const ScientificLinkResult(this.status, this.scientificId, [this.entry]);
}

class ScientificCrosswalk {
  final Map<String, List<String>> _links;
  final Map<String, List<ExerciseCatalogEntry>> _mobile;

  ScientificCrosswalk(Iterable<ExerciseCatalogEntry> mobile)
    : _links = _parseLinks(),
      _mobile = _index(mobile);

  static Map<String, List<ExerciseCatalogEntry>> _index(
    Iterable<ExerciseCatalogEntry> mobile,
  ) {
    final result = <String, List<ExerciseCatalogEntry>>{};
    for (final entry in mobile) {
      (result[entry.id] ??= []).add(entry);
    }
    return result;
  }

  static Map<String, List<String>> _parseLinks() {
    final result = <String, List<String>>{};
    final mobileIds = <String>{};
    for (final line in scientificCrosswalkRows.trim().split('\n')) {
      final f = line.split('|');
      if (f.length != 6 ||
          !scientificCatalog.containsKey(f[0]) ||
          result.containsKey(f[0]) ||
          !mobileIds.add(f[1])) {
        throw StateError('Invalid scientific crosswalk');
      }
      result[f[0]] = f;
    }
    return result;
  }

  ScientificLinkResult resolve(String scientificId) {
    final link = _links[scientificId];
    if (link == null) {
      return ScientificLinkResult(ScientificLinkStatus.unmapped, scientificId);
    }
    final candidates = _mobile[link[1]] ?? const [];
    if (candidates.isEmpty) {
      return ScientificLinkResult(ScientificLinkStatus.missing, scientificId);
    }
    if (candidates.length != 1) {
      return ScientificLinkResult(ScientificLinkStatus.ambiguous, scientificId);
    }
    final entry = candidates.single;
    if (entry.name != link[2] ||
        entry.equipment != link[3] ||
        entry.target != link[4] ||
        entry.bodyPart != link[5]) {
      return ScientificLinkResult(ScientificLinkStatus.changed, scientificId);
    }
    return ScientificLinkResult(ScientificLinkStatus.candidate, scientificId, entry);
  }

  ScientificLinkResult reverse(String mobileId) {
    for (final link in _links.entries) {
      if (link.value[1] == mobileId) return resolve(link.key);
    }
    return const ScientificLinkResult(ScientificLinkStatus.unmapped, '');
  }
}
