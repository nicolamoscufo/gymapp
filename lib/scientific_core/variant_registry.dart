import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../exercise_catalog.dart';
import 'catalog.dart';
import 'crosswalk.dart';
import 'exercise_knowledge.dart';

/// Separate namespace for new scientific definitions. Never assign these
/// identifiers to existing workout history or register legacy aliases.
const scientificVariantNamespace = 'scientific-v013-';

/// Explicit proposed variant definitions, not independently approved
/// prescriptions. Describes identity and setup, not relative efficacy.
const _definitions = '''
bench|Flat bench, rack and safeties or spotter; bilateral barbell press.
db_press|Flat bench; two dumbbells, bilateral horizontal press.
pushup|Floor toe-supported push-up; record knee or elevation separately, not silently equivalent.
incline|Inclined bench and rack with safeties or spotter; bilateral barbell press, record angle.
db_incline|Inclined bench and two dumbbells; record angle.
fly|Two cable handles, positioned so cable resistance opposes horizontal adduction; both arms.
row|Seated bilateral cable row; stable feet, record handle and torso support.
db_row|One-arm dumbbell bent-over row; stable stance, both sides, record any support.
pulldown|Seated bilateral overhead pulldown, pronated grip; record handle and thigh restraint.
pullup|Secure overhead bar, pronated grip, unassisted; controlled entry and exit.
lateral|Standing bilateral dumbbell lateral raise; no trunk swing.
cable_lateral|Bilateral cable lateral raise, both arms together; record pulley height and handles.
rear_fly|Bilateral bent-over dumbbell reverse fly; upper arms move outward/back.
ohp|Standing bilateral dumbbell overhead press; stable stance, no excessive trunk compensation.
curl|Standing bilateral supinated dumbbell curl, upper arms near torso.
incline_curl|Incline bench, bilateral supinated dumbbell curl with upper arms comfortably behind torso.
preacher|Preacher pad supports both upper arms; bilateral supinated dumbbell curl.
hammer|Standing bilateral dumbbell curl with neutral grip maintained throughout.
overhead_tri|Bilateral cable elbow extension with shoulders elevated; record pulley and attachment.
pushdown|Bilateral high-cable elbow extension, upper arms near torso.
db_tri|Standing two-hand dumbbell overhead extension; shoulders elevated, load secured.
leg_press|Bilateral leg press, back supported; record machine and foot position.
squat|Bilateral barbell back squat in rack with safeties; controlled tolerable depth.
goblet|Bilateral squat holding one dumbbell securely in front of chest.
split_squat|Stationary split stance, both feet on floor, dumbbells; train both sides.
leg_ext|Seated machine knee extension, both legs; align knee pivot and record pad.
rdl|Two dumbbells, bilateral hip hinge, softly bent knees; record depth.
leg_curl|Seated bilateral machine knee flexion, hips flexed, thighs secured.
prone_curl|Prone bilateral machine knee flexion, hips supported near neutral.
slider_curl|Supine bilateral sliding heel curl with hips supported by controlled bridge; secure floor and sliders.
hip_thrust|Barbell hip thrust with upper back on stable bench; secure pad/load and record foot placement.
abduction|Single-leg standing cable hip abduction using cuff and stable support; both sides.
adduction|Single-leg standing cable hip adduction using cuff and stable support; both sides.
calf|Standing bilateral dumbbell calf raise with knees extended but not forced; stable support if needed.
calf_machine|Standing bilateral machine calf raise, knees extended but not forced; record pad/foot position.
crunch|Supine unweighted floor crunch, trunk flexion with comfortable neck.
shrug|Standing bilateral dumbbell shoulder elevation; no neck jerking.
wrist_curl|Bilateral supinated dumbbell wrist flexion, supported forearms; confirm seat/support separately.
seated_calf|Seated bilateral machine calf raise, knees flexed, thigh pad secured.
machine_press|Bilateral seated horizontal chest press; record specific machine and handle.
floor_press|Supine bilateral dumbbell floor press, upper arms stop at floor without bouncing.
machine_incline|Bilateral incline chest press machine with inclined pressing path; record geometry.
pec_deck|Seated bilateral machine chest fly, horizontal adduction with comfortable elbow angle.
chest_supported_row|Incline bench supports chest; bilateral dumbbell row, record angle.
machine_row|Seated bilateral machine row; record chest support and handle.
band_row|Seated bilateral band row, fixed verified safe anchor; not a band looped around feet.
neutral_pulldown|Seated bilateral overhead pulldown with neutral-grip handle and thigh restraint.
assisted_pullup|Assisted pull-up machine with confirmed counterweight mechanism; record assistance convention.
machine_lateral|Bilateral seated machine lateral raise; record pad/handle and seat.
band_lateral|Standing bilateral lateral raise using band secured under feet; verify band and footing.
reverse_pec_deck|Seated bilateral reverse fly machine, chest against pad, upper arms outward/back.
machine_ohp|Bilateral seated overhead machine press; record seat and handle.
cable_curl|Standing bilateral low-cable curl, supinated grip, upper arms near torso.
ez_curl|Standing bilateral EZ-bar curl; stable grip and upper arms near torso.
band_curl|Standing bilateral band curl, band secured under feet, record band and stance.
band_pushdown|Bilateral band elbow extension with verified high anchor, upper arms near torso.
hack_squat|Bilateral supported hack squat machine; record sled, stops and feet.
bodyweight_squat|Unloaded bilateral squat with both feet on floor; no jump or added resistance.
barbell_rdl|Bilateral barbell hip hinge with softly bent knees and controlled range.
single_leg_curl|Seated single-leg machine knee flexion; verify machine permits unilateral use; both sides.
glute_bridge|Supine unloaded bilateral floor glute bridge; shoulders on floor, record foot placement.
bodyweight_calf|Standing unloaded bilateral heel raise, knees extended but not forced; stable support.
cable_crunch|Kneeling bilateral cable trunk flexion; record attachment and pulley.
band_pulldown|Bilateral band pulldown from verified overhead anchor; record grip and body position.
smith_bench|Flat bench under guided Smith bar; set safety stops and secure bench position.
smith_incline|Inclined bench under guided Smith bar; set safety stops, record angle.
single_cable_row|Seated single-arm cable row; complete prescribed reps each side, record stable seating support.
single_pulldown|Single-arm overhead cable pulldown; controlled elbow flexion and shoulder movement, both sides.
db_concentration|Seated single-arm supinated curl, elbow supported on inner thigh; both sides.
single_pushdown|Single-arm high-cable elbow extension using one handle, upper arm near torso; both sides.
smith_squat|Bilateral squat under guided Smith bar; set safety stops, do not step out with loaded bar.
machine_hip_thrust|Bilateral hip thrust on dedicated machine with secured pelvic pad, supported upper back.
machine_abduction|Seated bilateral machine hip abduction; thighs move away from midline.
machine_adduction|Seated bilateral machine hip adduction; thighs move toward midline.
db_rear_supported|Chest supported on incline bench; bilateral dumbbell reverse fly, record bench angle.
cable_rear_fly|Bilateral cable reverse fly, positioned so resistance opposes horizontal abduction; arms move outward/back.
db_weighted_crunch|Supine floor crunch with dumbbell held securely near chest, controlled trunk flexion.
machine_crunch|Seated abdominal crunch machine with resistance opposing trunk flexion, record machine/pad.
cable_wrist_curl|Single-arm cable wrist flexion with supported forearm, both sides; confirm support.
barbell_wrist_curl|Bilateral supinated barbell wrist flexion, supported forearms; confirm seat/support separately.
''';

