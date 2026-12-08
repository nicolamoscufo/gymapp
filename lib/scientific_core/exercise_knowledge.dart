import 'catalog.dart';
import 'evidence.dart';
import 'mathematical_optimizer.dart';

/// Exact qualitative fields from Python v0.13 rules/execution.json and
/// rules/biomechanics.json, compressed by shared pattern and context.
/// No individual comparative efficacy ranking or measured torque curve.
const _cues = <String, List<String>>{
  'horizontal_push': ['Set a stable base and align the forearm with the direction of force.', 'Lower with control to a comfortable depth; press without bouncing.', 'Avoid painful depth or losing control of the shoulder or trunk.'],
  'incline_push': ['Adjust the incline and grip to a comfortable position; secure the bench.', 'Lower under control and press along a repeatable path.', 'Do not force elbow flare or arch to compensate.'],
  'adduction': ['Align handles with a comfortable shoulder height; start with softly bent elbows.', 'Bring upper arms toward each other without changing elbow angle excessively.', 'Avoid forcing deep shoulder extension.'],
  'horizontal_pull': ['Set a stable torso and accessible handle position.', 'Pull elbows back with controlled return; allow comfortable scapular motion.', 'Avoid jerking the torso to move the load.'],
  'vertical_pull': ['Choose a grip and setup that allow controlled shoulder movement.', 'Pull elbows downward and return to a comfortable overhead position.', 'Avoid swinging or forcing behind-neck positions.'],
  'lateral_raise': ['Choose a comfortable arm path and stable stance or seat.', 'Raise arms laterally under control, then lower.', 'Avoid swinging the trunk or forcing painful elevation.'],
  'rear_raise': ['Set support and a comfortable arm path.', 'Move upper arms outward/back without momentum and return.', 'Avoid substituting a large torso swing.'],
  'vertical_push': ['Brace the trunk and choose a comfortable starting position.', 'Press upward and return through a comfortable repeatable range.', 'Avoid excessive compensatory lumbar extension.'],
  'elbow_flexion': ['Keep a stable upper-arm position appropriate to the exercise.', 'Flex and extend the elbow with controlled motion.', 'Avoid using trunk momentum to complete reps.'],
  'elbow_extension': ['Set upper arms and wrists in a comfortable stable position.', 'Extend elbows and return under control.', 'Avoid forcing the elbow or shoulder into painful positions.'],
  'knee_dominant': ['Use a stable stance and a supported setup if needed.', 'Bend knees and hips through a controllable range and stand or press back.', 'Avoid uncontrolled descent or forcing painful depth.'],
  'knee_extension': ['Align the machine pivot approximately with the knee; adjust pad and seat.', 'Extend the knee and lower the pad smoothly.', 'Avoid slamming the stack or forcing painful end range.'],
  'hip_hinge': ['Brace with softly bent knees and resistance close to the body.', 'Move hips back, then extend them through a controlled range.', 'Stop before losing control of trunk or forcing a stretch.'],
  'knee_flexion': ['Set the pad and support so the knee can flex comfortably.', 'Flex the knee against resistance and return slowly.', 'Avoid lifting the pelvis to compensate.'],
  'hip_extension': ['Set stable feet and support; position load securely if present.', 'Extend the hips, then return under control.', 'Avoid substituting excessive lumbar extension.'],
  'hip_abduction': ['Set a stable pelvis and a comfortable starting position.', 'Move thigh away from midline and return under control.', 'Avoid rotating or tilting the pelvis to increase range.'],
  'hip_adduction': ['Use a stable support and comfortable starting range.', 'Move thigh toward midline and return with control.', 'Avoid forcing the groin into a painful stretch.'],
  'plantarflexion': ['Use stable support and position the forefoot securely.', 'Raise and lower the heel through a comfortable controlled range.', 'Avoid bouncing or losing balance.'],
  'trunk_flexion': ['Set a stable position and comfortable neck posture.', 'Flex the trunk under control and return.', 'Avoid pulling on the neck or using momentum.'],
  'scapular_elevation': ['Stand or sit stably with load secured.', 'Elevate shoulders and lower smoothly.', 'Avoid jerking or forcing neck motion.'],
  'wrist_flexion': ['Support the forearm and use a comfortable grip.', 'Flex and extend the wrist under control.', 'Avoid forcing end range or dropping the load.'],
};

