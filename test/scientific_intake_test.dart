import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gymapp/local_sqlite_store.dart';
import 'package:gymapp/scientific_core/catalog.dart';
import 'package:gymapp/scientific_core/mathematical_optimizer.dart';
import 'package:gymapp/scientific_core/prescription_audit.dart';
import 'package:gymapp/scientific_core/scientific_intake.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const inventory = {'dumbbell', 'bench', 'cable', 'pulldown', 'seated_curl'};

ScientificIntake intake({
  bool adult = true, bool clear = true, bool pain = false, bool confirmed = true,
  String age = '18-64', String exp = 'beginner', String recovery = 'good',
  int days = 4, int minutes = 80, int budget = 22,
  Set<String> equipment = inventory, Set<String> excluded = const {},
  Set<String> familiar = const {}, Map<String, int> targets = const {},
}) => ScientificIntake(
  adult: adult, healthClear: clear, acutePain: pain, confirmed: confirmed,
  ageBand: age, experience: exp, recovery: recovery,
  days: days, minutes: minutes, weeklySets: budget, equipment: equipment,
  excluded: excluded, familiar: familiar, directTargets: targets,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  test('all five frequencies use exact mandatory fixed-slot patterns', () {
    for (final d in [2,3,4,5,6]) {
      final x = intake(days: d).buildRequest();
      final template = x['template'] as List;
      expect(template.length, d);
      for (var i = 0; i < d; i++) {
        final slots = template[i] as List;
        expect(slots.map((s) => exercisePatterns[(s as List).first]),
          requiredScientificPatterns(d)[i]);
        for (final slot in slots) {
          expect((slot as List).every((id) =>
            inventory.containsAll(scientificCatalog[id]!.equipment)), isTrue);
        }
      }
      expect(const PrescriptionAudit().checkInputs(x['profile'], x['agreement']), isEmpty);
      expect(x['node_limit'], 20000);
      expect((x['agreement'] as Map)['history'], isNull);
      expect((x['agreement'] as Map)['priorities'], isEmpty);
    }
  });

  test('exclusions remove choices and familiarity remains an explicit preference', () {
    final x = intake(excluded: {'db_press'}, familiar: {'pushup'}).buildRequest();
    final template = x['template'] as List;
    expect(template.first.first, contains('pushup'));
    expect(template.first.first, isNot(contains('db_press')));
    expect(x['preferred'], ['pushup']);
  });

  test('local request deterministic and independent of insertion order', () {
    final a = intake(equipment: inventory, familiar: {'row','curl'}).buildRequest();
    final b = intake(equipment: inventory.toList().reversed.toSet(),
      familiar: {'curl','row'}).buildRequest();
    expect(jsonEncode(a), jsonEncode(b));
  });

  test('source sets copied immutably', () {
    final eq = {...inventory};
    final x = intake(equipment: eq);
    eq.clear();
    expect(x.equipment, inventory);
    expect(() => x.equipment.clear(), throwsUnsupportedError);
  });

  final invalid = <String, ScientificIntake>{
    'adult': intake(adult: false),
    'screening': intake(clear: false),
    'pain': intake(pain: true),
    'consent': intake(confirmed: false),
    'poor recovery': intake(recovery: 'poor'),
    'unknown recovery': intake(recovery: 'unknown'),
    'experience': intake(exp: 'invented'),
    'age': intake(age: 'invented'),
    'frequency': intake(days: 7),
    'duration': intake(minutes: 151),
    'beginner budget': intake(budget: 25),
    'experienced provisional budget': intake(exp: 'advanced', budget: 41),
    'budget below mandatory slots': intake(budget: 21),
    'invalid equipment': intake(equipment: {...inventory, 'invented'}),
    'incomplete inventory': intake(equipment: {}),
    'unavailable hinge': intake(excluded: {'rdl'}),
    'unknown exclusion': intake(excluded: {'invented'}),
    'conflicting familiarity': intake(excluded: {'curl'}, familiar: {'curl'}),
    'unknown familiarity': intake(familiar: {'invented'}),
    'unknown target': intake(targets: {'invented': 3}),
    'excess target': intake(targets: {'chest': 23}),
    'too many targets': intake(targets: {'chest':3, 'biceps':3, 'triceps':3}),
  };
  for (final e in invalid.entries) {
    test('intake blocks ${e.key}', () async {
      expect(e.value.buildRequest, throwsFormatException);
      final result = await e.value.generate([]);
      expect(result.status, 'blocked');
      expect(result.draftJson, isNull);
    });
  }

  test('explicit soft target does not manufacture specialization history', () {
    final x = intake(targets: {'biceps': 3}).buildRequest();
    expect(x['direct_targets'], {'biceps': 3});
    expect((x['agreement'] as Map)['priorities'], isEmpty);
    expect((x['agreement'] as Map)['history'], isNull);
  });

  test('local intake to audited draft to explicit SQLite archive end to end', () async {
    final store = LocalSqliteStore(factoryOverride: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath);
    addTearDown(store.close);
    final persistence = await store.scientific;
    final r = await intake().generate([]);
    expect(r.status, 'draft_review_required', reason: r.issues.join('; '));
    expect(r.audit!.volume!.totalSets, 22);
    expect(r.canActivate, isFalse);
    expect(await persistence.listDrafts(), isEmpty);
    final digest = await persistence.saveDraft(r.draftJson!,
      reviewedFingerprint: r.fingerprint!, now: DateTime(2026,12,7,12));
    expect((await persistence.loadDraft(digest))!.fingerprint, r.fingerprint);
    expect(await store.loadSchedules(), isEmpty);
    expect(await store.loadScheduleVersions(), isEmpty);
  });
}