/// Frozen text review of the 60 existing candidates against bundled asset
/// blob 61f8cb2fb0add9ffefac78a7bc38bcde5f70c0ca. FNV-1a is a drift check, not an authentication hash.
const _legacyReviews = '''
bench|0025|d2ac6a5b|text_compatible_pending_review|Name, equipment and written movement are broadly compatible; exact setup and media remain unverified.
db_press|0289|4ba147f1|text_compatible_pending_review|Name, equipment and written movement are broadly compatible; exact setup and media remain unverified.
pushup|0662|5f6f48a7|text_compatible_pending_review|Name, equipment and written movement are broadly compatible; exact setup and media remain unverified.
incline|0047|4465db65|text_compatible_pending_review|Name, equipment and written movement are broadly compatible; exact setup and media remain unverified.
db_incline|0314|4a503224|text_compatible_pending_review|Name, equipment and written movement are broadly compatible; exact setup and media remain unverified.
row|0861|b22c1dc2|text_compatible_pending_review|Name, equipment and written movement are broadly compatible; exact setup and media remain unverified.
db_row|0292|644e9bd8|text_compatible_pending_review|Name, equipment and written movement are broadly compatible; exact setup and media remain unverified.
pulldown|0198|c6c1fead|text_compatible_pending_review|Name, equipment and written movement are broadly compatible; exact setup and media remain unverified.
lateral|0334|ae7ac7f6|text_compatible_pending_review|Name, equipment and written movement are broadly compatible; exact setup and media remain unverified.
cable_lateral|0178|ab9fc1af|text_compatible_pending_review|Name, equipment and written movement are broadly compatible; exact setup and media remain unverified.
curl|0294|f47b0f5f|text_compatible_pending_review|Name, equipment and written movement are broadly compatible; exact setup and media remain unverified.
hammer|0313|3e451135|requires_variant_review|Instructions turn palms forward, conflicting with maintained neutral grip.
pushdown|0201|1e82026e|text_compatible_pending_review|Name, equipment and written movement are broadly compatible; exact setup and media remain unverified.
goblet|1760|2c2dab53|text_compatible_pending_review|Name, equipment and written movement are broadly compatible; exact setup and media remain unverified.
rdl|1459|e6cc7088|text_compatible_pending_review|Name, equipment and written movement are broadly compatible; exact setup and media remain unverified.
leg_curl|0599|5335fa11|requires_variant_review|Seated instructions describe curling upward; verify flexion direction, thigh restraint and pad.
prone_curl|0586|712dc826|text_compatible_pending_review|Name, equipment and written movement are broadly compatible; exact setup and media remain unverified.
calf|0417|24cbfa11|text_compatible_pending_review|Name, equipment and written movement are broadly compatible; exact setup and media remain unverified.
calf_machine|0605|520966ee|requires_variant_review|Instructions do not explicitly establish extended-knee setup for the regional exposure proxy.
bodyweight_calf|1373|26f6c1e9|text_compatible_pending_review|Name, equipment and written movement are broadly compatible; exact setup and media remain unverified.
barbell_rdl|0085|efe2bd22|text_compatible_pending_review|Name, equipment and written movement are broadly compatible; exact setup and media remain unverified.
barbell_wrist_curl|0126|ab7f4107|requires_variant_review|Instructions require seated forearm support not explicit in the core equipment requirement.
db_concentration|0297|67bb7cd0|text_compatible_pending_review|Name, equipment and written movement are broadly compatible; exact setup and media remain unverified.
fly|0227|7302baff|requires_variant_review|Facing the cable station is ambiguous for the stated forward adduction direction; verify pulley geometry.
rear_fly|0383|7ae95df2|text_compatible_pending_review|Name, equipment and written movement are broadly compatible; exact setup and media remain unverified.
ohp|0426|ec10fd85|text_compatible_pending_review|Name, equipment and written movement are broadly compatible; exact setup and media remain unverified.
incline_curl|0315|f2ffb32c|requires_variant_review|Incline bench described, but upper-arm position relative to torso not specified; regional rule requires exact setup.
preacher|0372|3b111567|text_compatible_pending_review|Name, equipment and written movement are broadly compatible; exact setup and media remain unverified.
overhead_tri|1722|79291df1|text_compatible_pending_review|Name, equipment and written movement are broadly compatible; exact setup and media remain unverified.
leg_press|0739|6e152ef8|text_compatible_pending_review|Name, equipment and written movement are broadly compatible; exact setup and media remain unverified.
squat|0043|48f75c74|text_compatible_pending_review|Name, equipment and written movement are broadly compatible; exact setup and media remain unverified.
leg_ext|0585|a3fb6769|text_compatible_pending_review|Name, equipment and written movement are broadly compatible; exact setup and media remain unverified.
adduction|0168|03e510fa|text_compatible_pending_review|Name, equipment and written movement are broadly compatible; exact setup and media remain unverified.
crunch|0274|49600666|text_compatible_pending_review|Name, equipment and written movement are broadly compatible; exact setup and media remain unverified.
shrug|0406|13be24a4|text_compatible_pending_review|Name, equipment and written movement are broadly compatible; exact setup and media remain unverified.
seated_calf|0594|eea3e869|requires_variant_review|Instructions specify only slightly bent knees, not the intended flexed-knee setup.
machine_incline|1299|848c9e08|requires_variant_review|Instructions do not establish an inclined press path; verify actual machine geometry.
pec_deck|0596|58f7bca8|text_compatible_pending_review|Name, equipment and written movement are broadly compatible; exact setup and media remain unverified.
chest_supported_row|0327|34fe38fa|text_compatible_pending_review|Name, equipment and written movement are broadly compatible; exact setup and media remain unverified.
machine_row|1350|2a59f62a|text_compatible_pending_review|Name, equipment and written movement are broadly compatible; exact setup and media remain unverified.
band_row|3144|200ed8a6|requires_variant_review|Instructions wrap the band around feet rather than use the verified safe anchor required by the core.
assisted_pullup|0017|2c64d2a3|requires_variant_review|Instructions omit counterweight mechanism and knee/foot support; assistance convention not established.
machine_lateral|0584|51ce9ed5|text_compatible_pending_review|Name, equipment and written movement are broadly compatible; exact setup and media remain unverified.
reverse_pec_deck|0602|1ec87f9f|text_compatible_pending_review|Name, equipment and written movement are broadly compatible; exact setup and media remain unverified.
machine_ohp|0603|7634e0d2|text_compatible_pending_review|Name, equipment and written movement are broadly compatible; exact setup and media remain unverified.
cable_curl|0868|6197f446|text_compatible_pending_review|Name, equipment and written movement are broadly compatible; exact setup and media remain unverified.
ez_curl|0447|cdbf37a1|text_compatible_pending_review|Name, equipment and written movement are broadly compatible; exact setup and media remain unverified.
hack_squat|0743|93f36de5|text_compatible_pending_review|Name, equipment and written movement are broadly compatible; exact setup and media remain unverified.
glute_bridge|3013|2b181baf|text_compatible_pending_review|Name, equipment and written movement are broadly compatible; exact setup and media remain unverified.
cable_crunch|0175|e62c6caf|text_compatible_pending_review|Name, equipment and written movement are broadly compatible; exact setup and media remain unverified.
band_pulldown|0974|7bcd8030|text_compatible_pending_review|Name, equipment and written movement are broadly compatible; exact setup and media remain unverified.
smith_bench|0748|5305ed18|text_compatible_pending_review|Name, equipment and written movement are broadly compatible; exact setup and media remain unverified.
smith_incline|0757|e29379c8|text_compatible_pending_review|Name, equipment and written movement are broadly compatible; exact setup and media remain unverified.
single_cable_row|0214|003dc6b3|requires_variant_review|Instructions alternate arms; verify prescribed per-side repetition accounting and seating support.
single_pulldown|3563|a4674d2c|text_compatible_pending_review|Name, equipment and written movement are broadly compatible; exact setup and media remain unverified.
smith_squat|0770|eb7e780b|requires_variant_review|Instructions say to step back from the rack with the guided bar; contradictory setup.
machine_abduction|0597|f09ea93f|requires_variant_review|Instructions incorrectly say to engage adductors while moving thighs away from midline.
machine_adduction|0598|f5832dcf|text_compatible_pending_review|Name, equipment and written movement are broadly compatible; exact setup and media remain unverified.
db_rear_supported|0326|a9bd3cc6|text_compatible_pending_review|Name, equipment and written movement are broadly compatible; exact setup and media remain unverified.
cable_rear_fly|0225|0e1036bc|requires_variant_review|Instructions pull handles toward the front of the body, conflicting with intended reverse fly.
''';

