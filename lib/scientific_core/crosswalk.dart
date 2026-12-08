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
fly|0227|Cable Standing Fly|cable|pecs|chest
rear_fly|0383|Dumbbell Reverse Fly|dumbbell|delts|shoulders
ohp|0426|Dumbbell Standing Overhead Press|dumbbell|delts|shoulders
incline_curl|0315|Dumbbell Incline Biceps Curl|dumbbell|biceps|upper arms
preacher|0372|Dumbbell Preacher Curl|dumbbell|biceps|upper arms
overhead_tri|1722|Cable High Pulley Overhead Tricep Extension|cable|triceps|upper arms
leg_press|0739|Sled 45 Leg Press|sled machine|glutes|upper legs
squat|0043|Barbell Full Squat|barbell|glutes|upper legs
leg_ext|0585|Lever Leg Extension|leverage machine|quads|upper legs
adduction|0168|Cable Hip Adduction|cable|adductors|upper legs
crunch|0274|Crunch Floor|body weight|abs|waist
shrug|0406|Dumbbell Shrug|dumbbell|traps|back
seated_calf|0594|Lever Seated Calf Raise|leverage machine|calves|lower legs
machine_incline|1299|Lever Incline Chest Press|leverage machine|pecs|chest
pec_deck|0596|Lever Seated Fly|leverage machine|pecs|chest
chest_supported_row|0327|Dumbbell Incline Row|dumbbell|upper back|back
machine_row|1350|Lever Seated Row|leverage machine|upper back|back
band_row|3144|Resistance Band Seated Straight Back Row|resistance band|upper back|back
assisted_pullup|0017|Assisted Pull-Up|leverage machine|lats|back
machine_lateral|0584|Lever Lateral Raise|leverage machine|delts|shoulders
reverse_pec_deck|0602|Lever Seated Reverse Fly|leverage machine|delts|shoulders
machine_ohp|0603|Lever Shoulder Press|leverage machine|delts|shoulders
cable_curl|0868|Cable Curl|cable|biceps|upper arms
ez_curl|0447|EZ Barbell Curl|ez barbell|biceps|upper arms
hack_squat|0743|Sled Hack Squat|sled machine|glutes|upper legs
glute_bridge|3013|Low Glute Bridge On Floor|body weight|glutes|upper legs
cable_crunch|0175|Cable Kneeling Crunch|cable|abs|waist
band_pulldown|0974|Band Close-Grip Pulldown|band|lats|back
smith_bench|0748|Smith Bench Press|smith machine|pecs|chest
smith_incline|0757|Smith Incline Bench Press|smith machine|pecs|chest
single_cable_row|0214|Cable Seated One Arm Alternate Row|cable|upper back|back
single_pulldown|3563|Cable One Arm Pulldown|cable|lats|back
smith_squat|0770|Smith Squat|smith machine|glutes|upper legs
machine_abduction|0597|Lever Seated Hip Abduction|leverage machine|abductors|upper legs
machine_adduction|0598|Lever Seated Hip Adduction|leverage machine|adductors|upper legs
db_rear_supported|0326|Dumbbell Incline Rear Lateral Raise|dumbbell|delts|shoulders
cable_rear_fly|0225|Cable Standing Cross-Over High Reverse Fly|cable|delts|shoulders
''';

/// Every scientific ID has a documented disposition; unresolved records
/// never silently fall back to a name or substitute a different variant.
const scientificUnresolvedReasons = <String, String>{
  'pullup': "Generic Pull-Up instructions describe a supinated grip; verify variant.",
  'db_tri': "Standing variant is unilateral; seated bilateral variant requires a bench.",
  'split_squat': "Candidate describes rear-foot elevation and contradictory setup.",
  'slider_curl': "No verified matching bilateral sliding curl.",
  'hip_thrust': "Floor bridge is not a bench-supported hip thrust.",
  'abduction': "No verified matching unilateral cable hip abduction.",
  'wrist_curl': "Candidate requires seated/bench support not in the scientific equipment list.",
  'machine_press': "Two identical-name catalog entries (0576/0577); inspect exact equipment.",
  'floor_press': "No verified bilateral dumbbell floor press.",
  'neutral_pulldown': "Parallel-grip title conflicts with overhand instructions.",
  'band_lateral': "Front/lateral variant unclear.",
  'band_curl': "Alternating or seated variants require setup review.",
  'band_pushdown': "Side extension is not a confirmed anchored pushdown.",
  'bodyweight_squat': "No verified plain squat candidate; variants differ.",
  'single_leg_curl': "Two-one or bodyweight variants do not establish single-leg seated machine curl.",
  'single_pushdown': "One-arm title conflicts with straight-bar instructions.",
  'machine_hip_thrust': "Hip extension machine does not establish hip thrust geometry.",
  'db_weighted_crunch': "Weighted crunch does not specify a dumbbell.",
  'machine_crunch': "Seated crunch instructions describe leaning backward; verify machine.",
  'cable_wrist_curl': "Catalog describes bilateral straight-bar curl; scientific row is unilateral.",
};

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
