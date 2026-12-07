// Snapshot of GymApp Python v0.13 rules/exercises.json (selected fields).
// FNV-1a of the normalized rows: dfb29448. IDs are scientific-core IDs,
// not the existing mobile catalog IDs. Never map them by string similarity.
const scientificCatalogVersion = '0.13.0';
const scientificCatalogRows = '''
bench|Barbell bench press|barbell,bench,rack|chest|triceps,front_delts|1|0|E17
db_press|Dumbbell bench press|dumbbell,bench|chest|triceps,front_delts|1|0|
pushup|Push-up||chest|triceps,front_delts|1|0|
incline|Incline bench press|barbell,incline_bench,rack|chest|triceps,front_delts|1|0|E17
db_incline|Incline dumbbell press|dumbbell,incline_bench|chest|triceps,front_delts|1|0|
fly|Cable fly|cable|chest||0|0|
row|Cable row|cable|back|biceps,rear_delts|1|0|
db_row|Dumbbell row|dumbbell|back|biceps,rear_delts|1|1|
pulldown|Lat pulldown|pulldown|back|biceps|1|0|
pullup|Pull-up|pullup_bar|back|biceps|1|0|
lateral|Dumbbell lateral raise|dumbbell|side_delts||0|0|E20
cable_lateral|Cable lateral raise|cable|side_delts||0|0|E20
rear_fly|Dumbbell reverse fly|dumbbell|rear_delts||0|0|
ohp|Dumbbell overhead press|dumbbell|front_delts|triceps,side_delts|1|0|
curl|Dumbbell curl|dumbbell|biceps||0|0|
incline_curl|Incline dumbbell curl|dumbbell,incline_bench|biceps||0|0|E19,E26
preacher|Preacher curl|dumbbell,preacher_bench|biceps||0|0|E19,E26
hammer|Hammer curl|dumbbell|biceps||0|0|
overhead_tri|Cable overhead extension|cable|triceps||0|0|E18
pushdown|Cable pushdown|cable|triceps||0|0|E18
db_tri|Dumbbell overhead extension|dumbbell|triceps||0|0|
leg_press|Leg press|leg_press|quads|glutes,adductors|1|0|E23
squat|Barbell squat|barbell,rack|quads,glutes|adductors|1|0|E37
goblet|Goblet squat|dumbbell|quads,glutes|adductors|1|0|
split_squat|Dumbbell split squat|dumbbell|quads,glutes|adductors|1|1|
leg_ext|Leg extension|leg_extension|quads||0|0|E23
rdl|Dumbbell Romanian deadlift|dumbbell|hamstrings,glutes||1|0|
leg_curl|Seated leg curl|seated_curl|hamstrings||0|0|E21
prone_curl|Prone leg curl|prone_curl|hamstrings||0|0|E21
slider_curl|Sliding leg curl|sliders|hamstrings||0|0|
hip_thrust|Barbell hip thrust|barbell,bench|glutes||1|0|E37
abduction|Cable hip abduction|cable|lateral_glutes||0|1|
adduction|Cable hip adduction|cable|adductors||0|1|
calf|Standing dumbbell calf raise|dumbbell|calves||0|0|
calf_machine|Standing calf raise|standing_calf|calves||0|0|E22
crunch|Crunch||abs||0|0|
shrug|Dumbbell shrug|dumbbell|traps||0|0|
wrist_curl|Dumbbell wrist curl|dumbbell|forearms||0|0|
seated_calf|Seated machine calf raise|seated_calf|calves||0|0|E22
machine_press|Machine chest press|chest_press|chest|triceps,front_delts|1|0|
floor_press|Dumbbell floor press|dumbbell|chest|triceps,front_delts|1|0|
machine_incline|Incline machine press|incline_press|chest|triceps,front_delts|1|0|
pec_deck|Pec deck fly|pec_deck|chest||0|0|
chest_supported_row|Chest-supported dumbbell row|dumbbell,incline_bench|back|biceps,rear_delts|1|0|
machine_row|Seated machine row|row_machine|back|biceps,rear_delts|1|0|
band_row|Seated resistance band row|band,safe_anchor|back|biceps,rear_delts|1|0|
neutral_pulldown|Neutral-grip pulldown|pulldown,neutral_handle|back|biceps|1|0|
assisted_pullup|Assisted pull-up|assisted_pullup|back|biceps|1|0|
machine_lateral|Machine lateral raise|lateral_machine|side_delts||0|0|
band_lateral|Band lateral raise|band|side_delts||0|0|
reverse_pec_deck|Reverse pec deck|reverse_pec_deck|rear_delts||0|0|
machine_ohp|Machine shoulder press|shoulder_press|front_delts|triceps,side_delts|1|0|
cable_curl|Standing cable curl|cable|biceps||0|0|
ez_curl|EZ bar curl|ez_bar|biceps||0|0|
band_curl|Band curl|band|biceps||0|0|
band_pushdown|Band pushdown|band,safe_anchor|triceps||0|0|
hack_squat|Hack squat machine|hack_squat|quads,glutes|adductors|1|0|
bodyweight_squat|Bodyweight squat||quads,glutes|adductors|1|0|
barbell_rdl|Barbell Romanian deadlift|barbell|hamstrings,glutes||1|0|
single_leg_curl|Single-leg machine curl|seated_curl|hamstrings||0|1|
glute_bridge|Floor glute bridge||glutes||1|0|
bodyweight_calf|Standing bodyweight calf raise||calves||0|0|
cable_crunch|Cable crunch|cable|abs||0|0|
band_pulldown|Band pulldown|band,safe_anchor|back|biceps|1|0|
smith_bench|Smith machine flat press|smith_machine,bench|chest|triceps,front_delts|1|0|
smith_incline|Smith machine incline press|smith_machine,incline_bench|chest|triceps,front_delts|1|0|
single_cable_row|Single-arm seated cable row|cable|back|biceps,rear_delts|1|1|
single_pulldown|Single-arm cable pulldown|cable|back|biceps|1|1|
db_concentration|Dumbbell concentration curl|dumbbell,bench|biceps||0|1|
single_pushdown|Single-arm cable pushdown|cable|triceps||0|1|
smith_squat|Smith machine squat|smith_machine|quads,glutes|adductors|1|0|
machine_hip_thrust|Machine hip thrust|hip_thrust_machine|glutes||1|0|
machine_abduction|Seated hip abduction machine|abduction_machine|lateral_glutes||0|0|
machine_adduction|Seated hip adduction machine|adduction_machine|adductors||0|0|
db_rear_supported|Chest-supported dumbbell reverse fly|dumbbell,incline_bench|rear_delts||0|0|
cable_rear_fly|Cable reverse fly|cable|rear_delts||0|0|
db_weighted_crunch|Dumbbell weighted crunch|dumbbell|abs||0|0|
machine_crunch|Machine abdominal crunch|ab_crunch_machine|abs||0|0|
cable_wrist_curl|Cable wrist curl|cable|forearms||0|1|
barbell_wrist_curl|Barbell wrist curl|barbell|forearms||0|0|
''';

