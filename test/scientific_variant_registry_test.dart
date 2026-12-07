import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gymapp/exercise_catalog.dart';
import 'package:gymapp/scientific_core/catalog.dart';
import 'package:gymapp/scientific_core/scientific_draft_gateway.dart';
import 'package:gymapp/scientific_core/variant_registry.dart';

import 'scientific_prescription_audit_test.dart' as fixture;

ExerciseCatalogEntry copyEntry(ExerciseCatalogEntry e, {
  String? id, List<String>? instructions, String? gifUrl,
}) => ExerciseCatalogEntry(
  id: id ?? e.id, name: e.name, muscleGroup: e.muscleGroup,
  equipment: e.equipment, movementPattern: e.movementPattern,
  bodyPart: e.bodyPart, target: e.target,
  secondaryMuscles: List.of(e.secondaryMuscles),
  instructions: instructions ?? List.of(e.instructions), gifUrl: gifUrl ?? e.gifUrl,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late List<ExerciseCatalogEntry> catalog;
  setUpAll(() async { catalog = await loadExerciseCatalog(); });

  test('80 canonical definitions cover exact scientific IDs with unique fingerprints', () {
    final r = ScientificVariantRegistry(catalog);
    expect(scientificVariants.keys.toSet(), scientificCatalog.keys.toSet());
    expect(scientificVariants.length, 80);
    expect(scientificVariants.values.map((v) => v.catalogId).toSet().length, 80);
    expect(scientificVariants.values.map((v) => v.fingerprint).toSet().length, 80);
    for (final v in scientificVariants.values) {
      expect(v.catalogId, 'scientific-v013-${v.scientificId}');
      expect(v.fingerprint, matches(r'^[a-f0-9]{64}$'));
      expect(v.definition, isNotEmpty);
      expect(v.pattern, isNotEmpty);
      expect(v.exercise, same(scientificCatalog[v.scientificId]));
      expect(r.byCatalogId(v.catalogId), same(v));
      expect(v.approved, isFalse);
      expect(r.canActivate(v.catalogId), isFalse);
    }
    expect(() => scientificVariants.clear(), throwsUnsupportedError);
  });

  test('real bundled source: all legacy text checksums match, dispositions exhaustive', () {
    expect(catalog.length, 1319);
    final r = ScientificVariantRegistry(catalog);
    final reviews = scientificVariants.keys.map(r.review).toList();
    expect(reviews.where((x) => x.status == LegacyVariantStatus.textCompatiblePendingReview).length, 46);
    expect(reviews.where((x) => x.status == LegacyVariantStatus.requiresVariantReview).length, 14);
    expect(reviews.where((x) => x.status == LegacyVariantStatus.noCandidate).length, 20);
    expect(reviews.every((x) => !x.approved && x.reason.isNotEmpty), isTrue);
    expect(reviews.where((x) => x.mobileId != null).map((x) => x.mobileId).toSet().length, 60);
  });

  test('contradictory hammer instructions cannot qualify as a verified variant', () {
    final r = ScientificVariantRegistry(catalog).review('hammer');
    expect(r.status, LegacyVariantStatus.requiresVariantReview);
    expect(r.mobileId, '0313');
    expect(r.reason, contains('neutral grip'));
    expect(scientificVariants['hammer']!.definition, contains('neutral grip maintained'));
  });

  test('missing legacy candidate retains a distinct canonical definition', () {
    final r = ScientificVariantRegistry(catalog);
    expect(r.review('slider_curl').status, LegacyVariantStatus.noCandidate);
    expect(r.review('slider_curl').mobileId, isNull);
    expect(r.byCatalogId('scientific-v013-slider_curl')!.definition, contains('sliding heel curl'));
  });

  test('legacy ID and name are never canonical lookup keys', () {
    final r = ScientificVariantRegistry(catalog);
    expect(r.byCatalogId('0025'), isNull);
    expect(r.byCatalogId('bench'), isNull);
    expect(r.byCatalogId('scientific-v013-unknown'), isNull);
    expect(r.byCatalogId('scientific-v013-BENCH'), isNull);
    expect(() => r.review('unknown'), throwsFormatException);
  });

  test('changed instructions invalidate the previously reviewed text', () {
    final bench = catalog.singleWhere((e) => e.id == '0025');
    final changed = copyEntry(bench, instructions: [...bench.instructions, 'Changed setup']);
    expect(ScientificVariantRegistry([changed]).review('bench').status, LegacyVariantStatus.changed);
  });

  test('changed media reference invalidates text review even with unchanged instructions', () {
    final bench = catalog.singleWhere((e) => e.id == '0025');
    final changed = copyEntry(bench, gifUrl: '${bench.gifUrl}?changed=1');
    expect(ScientificVariantRegistry([changed]).review('bench').status, LegacyVariantStatus.changed);
  });

  test('missing and duplicate IDs fail closed', () {
    final bench = catalog.singleWhere((e) => e.id == '0025');
    expect(ScientificVariantRegistry([]).review('bench').status, LegacyVariantStatus.missing);
    expect(ScientificVariantRegistry([bench, bench]).review('bench').status, LegacyVariantStatus.ambiguous);
  });

  test('collision with bundled namespace prevents canonical resolution', () {
    final bench = catalog.singleWhere((e) => e.id == '0025');
    final collision = copyEntry(bench, id: 'scientific-v013-bench');
    final r = ScientificVariantRegistry([bench, collision]);
    expect(r.byCatalogId('scientific-v013-bench'), isNull);
    expect(r.canActivate('scientific-v013-bench'), isFalse);
  });

  test('audited draft exposes canonical identities and reviews without activation', () async {
    final x = fixture.fixture()..remove('plan');
    final r = await const ScientificDraftGateway().prepare(
      toolSelection:'{"method":"base","args":{}}',
      localRequest:jsonEncode(x), catalog:catalog);
    expect(r.status,'draft_review_required',reason:r.issues.join('; '));
    expect(r.variants.keys.toSet(),r.mapping.keys.toSet());
    expect(r.legacyReviews.keys.toSet(),r.mapping.keys.toSet());
    expect(r.variants.values.every((v) => !v.approved),isTrue);
    expect(r.canActivate,isFalse);
    expect(() => r.variants.clear(),throwsUnsupportedError);
    expect(() => r.legacyReviews.clear(),throwsUnsupportedError);
  });

  test('draft generation fails closed on canonical identity collision', () async {
    final x = fixture.fixture()..remove('plan');
    final bench = catalog.singleWhere((e) => e.id == '0025');
    final collisions = scientificVariants.values.map((v) => copyEntry(bench,id:v.catalogId));
    final r = await const ScientificDraftGateway().prepare(
      toolSelection:'{"method":"base","args":{}}',
      localRequest:jsonEncode(x), catalog:[...catalog,...collisions]);
    expect(r.status,'blocked');
    expect(r.draftJson,isNull);
    expect(r.canActivate,isFalse);
  });
}
