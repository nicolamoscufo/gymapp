import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gymapp/scientific_core/crosswalk.dart';
import 'package:gymapp/scientific_core/scientific_draft_gateway.dart';
import 'package:gymapp/scientific_core/prescription_audit.dart';

import 'scientific_crosswalk_test.dart' as catalog_fixture;
import 'scientific_optimizer_test.dart' as optimizer_fixture;
import 'scientific_prescription_audit_test.dart' as audit_fixture;

const gateway = ScientificDraftGateway();
const base = '{"method":"base","args":{}}';
const optimize = '{"method":"optimize","args":{}}';

Map<String, dynamic> intake() => audit_fixture.fixture()..remove('plan');

void main() {
  test('base proposal uses only explicit local intake and independent audit', () async {
    final x = intake();
    final raw = jsonEncode(x);
    final r = await gateway.prepare(toolSelection: base, localRequest: raw,
        catalog: [catalog_fixture.entry()]);
    expect(r.status, 'draft_review_required', reason: r.issues.join('; '));
    expect(r.audit!.volume!.totalSets, 22);
    expect(r.fingerprint, hasLength(64));
    expect(r.canActivate, isFalse);
    expect(r.mapping.values, contains(ScientificLinkStatus.missing));
    expect(const PrescriptionAudit().auditJson(r.draftJson!).fingerprint, r.fingerprint);
    expect(jsonEncode(x), raw);
  });

  test('optimizer proposal uses local template and returns verified incumbent', () async {
    final x = optimizer_fixture.fixture();
    x['node_limit'] = 20000;
    final r = await gateway.prepare(toolSelection: optimize, localRequest: jsonEncode(x),
        catalog: []);
    expect(r.status, 'draft_review_required', reason: r.issues.join('; '));
    expect(r.solverStatus, 'restricted_model_optimal_requires_review');
    expect(r.audit!.volume!.totalSets, 24);
    expect(r.canActivate, isFalse);
    expect(r.fingerprint, isNotNull);
  });

  test('missing local consent never recovered from model output', () async {
    final x = intake();
    x['agreement']['confirmed'] = false;
    final r = await gateway.prepare(toolSelection: base, localRequest: jsonEncode(x),
        catalog: []);
    expect(r.status, 'blocked');
    expect(r.draftJson, isNull);
  });

  test('bounded unsuccessful optimizer never fabricates a draft', () async {
    final x = optimizer_fixture.fixture()..['node_limit'] = 1;
    final r = await gateway.prepare(toolSelection: optimize, localRequest: jsonEncode(x),
        catalog: []);
    expect(r.status, 'no_solution_verified');
    expect(r.draftJson, isNull);
  });

  for (final raw in [
    '{"method":"save","args":{}}',
    '{"method":"base","args":{"confirmed":true}}',
    '{"method":"base","method":"optimize","args":{}}',
    '{"method":"base","args":{},"profile":{}}',
    '{"method":"base","args":[]}',
  ]) {
    test('model selection rejected: $raw', () async {
      final r = await gateway.prepare(toolSelection: raw,
          localRequest: jsonEncode(intake()), catalog: []);
      expect(r.status, 'blocked');
      expect(r.draftJson, isNull);
      expect(r.canActivate, isFalse);
    });
  }

  test('local intake cannot contain an injected plan', () async {
    final r = await gateway.prepare(toolSelection: base,
      localRequest: jsonEncode(audit_fixture.fixture()), catalog: []);
    expect(r.status, 'blocked');
  });
}