enum LegacyVariantStatus {
  textCompatiblePendingReview,
  requiresVariantReview,
  noCandidate,
  missing,
  ambiguous,
  changed,
}

class LegacyVariantReview {
  final String scientificId;
  final String? mobileId;
  final LegacyVariantStatus status;
  final String reason;
  const LegacyVariantReview(this.scientificId, this.mobileId, this.status, this.reason);
  bool get approved => false;
}

class ScientificVariant {
  final ScientificExercise exercise;
  final String definition;
  const ScientificVariant._(this.exercise, this.definition);
  String get scientificId => exercise.id;
  String get catalogId => '$scientificVariantNamespace$scientificId';
  String get name => exercise.name;
  String get pattern => const ExerciseKnowledge().mechanics(scientificId).pattern;
  String get status => 'defined_pending_review';
  bool get approved => false;
  String get fingerprint => sha256.convert(utf8.encode(jsonEncode([
    'gymapp-scientific-variant:v1', scientificCatalogVersion, catalogId, name,
    exercise.equipment.toList()..sort(), exercise.direct.toList()..sort(),
    exercise.indirect.toList()..sort(), exercise.compound, exercise.unilateral,
    exercise.evidence.toList()..sort(), pattern, definition,
  ]))).toString();
}

Map<String, ScientificVariant> _parseDefinitions() {
  final result = <String, ScientificVariant>{};
  for (final line in _definitions.trim().split('\n')) {
    final parts = line.split('|');
    if (parts.length != 2 || parts[1].trim().isEmpty ||
        !scientificCatalog.containsKey(parts[0]) || result.containsKey(parts[0])) {
      throw StateError('invalid scientific variant definition');
    }
    result[parts[0]] = ScientificVariant._(scientificCatalog[parts[0]]!, parts[1]);
  }
  if (result.length != scientificCatalog.length) throw StateError('incomplete variant registry');
  return Map.unmodifiable(result);
}

