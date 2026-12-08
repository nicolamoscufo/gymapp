import 'catalog.dart';
import 'evidence.dart';

/// Exercise exposure proxies from Python v0.13 rules/regional.json.
/// These are not measurements of regional hypertrophy.
class RegionalExposureRule {
  final String parent;
  final String exercise;
  final List<String> evidence;
  final String limitation;
  const RegionalExposureRule(this.parent, this.exercise, this.evidence,
      this.limitation);
}

const regionalExposureRules = <String, RegionalExposureRule>{
  'upper_chest': RegionalExposureRule('chest', 'incline', ['E17'],
      'One of three sites favored incline; no exact optimal angle.'),
  'long_head_triceps': RegionalExposureRule('triceps', 'overhead_tri', ['E18'],
      'All measured heads may grow; no isolation.'),
  'biceps_brachii': RegionalExposureRule('biceps', 'incline_curl',
      ['E19', 'E26', 'E45'],
      'Dumbbell comparison only; no clear matched-cable advantage; not long vs short head.'),
  'brachialis': RegionalExposureRule('biceps', 'preacher', ['E19', 'E45'],
      'Biceps bucket is an elbow-flexor proxy, not a physiological set count.'),
  'brachioradialis': RegionalExposureRule('biceps', 'preacher', ['E19'],
      'Dumbbell comparison only; no universal superiority over hammer curls.'),
  'rectus_femoris': RegionalExposureRule('quads', 'leg_ext', ['E23', 'E46'],
      'Preserve glute and adductor exposure.'),
  'biarticular_hamstrings': RegionalExposureRule('hamstrings', 'leg_curl',
      ['E21'], 'Does not replace hip hinge or favor the monoarticular short head.'),
  'gastrocnemius': RegionalExposureRule('calves', 'calf_machine', ['E22'],
      'Soleus grew similarly; not a gastrocnemius head ranking.'),
};

void checkRegionalExposureRules() {
  for (final rule in regionalExposureRules.values) {
    final exercise = scientificCatalog[rule.exercise];
    if (exercise == null || !exercise.direct.contains(rule.parent)) {
      throw StateError('Invalid regional exposure rule');
    }
    resolveScientificEvidence(rule.evidence);
  }
}
