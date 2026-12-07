import 'dart:convert';
import 'dart:isolate';

import '../exercise_catalog.dart';
import 'crosswalk.dart';
import 'engine.dart';
import 'integrity.dart';
import 'mathematical_optimizer.dart';
import 'prescription_audit.dart';
import 'variant_registry.dart';

class ScientificDraftPreview {
  final String status;
  final List<String> issues;
  final PrescriptionAuditResult? audit;
  final Map<String, ScientificLinkStatus> mapping;
  final String? solverStatus;
  final Map<String, ScientificVariant> variants;
  final Map<String, LegacyVariantReview> legacyReviews;

  ScientificDraftPreview(this.status, {
    List<String> issues = const [],
    this.audit,
    Map<String, ScientificLinkStatus> mapping = const {},
    this.solverStatus,
    Map<String, ScientificVariant> variants = const {},
    Map<String, LegacyVariantReview> legacyReviews = const {},
  }) : issues = List.unmodifiable(issues),
       mapping = Map.unmodifiable(mapping),
       variants = Map.unmodifiable(variants),
       legacyReviews = Map.unmodifiable(legacyReviews);

  /// No candidate association is an approved variant. Do not route this
  /// object into the legacy AI program commit service.
  bool get canActivate => false;
  String? get fingerprint => audit?.fingerprint;
  String? get draftJson => audit?.inputSnapshot;
}

/// Experimental proposal tool boundary. The LLM can only select a method;
/// the separately supplied local intake is never taken from model output.
/// No persistence, consent manufacture, or schedule mutation in this class.
class ScientificDraftGateway {
  const ScientificDraftGateway();

  static ScientificDraftPreview _blocked(String reason) =>
      ScientificDraftPreview('blocked', issues: [reason]);

  Future<ScientificDraftPreview> prepare({
    required String toolSelection,
    required String localRequest,
    required Iterable<ExerciseCatalogEntry> catalog,
  }) async {
    try {
      final selection = StrictScientificJson.decode(toolSelection);
      if (selection is! Map || selection.length != 2 ||
          !selection.containsKey('method') || !selection.containsKey('args') ||
          selection['args'] is! Map || (selection['args'] as Map).isNotEmpty ||
          !{'base', 'optimize'}.contains(selection['method'])) {
        return _blocked('only an empty-argument proposal method may be selected');
      }
      final method = selection['method'] as String;
      final request = StrictScientificJson.decode(localRequest);
      if (request is! Map || !request.containsKey('profile') ||
          !request.containsKey('agreement')) {
        return _blocked('explicit local profile and agreement required');
      }
      const gate = PrescriptionAudit();
      final errors = gate.checkInputs(request['profile'], request['agreement']);
      if (errors.isNotEmpty) {
        return ScientificDraftPreview('blocked', issues: errors);
      }
      final p = request['profile'] as Map;
      final agreement = request['agreement'] as Map;
      PrescriptionAuditResult? report;
      String? solver;
      if (method == 'base') {
        if (request.length != 2 || agreement['history'] != null ||
            (agreement['priorities'] as List).isNotEmpty ||
            (agreement['regional_floors'] as Map).isNotEmpty) {
          return _blocked('base route is introductory only');
        }
        final profile = ScientificProfile(
          adult: p['adult'] as bool, healthClear: p['health_clear'] as bool,
          acutePain: p['acute_pain'] as bool, experience: p['experience'] as String,
          days: p['days'] as int, minutes: p['minutes'] as int,
          equipment: Set<String>.from(p['equipment'] as List),
          excluded: Set<String>.from(p['excluded'] as List),
          recovery: p['recovery'] as String,
        );
        final plan = const ScientificCore().introductoryDraft(profile,
          confirmed: agreement['confirmed'] as bool,
          weeklySets: agreement['weekly_sets'] as int,
          ageBand: agreement['age_band'] as String);
        report = gate.audit({
          'profile': p, 'agreement': agreement,
          'plan': [for (final day in plan) [for (final row in day) row.toJson()]],
        });
      } else {
        // Capture only the bounded JSON request, not the widget, gateway
        // or model instance. The optimizer enforces its complete schema.
        final result = await Isolate.run(() =>
          const MathematicalOptimizer().optimize(StrictScientificJson.decode(localRequest)));
        solver = result.status;
        report = result.audit;
        if (report == null) {
          return ScientificDraftPreview(result.status,
            issues: result.issues, solverStatus: solver);
        }
      }
      final raw = report.inputSnapshot;
      if (raw == null) return ScientificDraftPreview('blocked', issues: report.issues);
      final verified = gate.auditJson(raw);
      if (verified.fingerprint != report.fingerprint || verified.inputSnapshot == null) {
        return _blocked('independent audit mismatch');
      }
      final plan = (jsonDecode(raw) as Map)['plan'] as List;
      final entries = catalog.toList();
      final crosswalk = ScientificCrosswalk(entries);
      final registry = ScientificVariantRegistry(entries);
      final variants = <String, ScientificVariant>{};
      final reviews = <String, LegacyVariantReview>{};
      final links = <String, ScientificLinkStatus>{};
      for (final day in plan) {
        for (final row in day as List) {
          final id = (row as Map)['exercise'] as String;
          links[id] = crosswalk.resolve(id).status;
          final variant = registry.byCatalogId('$scientificVariantNamespace$id');
          if (variant == null) {
            return _blocked('scientific variant identity unavailable or collides with legacy catalog');
          }
          variants[id] = variant;
          reviews[id] = registry.review(id);
        }
      }
      return ScientificDraftPreview('draft_review_required',
        audit: verified, mapping: links, solverStatus: solver,
        variants: variants, legacyReviews: reviews);
    } on FormatException catch (err) {
      return _blocked(err.message);
    }
  }
}