const _variant = <String, String>{
  'bench': 'Use suitable safeties or a spotter; set a repeatable grip.',
  'pushup': 'Use a stable floor; maintain a repeatable body line and record knee/toe or hand-elevation setup.',
  'incline': 'Use suitable safeties or spotter; record bench angle.',
  'pullup': 'Use a secure bar and a safe means of mounting/dismounting.',
  'incline_curl': 'Record bench angle; let upper arms rest in comfortable extension without forcing stretch.',
  'preacher': 'Support upper arms against the pad; avoid dropping into elbow extension.',
  'overhead_tri': 'Keep shoulders in a tolerable overhead position; use a stable cable setup.',
  'leg_curl': 'Record seat/backrest settings and keep thighs supported.',
  'prone_curl': 'Keep hips supported on pad.',
  'slider_curl': 'Use a stable floor and sliders; keep the movement controllable.',
  'crunch': 'Keep the neck relaxed; use the same starting position each set.',
  'seated_calf': 'Adjust thigh pad and record knee position.',
  'assisted_pullup': 'Verify machine assistance direction and secure foot/knee placement before starting.',
  'bodyweight_squat': 'Use support if needed and record stance/depth.',
  'glute_bridge': 'Use a stable floor and record foot placement.',
  'bodyweight_calf': 'Hold a stable support for balance.',
};

const _jointGroups = <String, String>{
  'horizontal_press': 'bench,db_press',
  'unspecified': 'pushup,fly,row,db_row,pulldown,pullup,lateral,cable_lateral,rear_fly,ohp,db_tri,leg_press,squat,goblet,split_squat,leg_ext,slider_curl,hip_thrust,abduction,adduction,calf,crunch,shrug,wrist_curl,machine_press,pec_deck,machine_row,band_row,neutral_pulldown,assisted_pullup,machine_lateral,band_lateral,reverse_pec_deck,machine_ohp,cable_curl,ez_curl,band_curl,hack_squat,bodyweight_squat,single_leg_curl,glute_bridge,cable_crunch,band_pulldown',
  'inclined_press': 'incline,db_incline,machine_incline',
  'shoulder_near_neutral': 'curl,pushdown,band_pushdown',
  'shoulder_extended': 'incline_curl',
  'shoulder_flexed_supported': 'preacher',
  'neutral_grip_shoulder_near_neutral': 'hammer',
  'shoulder_elevated': 'overhead_tri',
  'hip_hinge_knee_slightly_flexed': 'rdl,barbell_rdl',
  'hip_flexed': 'leg_curl',
  'hip_near_neutral': 'prone_curl',
  'knee_extended': 'calf_machine,bodyweight_calf',
  'knee_flexed': 'seated_calf',
  'floor_limits_shoulder_extension': 'floor_press',
  'trunk_supported': 'chest_supported_row',
  'variant_specific_setup_requires_confirmation': 'smith_bench,smith_incline,single_cable_row,single_pulldown,db_concentration,single_pushdown,smith_squat,machine_hip_thrust,machine_abduction,machine_adduction',
  'supported_horizontal_abduction': 'db_rear_supported',
  'horizontal_abduction': 'cable_rear_fly',
  'trunk_flexion': 'db_weighted_crunch,machine_crunch',
  'wrist_flexion': 'cable_wrist_curl,barbell_wrist_curl',
};
const _resistanceGroups = <String, String>{
  'free_weight': 'bench,db_press,incline,db_incline,db_row,lateral,rear_fly,ohp,curl,incline_curl,preacher,hammer,db_tri,squat,goblet,split_squat,rdl,hip_thrust,calf,shrug,wrist_curl,floor_press,chest_supported_row,ez_curl,barbell_rdl,db_concentration,db_rear_supported,db_weighted_crunch,barbell_wrist_curl',
  'equipment_specific_or_bodyweight': 'pushup,pulldown,pullup,leg_press,leg_ext,leg_curl,prone_curl,slider_curl,calf_machine,crunch,seated_calf,machine_press,machine_incline,pec_deck,machine_row,neutral_pulldown,assisted_pullup,machine_lateral,reverse_pec_deck,machine_ohp,hack_squat,bodyweight_squat,single_leg_curl,glute_bridge,bodyweight_calf',
  'cable_or_pulley': 'fly,row,cable_lateral,overhead_tri,pushdown,abduction,adduction,cable_curl,cable_crunch',
  'elastic': 'band_row,band_lateral,band_curl,band_pushdown,band_pulldown',
  'machine': 'smith_bench,smith_incline,smith_squat,machine_hip_thrust,machine_abduction,machine_adduction,machine_crunch',
  'cable': 'single_cable_row,single_pulldown,single_pushdown,cable_rear_fly,cable_wrist_curl',
};
const _studyGroups = <String, String>{
  'E17': 'bench,incline',
  'E19,E26,E45': 'incline_curl,preacher',
  'E18': 'overhead_tri,pushdown',
  'E23,E46': 'leg_press,squat,leg_ext',
  'E21': 'leg_curl,prone_curl',
  'E22': 'calf_machine,seated_calf',
};

