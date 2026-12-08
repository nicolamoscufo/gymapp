import 'dart:convert';

import '../exercise_catalog.dart';
import 'catalog.dart';
import 'mathematical_optimizer.dart';
import 'prescription_audit.dart';
import 'scientific_draft_gateway.dart';

/// Explicit local intake, with no inferred screening or training history.
/// Unknown-history general hypertrophy only; specialization is a separate
/// workflow and cannot be requested by a model through this object.
class ScientificIntake {
  final bool adult, healthClear, acutePain, confirmed;
  final String ageBand, experience, recovery;
  final int days, minutes, weeklySets;
  final Set<String> equipment, excluded, familiar;
  final Map<String, int> directTargets;

  ScientificIntake({
    required this.adult, required this.healthClear, required this.acutePain,
    required this.confirmed, required this.ageBand, required this.experience,
    required this.recovery, required this.days, required this.minutes,
    required this.weeklySets, required Set<String> equipment,
    required Set<String> excluded, required Set<String> familiar,
    Map<String, int> directTargets = const {},
  }) : equipment = Set.unmodifiable(equipment),
       excluded = Set.unmodifiable(excluded), familiar = Set.unmodifiable(familiar),
       directTargets = Map.unmodifiable(directTargets);

  static Set<String> get equipmentOptions => Set.unmodifiable(
    scientificCatalog.values.expand((e) => e.equipment).toSet(),
  );

  static const maxSearchNodes = 20000;

  Map<String, Object?> buildRequest() {
    if (!equipmentOptions.containsAll(equipment) ||
        !scientificCatalog.keys.toSet().containsAll(familiar) ||
        familiar.intersection(excluded).isNotEmpty ||
        directTargets.length > 2 ||
        directTargets.entries.any((e) => !scientificMuscles.contains(e.key) ||
            e.value < 1 || e.value > 30 || e.value > weeklySets)) {
      throw const FormatException('invalid inventory, preferences or optional targets');
    }
    final profile = {
      'adult': adult, 'health_clear': healthClear, 'acute_pain': acutePain,
      'experience': experience, 'days': days, 'minutes': minutes,
      'equipment': equipment.toList()..sort(),
      'excluded': excluded.toList()..sort(), 'recovery': recovery,
    };
    final agreement = {
      'confirmed': confirmed, 'weekly_sets': weeklySets,
      'priorities': <String>[], 'direct_floors': <String, int>{},
      'fractional_floors': <String, double>{}, 'direct_ceilings': <String, int>{},
      'regional_floors': <String, int>{}, 'age_band': ageBand,
      'history': null, 'familiar': familiar.toList()..sort(),
    };
    final issues = const PrescriptionAudit().checkInputs(profile, agreement);
    if (issues.isNotEmpty) throw FormatException(issues.join('; '));
    final groups = requiredScientificPatterns(days);
    List<String> alternatives(String pattern) {
      final ids = scientificCatalog.values.where((e) =>
        exercisePatterns[e.id] == pattern &&
        !excluded.contains(e.id) && equipment.containsAll(e.equipment)
      ).map((e) => e.id).toList()..sort();
      if (ids.isEmpty) throw FormatException('No supported option for $pattern');
      if (ids.length > 8) throw StateError('catalog exceeds fixed-slot bound');
      return ids;
    }
    final slots = groups.map((d) => d.length).fold<int>(0, (a, b) => a + b);
    if (weeklySets < slots || weeklySets > 4 * slots) {
      throw FormatException('Weekly set budget outside fixed-slot range $slots–${4 * slots}');
    }
    return {
      'profile': profile, 'agreement': agreement,
      'template': [for (final day in groups) [for (final p in day) alternatives(p)]],
      'direct_targets': Map<String, int>.of(directTargets),
      'preferred': familiar.toList()..sort(), 'balance_sessions': true,
      'session_fractional_caps': <String, double>{}, 'node_limit': maxSearchNodes,
    };
  }

  /// Deterministic path is available even without a downloaded LLM.
  /// Only local explicit intake reaches the optimizer.
  Future<ScientificDraftPreview> generate(Iterable<ExerciseCatalogEntry> catalog) async {
    try {
      return await const ScientificDraftGateway().prepare(
        toolSelection: '{"method":"optimize","args":{}}',
        localRequest: jsonEncode(buildRequest()), catalog: catalog);
    } on FormatException catch (err) {
      return ScientificDraftPreview('blocked', issues: [err.message]);
    }
  }
}
