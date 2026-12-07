# Scientific Core port — M2a (experimental)

Reference: GymApp Python scientific engine v0.13.0. This branch is isolated: no UI, LLM, persistence, runtime dependency, or default application behavior is changed.

## Implemented
- 80 exercise accounting records, 16 muscle groups, verified normalized FNV-1a checksum dfb29448 against Python source. These are selected fields, not the complete evidence/biomechanics database.
- Typed, immutable profile and prescription rows, direct/indirect/fractional volume (sensitivity weights 0, 0.5, 1), duration heuristic, structural validation, supported introductory 2–6 day templates.
- Bounded introductory draft API: adult screening, explicit confirmed weekly budget <=24, good recovery, age band. The plan is never saved. Older adults and undisclosed age require further review before future app integration.
- Python-derived golden expectations for all 5 frequencies; complete direct/indirect count fixture, unilateral timing, screening, invalid budget, tampering, immutable data.

## Not ported
Full independent prescription audit, regional evidence and floors, advanced generator/MILP, progression, recovery, intensification, scientific citations display, mobile exercise ID crosswalk, UI and SQLite integration. The evidence IDs are opaque references to Python v0.13, not proof of efficacy. Do not expose this module to users or plug it into the commit service until independent audit and identity mapping are implemented.

## Verification
Python reference functions were executed to derive the fixtures. Dart/Flutter SDK unavailable in the authoring container; Flutter tests and analysis must be run on CI or local SDK before merge. No claim of passing Dart tests or professional validation.

```sh
flutter pub get
flutter analyze
flutter test test/scientific_core_test.dart
flutter test
```

## Next gates
1. Confirm CI and expand parity fixtures (all rows, all catalog metadata, rejected inputs).
2. Reconcile stable exercise IDs with existing ExerciseCatalogRetriever, explicit ambiguous/unmapped states; never match by name alone. Import versioned scientific evidence metadata.
3. Port the full independent audit and compare every constraint, including maintenance floors and history.
4. Only then integrate a read-only draft adapter into AI Coach, preserving existing user confirmation, schedule versioning and local-only data. Keep scientific engine proposals separate from LLM output; verify again at persistence boundary.
5. Introduce advanced generation, solver options and progression as separate milestones with regression and on-device benchmarks.

Rollback: discard this feature branch; main has not been modified. No migration or existing storage changes.

## M2b — candidate identity crosswalk and selected evidence

- Mobile catalog snapshot: base commit d47d4e3b359d0864d862f9cd3ae23a03a8ce0fd3, asset blob 61f8cb2fb0add9ffefac78a7bc38bcde5f70c0ca, 1,319 entries.
- 23 explicit candidate links checked for unique stable IDs and exact name/equipment/target/bodyPart against this snapshot. 57 scientific IDs remain unmapped. A candidate is NOT an approved mapping: verify variant geometry, execution, equipment requirements and instructions before production use.
- Reverse lookup has no name fallback. Missing, duplicate or changed metadata returns a non-success status. No storage writes or historical ID changes.
- 14 selected evidence records (including E03 accounting rationale) cover all referenced IDs of the introductory core. Findings are condensed translations and review statuses are inherited from Python, not fresh full-text reviews; 76 of the 90 records remain to import.
- Six additional test cases cover real bundled catalog, identity collisions, missing and changed records, evidence completeness and unknown citations. Python golden fixtures re-executed and reproduced.
- Existing Flutter CI run 47794286468 failed at analyzer with 44 info-level material.dart deprecations, all outside the new core; tests skipped. Added separate scoped Scientific Core CI; existing full-app CI remains unchanged. Do not treat either check as passing before a successful run.
- Next: complete crosswalk with explicit variant review, implement independent prescription audit, add provenance and exercise mapping confirmation at the draft/persistence boundary. No UI or commit service changes yet.