Map<String, String> _expand(Map<String, String> groups, {required bool full}) {
  final out = <String, String>{};
  for (final g in groups.entries) {
    for (final id in g.value.split(',')) {
      if (!scientificCatalog.containsKey(id) || out.containsKey(id)) {
        throw StateError('Unknown or duplicate metadata ID: $id');
      }
      out[id] = g.key;
    }
  }
  if (full && out.length != scientificCatalog.length) {
    throw StateError('Incomplete exercise metadata');
  }
  return Map.unmodifiable(out);
}

final _joints = _expand(_jointGroups, full: true);
final _resistance = _expand(_resistanceGroups, full: true);
final _studies = _expand(_studyGroups, full: false);

class ExerciseExecutionCard {
  final String exercise;
  final String setup;
  final String execution;
  final String avoid;
  final String variantNote;
  final bool specificVariantCue;

  const ExerciseExecutionCard._(this.exercise, this.setup, this.execution,
    this.avoid, this.variantNote, this.specificVariantCue);

  String get basis => 'anatomical_coaching_heuristic_not_comparative_trial';
  List<ScientificEvidence> get generalEvidence =>
      resolveScientificEvidence(['E86', 'E01']);
}

class ExerciseMechanics {
  final String exercise;
  final String pattern;
  final String jointContext;
  final String resistanceFamily;
  final List<String> relatedStudyIds;

  ExerciseMechanics._(this.exercise, this.pattern, this.jointContext,
    this.resistanceFamily, List<String> relatedStudyIds)
    : relatedStudyIds = List.unmodifiable(relatedStudyIds);

  String get torqueCurve => 'unknown_without_setup_and_geometry';
  String get basis => 'qualitative_anatomical_inference';
  List<ScientificEvidence> get generalEvidence =>
      resolveScientificEvidence(['E07', 'E08', 'E34']);
  List<ScientificEvidence> get relatedStudies =>
      resolveScientificEvidence(relatedStudyIds);
}

class ExerciseKnowledge {
  const ExerciseKnowledge();

  ExerciseExecutionCard execution(String id) {
    final cues = _cues[exercisePatterns[id]];
    if (cues == null) throw FormatException('unknown exercise: $id');
    return ExerciseExecutionCard._(id, cues[0], cues[1], cues[2],
      _variant[id] ??
          'Confirm exact equipment, positioning and comfortable range with a qualified coach.',
      _variant.containsKey(id));
  }

  ExerciseMechanics mechanics(String id) {
    final pattern = exercisePatterns[id];
    if (pattern == null) throw FormatException('unknown exercise: $id');
    return ExerciseMechanics._(id, pattern, _joints[id]!, _resistance[id]!,
      _studies[id]?.split(',') ?? const []);
  }
}