final scientificVariants = _parseDefinitions();

Map<String, List<String>> _parseReviews() {
  final result = <String, List<String>>{};
  for (final line in _legacyReviews.trim().split('\n')) {
    final parts = line.split('|');
    if (parts.length != 5 || result.containsKey(parts[0]) ||
        !scientificVariants.containsKey(parts[0]) ||
        !RegExp(r'^[a-f0-9]{8}$').hasMatch(parts[2]) ||
        !{'requires_variant_review','text_compatible_pending_review'}.contains(parts[3])) {
      throw StateError('invalid legacy variant review');
    }
    result[parts[0]] = List.unmodifiable(parts);
  }
  if (result.length + scientificUnresolvedReasons.length != scientificVariants.length ||
      result.keys.any(scientificUnresolvedReasons.containsKey)) {
    throw StateError('incomplete review dispositions');
  }
  return Map.unmodifiable(result);
}

final _reviews = _parseReviews();

String legacyVariantTextChecksum(ExerciseCatalogEntry entry) {
  final text = jsonEncode([entry.id, entry.name, entry.equipment, entry.target,
    entry.bodyPart, entry.secondaryMuscles, entry.instructions, entry.gifUrl]);
  var hash = 2166136261;
  for (final byte in utf8.encode(text)) {
    hash = ((hash ^ byte) * 16777619) & 0xffffffff;
  }
  return hash.toRadixString(16).padLeft(8, '0');
}

