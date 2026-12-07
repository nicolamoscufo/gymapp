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
