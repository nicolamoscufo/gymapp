import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gymapp/exercise_catalog.dart';
import 'package:gymapp/models/exercise.dart';
import 'package:gymapp/scientific_core/catalog.dart';
import 'package:gymapp/scientific_core/crosswalk.dart';
import 'package:gymapp/scientific_core/evidence.dart';

ExerciseCatalogEntry entry({
  String id = '0025', String name = 'Barbell Bench Press',
  String equipment = 'barbell', String target = 'pecs',
}) => ExerciseCatalogEntry(
  id: id, name: name, muscleGroup: MuscleGroup.chest,
  equipment: equipment, movementPattern: 'horizontal_push',
  bodyPart: 'chest', target: target, secondaryMuscles: const [],
  instructions: const [], gifUrl: '',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('real bundled catalog: candidate links are unique and metadata matches', () async {
    final catalog = await loadExerciseCatalog();
    final crosswalk = ScientificCrosswalk(catalog);
    expect(catalog.length, 1319);
    final linked = scientificCatalog.keys
        .map(crosswalk.resolve)
        .where((r) => r.status == ScientificLinkStatus.candidate)
        .toList();
    expect(linked.length, 60);
    expect(linked.map((r) => r.entry!.id).toSet().length, 60);
    for (final r in linked) {
      expect(crosswalk.reverse(r.entry!.id).scientificId, r.scientificId);
    }
    expect(crosswalk.resolve('incline_curl').status, ScientificLinkStatus.candidate);
    expect(scientificUnresolvedReasons.length, 20);
    expect(scientificUnresolvedReasons.keys.toSet(), scientificCatalog.keys.toSet().difference(linked.map((r) => r.scientificId).toSet()));
    for (final id in scientificUnresolvedReasons.keys) {
      expect(crosswalk.resolve(id).status, ScientificLinkStatus.unmapped);
      expect(scientificUnresolvedReasons[id], isNotEmpty);
    }
  });

  test('stable IDs only, no fuzzy or name-only fallback', () {
    final c = ScientificCrosswalk([entry(id: 'different')]);
    expect(c.resolve('bench').status, ScientificLinkStatus.missing);
    expect(c.reverse('different').status, ScientificLinkStatus.unmapped);
    expect(c.resolve('unknown').status, ScientificLinkStatus.unmapped);
  });

  test('duplicate mobile identity fails closed', () {
    final c = ScientificCrosswalk([entry(), entry()]);
    expect(c.resolve('bench').status, ScientificLinkStatus.ambiguous);
    expect(c.reverse('0025').entry, isNull);
  });

  test('changed catalog metadata fails closed', () {
    for (final e in [
      entry(name: 'Barbell Incline Bench Press'),
      entry(equipment: 'dumbbell'),
      entry(target: 'triceps'),
    ]) {
      final result = ScientificCrosswalk([e]).resolve('bench');
      expect(result.status, ScientificLinkStatus.changed);
      expect(result.entry, isNull);
    }
  });

  test('all exercise and general references resolve with limitations', () {
    expect(checkScientificEvidenceCoverage, returnsNormally);
    expect(scientificEvidence.length, 90);
    expect(scientificEvidence.values.map((r) => r.url).toSet().length, 88);
    final keys = scientificEvidence.keys.toList()..sort();
    var checksum = 2166136261;
    for (final id in keys) {
      final r = scientificEvidence[id]!;
      for (final b in utf8.encode('$id|${r.url}|${r.usable}\n')) {
        checksum = ((checksum ^ b) * 16777619) & 0xffffffff;
      }
    }
    expect(checksum, 0x14b95163);
    expect(scientificEvidence.values.where((r) => !r.usable).map((r) => r.id).toSet(),
        {'E35', 'E38', 'E39', 'E40', 'E41', 'E42', 'E43', 'E44', 'E53', 'E59'});
    for (final r in scientificEvidence.values.where((r) => !r.usable)) {
      expect(() => resolveScientificEvidence([r.id]), throwsFormatException);
    }
    for (final record in scientificEvidence.values) {
      expect(Uri.parse(record.url).scheme, 'https');
      expect(record.reviewStatus, isNotEmpty);
      expect(record.finding, isNotEmpty);
      expect(record.limitation, isNotEmpty);
    }
  });

  test('references are deduplicated and sorted; unknown IDs fail closed', () {
    expect(resolveScientificEvidence(['E05', 'E01', 'E05']).map((e) => e.id),
        ['E01', 'E05']);
    expect(() => resolveScientificEvidence(['E01', 'invented']), throwsFormatException);
  });
}