/// Fail closed on missing, duplicate, or changed source text. The existing
/// crosswalk stays a historical candidate index, not an activation authority.
class ScientificVariantRegistry {
  final ScientificCrosswalk _legacy;
  final Set<String> _mobileIds;

  ScientificVariantRegistry(Iterable<ExerciseCatalogEntry> mobile)
    : _legacy = ScientificCrosswalk(mobile),
      _mobileIds = Set.unmodifiable(mobile.map((e) => e.id));

  ScientificVariant? byCatalogId(String id) {
    if (!id.startsWith(scientificVariantNamespace) || _mobileIds.contains(id)) return null;
    final v = scientificVariants[id.substring(scientificVariantNamespace.length)];
    return v?.catalogId == id ? v : null;
  }

  LegacyVariantReview review(String scientificId) {
    if (!scientificVariants.containsKey(scientificId)) {
      throw const FormatException('unknown scientific exercise');
    }
    final row = _reviews[scientificId];
    if (row == null) {
      return LegacyVariantReview(scientificId, null, LegacyVariantStatus.noCandidate,
        scientificUnresolvedReasons[scientificId]!);
    }
    final link = _legacy.resolve(scientificId);
    if (link.status != ScientificLinkStatus.candidate) {
      final status = switch (link.status) {
        ScientificLinkStatus.missing => LegacyVariantStatus.missing,
        ScientificLinkStatus.ambiguous => LegacyVariantStatus.ambiguous,
        _ => LegacyVariantStatus.changed,
      };
      return LegacyVariantReview(scientificId, row[1], status, 'Legacy candidate unavailable or changed.');
    }
    if (link.entry!.id != row[1] ||
        legacyVariantTextChecksum(link.entry!) != row[2]) {
      return LegacyVariantReview(scientificId, row[1], LegacyVariantStatus.changed,
        'Legacy instructions, media reference or metadata changed.');
    }
    return LegacyVariantReview(scientificId, row[1],
      row[3] == 'requires_variant_review' ? LegacyVariantStatus.requiresVariantReview
        : LegacyVariantStatus.textCompatiblePendingReview, row[4]);
  }

  /// Legacy IDs are never accepted as canonical identities, even if the
  /// textual review is compatible. New records remain inactive pending M4e.
  bool canActivate(String id) => false;
}