class ScientificExercise {
  final String id;
  final String name;
  final Set<String> equipment;
  final Set<String> direct;
  final Set<String> indirect;
  final bool compound;
  final bool unilateral;
  final Set<String> evidence;

  ScientificExercise._(List<String> fields)
      : id = fields[0],
        name = fields[1],
        equipment = _values(fields[2]),
        direct = _values(fields[3]),
        indirect = _values(fields[4]),
        compound = fields[5] == '1',
        unilateral = fields[6] == '1',
        evidence = _values(fields[7]);

  static Set<String> _values(String raw) => Set.unmodifiable(
        raw.isEmpty ? <String>[] : raw.split(','),
      );
}

Map<String, ScientificExercise> _readCatalog() {
  final result = <String, ScientificExercise>{};
  for (final line in scientificCatalogRows.trim().split('\n')) {
    final fields = line.split('|');
    if (fields.length != 8 || result.containsKey(fields[0])) {
      throw StateError('Invalid scientific catalog');
    }
    final exercise = ScientificExercise._(fields);
    result[exercise.id] = exercise;
  }
  if (result.length != 80) throw StateError('Incomplete scientific catalog');
  return Map.unmodifiable(result);
}

final scientificCatalog = _readCatalog();
final scientificMuscles = Set<String>.unmodifiable({
  for (final e in scientificCatalog.values) ...e.direct,
  for (final e in scientificCatalog.values) ...e.indirect,
});
