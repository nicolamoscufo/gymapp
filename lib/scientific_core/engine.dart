import 'catalog.dart';

const _coverage = <String>{
  'chest', 'back', 'quads', 'hamstrings', 'glutes', 'calves',
  'side_delts', 'biceps', 'triceps', 'abs',
};
const _generalEvidence = <String>{'E01', 'E04', 'E05', 'E06'};

class ScientificProfile {
  final bool adult;
  final bool healthClear;
  final bool acutePain;
  final String experience;
  final int days;
  final int minutes;
  final Set<String> equipment;
  final Set<String> excluded;
  final String recovery;

  ScientificProfile({
    required this.adult,
    required this.healthClear,
    required this.acutePain,
    required this.experience,
    required this.days,
    required this.minutes,
    required Set<String> equipment,
    required Set<String> excluded,
    required this.recovery,
  }) : equipment = Set.unmodifiable(equipment),
       excluded = Set.unmodifiable(excluded);

  void check() {
    if (!adult || !healthClear || acutePain) {
      throw const FormatException('Outside scope or screening incomplete');
    }
    if (!{'beginner', 'intermediate', 'advanced'}.contains(experience) ||
        days < 2 || days > 6 || minutes < 20 || minutes > 150 ||
        !scientificCatalog.keys.toSet().containsAll(excluded) ||
        !{'good', 'poor', 'unknown'}.contains(recovery)) {
      throw const FormatException('Invalid scientific profile');
    }
  }

  bool available(ScientificExercise e) =>
      !excluded.contains(e.id) && equipment.containsAll(e.equipment);
}

class ScientificSet {
  final String exercise;
  final int sets;
  final int minReps;
  final int maxReps;
  final int rir;
  final int rest;
  final String technique;
  final Set<String> evidence;

  ScientificSet({
    required this.exercise,
    required this.sets,
    required this.minReps,
    required this.maxReps,
    required this.rir,
    required this.rest,
    required this.technique,
    required Set<String> evidence,
  }) : evidence = Set.unmodifiable(evidence);

  Map<String, Object> toJson() => {
    'exercise': exercise, 'sets': sets, 'reps': [minReps, maxReps],
    'rir': rir, 'rest': rest, 'technique': technique,
    'evidence': evidence.toList()..sort(),
  };
}

typedef ScientificPlan = List<List<ScientificSet>>;

class ScientificVolume {
  final Map<String, int> direct;
  final Map<String, int> indirect;
  final int totalSets;
  final int extendedSets;

  ScientificVolume._(Map<String, int> d, Map<String, int> i,
      this.totalSets, this.extendedSets)
      : direct = Map.unmodifiable(d), indirect = Map.unmodifiable(i);

  // The indirect weight is an accounting heuristic, not biological efficacy.
  Map<String, double> fractional([double weight = 0.5]) {
    if (!weight.isFinite || weight < 0 || weight > 1) {
      throw const FormatException('Invalid indirect weight');
    }
    return {
      for (final m in direct.keys) m: direct[m]!.toDouble() + weight * indirect[m]!,
    };
  }
}

class ScientificCore {
  const ScientificCore();

  ScientificExercise _exercise(String id) =>
      scientificCatalog[id] ?? (throw FormatException('Unknown exercise: $id'));

  Set<String> expectedEvidence(String id) =>
      {..._generalEvidence, ..._exercise(id).evidence};

  ScientificSet _entry(String id, ScientificProfile profile) {
    final e = _exercise(id);
    return ScientificSet(
      exercise: id, sets: 1,
      minReps: e.compound ? 6 : 10,
      maxReps: e.compound ? 12 : 20,
      rir: profile.experience == 'beginner' ? 3 : 2,
      rest: e.compound ? 180 : 120,
      technique: 'straight',
      evidence: expectedEvidence(id),
    );
  }

  int estimateMinutes(List<ScientificSet> day) {
    var seconds = 480;
    for (final row in day) {
      final e = _exercise(row.exercise);
      seconds += 120 + row.sets * row.maxReps * 4 *
          (e.unilateral ? 2 : 1) + (row.sets - 1) * row.rest;
      if (row.technique != 'straight') seconds += 120;
    }
    return (seconds / 60).ceil();
  }

  ScientificVolume volume(ScientificPlan plan) {
    final d = {for (final m in scientificMuscles) m: 0};
    final i = Map<String, int>.of(d);
    var total = 0;
    var extended = 0;
    for (final day in plan) {
      for (final row in day) {
        final e = _exercise(row.exercise);
        if (row.sets < 1 || row.sets > 5) {
          throw const FormatException('Invalid set count');
        }
        total += row.sets;
        if (row.technique != 'straight') extended++;
        for (final m in e.direct) { d[m] = d[m]! + row.sets; }
        for (final m in e.indirect) { i[m] = i[m]! + row.sets; }
      }
    }
    return ScientificVolume._(d, i, total, extended);
  }

