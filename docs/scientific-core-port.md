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

## M2c / P4 — independent prescription audit

The Dart acceptance gate now ports the straight-set audit from Python v0.13: strict object/row schemas, explicit agreement, adult screening, recovery, volume budget and direct/fractional floors/ceilings, history eligibility, specialization, regional exposure and evidence IDs. It reuses the deterministic core to recompute quantities, not any quantities claimed by an LLM. All eight regional exposure proxies and their limitations are present, including evidence E45/E46 (16 of 90 references now imported). No extension techniques or unverified load fields are accepted.

Python reference audit tests: 27/27 passed; two golden audit outputs reproduced from Python (introductory and synthetic specialization). New Dart suite: two goldens, 34 adversarial mutations, and three additional tests for rule consistency, age flags/snapshot, malformed objects. CI for this change still must complete. Previous scientific-core CI run 47795017395 passed both scoped analysis and tests; full app CI run 47795017414 still failed due to 44 unrelated deprecation infos.

Differences / limitations: Dart accepts already-decoded objects and cannot detect duplicate keys lost by an upstream JSON decoder. It requires the exact supported profile keys (stricter than Python gate). Accepted inputs receive a canonical in-memory JSON snapshot, not Python's SHA-256 digest; no authorization token or persistence is implemented. Evidence registry is a selected inherited subset, with usable reference status inherited from Python, not fresh scientific verification. History is still declared, not derived or verified from SQLite. Regional exposure is an exercise-count proxy, not a physiological measurement. Do not log snapshots or treat a passing audit as approval to train. No app UI, LLM or storage integration; candidate exercise IDs are not approved mappings. Before exposing this path, implement strict raw JSON ingress, snapshot binding/digest, reviewed catalog crosswalk and confirmed history adapter, repeat audit at persistence boundary, and obtain independent validation.

## M2d / P5 — bounded weak-point specialization

Previous CI 47795967218: analyzer passed; 56 tests passed, one failed before calling the audit because the fixture attempted to write an int into a Map<String,double>. Corrected to 3.0 without relaxing the audit.

Implemented WeakPointSpecialization, a single-target single-set transfer within existing exercise rows. Baseline audit, explicit eligibility review and consent, stable declared 4–104 week history matching the recomputed baseline, equal weekly budget, explicit direct and fractional maintenance floors for every nonpriority muscle, preservation of earlier agreed constraints, all eight regional exposures, and independent candidate audit are required. Ranking: nonpriority fractional collateral, total estimated duration, deterministic recipient/donor row indices. No exercise deletion, addition, automatic application or load transfer. E15/E56 imported from the existing reference registry; 18/90 records now present. Floors are accounting constraints, not validated biological maintenance doses.

Reproduced Python v0.13 volume-trial example with the additional maintenance.review gate: 26 candidate transfers, 24 feasible; best cable_lateral -> curl, session 1; total 60 sets, 235 estimated minutes, biceps +1 and side_delts -1 in direct/fractional accounting, other muscle counts unchanged. Dart fixture checks this exact result. Added 23 Dart tests (golden, no-feasible, regional preservation, 19 invalid mutations, malformed objects). CI pending until a completed successful run.

Scope difference: mesocycle/plateau analysis is NOT ported, and eligibility_reviewed is a caller-supplied attestation rather than verified longitudinal data. This prototype is not a full port of volume_review.py; it combines its one-set search with stricter maintenance.py checks. Multi-priority and new exercise selection, approved ID mapping, SQLite and LLM integration, digest and strict raw JSON ingress remain pending. No UI or persisted data changes; do not merge on a failing CI.