  // Structural parity with Python engine.validate; not the full prescription audit.
  List<String> validate(ScientificProfile profile, ScientificPlan plan) {
    profile.check();
    if (plan.length != profile.days) return ['wrong number of days'];
    final errors = <String>[];
    for (var k = 0; k < plan.length; k++) {
      final day = plan[k];
      if (day.isEmpty) { errors.add('empty day'); continue; }
      final seen = <String>{};
      var validDose = true;
      for (final row in day) {
        final id = row.exercise;
        final e = scientificCatalog[id];
        if (e == null) {
          errors.add('unknown exercise'); validDose = false; continue;
        }
        if (!seen.add(id)) errors.add('duplicate $id on day ${k + 1}');
        if (!profile.available(e)) errors.add('unavailable/excluded $id');
        if (row.sets < 1 || row.sets > 5 ||
            row.minReps < 5 || row.maxReps > 30 ||
            row.minReps > row.maxReps || row.rir < 1 || row.rir > 4 ||
            row.rest < 90 || row.rest > 360) {
          errors.add('invalid dose $id'); validDose = false; continue;
        }
        if (e.compound && row.rest < 120) errors.add('short compound rest $id');
        if (profile.experience == 'beginner' && row.rir < 2) {
          errors.add('beginner effort $id');
        }
        if (row.technique != 'straight') {
          errors.add('use explicit session overlay for techniques: $id');
          validDose = false;
        }
        final expected = expectedEvidence(id);
        if (row.evidence.length != expected.length ||
            !row.evidence.containsAll(expected)) {
          errors.add('evidence mismatch $id');
        }
      }
      if (validDose && estimateMinutes(day) > profile.minutes) {
        errors.add('day ${k + 1}: exceeds time budget');
      }
    }
    if (errors.isEmpty) {
      final v = volume(plan).fractional();
      final missing = _coverage.where((m) => v[m]! <= 0).toList()..sort();
      if (missing.isNotEmpty) errors.add('coverage gap: ${missing.join(", ")}');
    }
    return errors;
  }

  // A candidate only. No persistence or model call is made.
  ScientificPlan baseCandidate(ScientificProfile profile) {
    profile.check();
    if (profile.recovery == 'poor' || profile.experience != 'beginner') {
      throw const FormatException('Reassess recovery or provide experienced baseline');
    }
    const upper = [
      ['db_press', 'bench', 'pushup'], ['row', 'db_row'], ['pulldown', 'pullup'],
      ['lateral', 'cable_lateral'], ['curl', 'hammer'], ['pushdown', 'db_tri'],
    ];
    const lower = [
      ['goblet', 'leg_press', 'squat'], ['rdl'],
      ['leg_curl', 'prone_curl', 'slider_curl'], ['calf', 'calf_machine'], ['crunch'],
    ];
    final push = [upper[0], upper[3], upper[5]];
    final pull = [upper[1], upper[2], upper[4]];
    final groups = switch (profile.days) {
      2 => [[...upper, ...lower], [...upper, ...lower]],
      3 => [
        [...upper.take(5), ...lower.take(2)],
        [...upper.take(2), upper[5], ...lower.skip(2)],
        [...upper.skip(2), ...lower.take(2), ...lower.skip(3)],
      ],
      4 => [upper, lower, upper, lower],
      5 => [push, pull, lower, upper, lower],
      6 => [push, pull, lower, push, pull, lower],
      _ => throw StateError('Unsupported number of days'),
    };
    String choose(List<String> options) {
      for (final id in options) {
        if (profile.available(_exercise(id))) return id;
      }
      throw FormatException('No supported option for ${options.join("/")}');
    }
    final plan = <List<ScientificSet>>[
      for (final day in groups)
        List.unmodifiable([for (final options in day) _entry(choose(options), profile)]),
    ];
    final errors = validate(profile, plan);
    if (errors.isNotEmpty) throw FormatException(errors.join('; '));
    return List.unmodifiable(plan);
  }

  // Bounded M2a API: introductory adult beginner, no history or specialization.
  // This is NOT a replacement for Python's full independent prescription audit.
  // The output remains a draft and is never persisted.
  ScientificPlan introductoryDraft(ScientificProfile profile, {
    required bool confirmed, required int weeklySets, required String ageBand,
  }) {
    if (!confirmed || profile.recovery != 'good' ||
        !{'18-64', '65+', 'not_disclosed'}.contains(ageBand) ||
        weeklySets < 1 || weeklySets > 24) {
      throw const FormatException('Explicit introductory agreement required');
    }
    final plan = baseCandidate(profile);
    if (volume(plan).totalSets != weeklySets) {
      throw const FormatException('Weekly budget mismatch');
    }
    return plan;
  }
}
