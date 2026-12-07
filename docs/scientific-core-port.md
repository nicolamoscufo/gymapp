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

## M2e / P6 — bounded mathematical optimization

Fixed two curly-brace lints in weak_point_specialization.dart. Scientific Core CI run 47799679106 then passed analyzer and all 80 existing tests. The full application CI remains separately blocked by pre-existing Flutter deprecation infos. Original Python MILP tests: 16/16 passed locally.

Implemented MathematicalOptimizer, a bounded integer branch-and-bound search over explicit slots and 1–4 sets per slot. Each slot contains 1–8 same-pattern alternatives; exact required patterns from Python selection.GROUPS, optional complementary patterns may be included as fixed slots. The 80 exercise-to-pattern associations were ported from rules/exercises.json. Exclusions, equipment, per-session half-set caps, duration, weekly budget, and independent PrescriptionAudit constraints are hard gates. The lexicographic objective is weighted direct-target error, optional exact-second duration spread, then preference/familiarity row penalty. Search prunes safe direct-floor and primary-objective bounds; node limit 1–200,000. Distinguishes restricted-model proof from bounded feasible incumbent and no verified solution. No claim of global workout optimality. No new dependencies or solver service.

Reference test: exhaustive Python enumeration, 22 mandatory slots, two first-slot exercise alternatives and two extra sets (24 total), 506 allocations, all audited feasible. Best objective [0,396,74], minutes [31,24,30,24] up to symmetric ties, direct chest/biceps/triceps 3/3/2. New Dart tests compare objective and validate integrity, bounded-search status, caps, malformed inputs and infeasibility. New workflow run must pass before claiming Dart equivalence.

Scope: not the full SciPy MILP model, optional rows are not chosen automatically, and alternatives must be supplied by a trusted caller. Exactness only for the fixed template and accepted prescriptions. Node count is not a wall-clock guarantee; performance on actual Android devices and isolate/cancellation are not yet tested. Profile/agreement preflight is not approval; accepted candidate must pass the full audit. No automatic application, no SQLite/LLM/UI integration, no approved crosswalk. Keep experimental branch unmerged.

## M2f / P7 — adaptive progression

Optimizer analyzer error at the integer lower bound fixed by explicit conversion of math.min to int. CI 47801198436 passed scoped analysis and 107 tests; full application CI remains separately blocked. Python quality.py/design.py: 53 tests passed (33+20). Reproduced three reference decisions: external load 10 -> 10.5 kg, knee-to-toe push-up, counterweight 20 -> 19 kg.

Implemented AdaptiveProgression.externalLoad and nonLoad. Full independent prescription audit, current screening/check-in, two distinct comparable date-bound per-set observations, exact audit snapshot binding, same setup/unit/resistance, ROM and technique, RIR, pain and recovery vetoes, confirmed available resistance options. Supports external loads and explicit knee/toe or counterweight variants; other modes require manual review. Eight progression evidence entries imported from existing Python registry (26/90 total); claims/limitations inherited, not a fresh literature review. E92 is general time-efficiency context, not direct validation of assisted-pull-up progression.

Dart differences: canonical in-memory audit snapshot replaces Python SHA-256, strict check-in enums for both paths, unsupported bodyweight/band/slider/pull-up modes rejected from external-load path, bounded setup string and positive loads <=10000, at most 256 distinct options. These are engineering guards, not clinical or physiological bounds. The caller must supply the actual latest two observations and trustworthy check-in; no authentication, SQLite history adapter or current clock verification yet. Do not persist snapshots in logs, transmit them to LLMs, or treat a decision as authorization. No automatic changes. Intensity overlays, longitudinal mesocycle analysis and calendar/recovery review are not included. New CI must complete before claiming Dart parity.

## M2g / P8 — recovery and mesocycle intelligence

Prior Scientific Core CI 47801752541 completed with no analyzer issues and 153/153 tests passed. Python regression executed locally: test_workflow_mesocycle.py (33), test_selection_longitudinal.py (27), test_coaching.py (26), total 86/86 passed. Reproduced recovery and mesocycle reference cases from v0.13: two recent low sleep scores give recovery review (weekly median remains 4); complete improving histories give maintain_and_monitor; biceps flat at 100 gives discussion of one bounded change; a concurrent chest decline vetoes it.

Implemented RecoveryIntelligence (seven consecutive daily observations, last-three-day repeated flags, per-rating medians, explicit pain/symptom screens; requires current as_of date). MesocycleIntelligence (4–8 week block, rolling four-week comparable histories per exposed muscle, recent recovery/adherence/decline veto, missing data prevents eligibility). LongitudinalVolumeTrial recomputes both reviews, derives the baseline from the audited mesocycle and passes only an eligible target and separate consent to the existing one-set transfer search; no caller-supplied eligibility flag or alternative baseline permitted. All return proposals/review decisions only. Low-level WeakPointSpecialization remains experimental and must not be exposed directly through the app or LLM.

Six source records added verbatim/condensed from existing Python evidence registry (E28/E29/E52/E54/E68/E69); 32/90 now present. No new literature review. 55 additional Dart tests: recovery (20), mesocycle (24), longitudinal trial (11); 208 total planned. CI pending. Python uses plan digest; Dart compares full canonical audit snapshot in memory, a stricter comparison but not an authenticated log. Do not persist snapshots or send them to LLMs. Current date, latest weekly logs, comparability and performance indices must be supplied by a trusted local adapter; the present prototype does not derive them from SQLite or verify wall-clock week alignment. Subjective ratings, 85% adherence, ±2% performance, 7-day and 4-week windows are policy heuristics, not validated biological thresholds. No readiness score, clinical diagnosis, automatic deload or increase. No app/runtime integration or merge. General CI deprecation blocker remains separate.

## M2h / P9 — advanced intensity engine

Prior Scientific Core CI 47803410205 completed with no analyzer issues and 208 tests passed. Python v0.13 test_advanced.py (26) and test_quality.py (33) rerun: 59/59 passed. All three quality.overlay fixtures reproduced: 62 weekly straight sets, session estimate 70 minutes; drop and rest_pause 72 minutes (+2), superset 69 minutes (-1). No baseline change. Exact protocol parameters inherited, not claimed optimal.

Implemented AdvancedIntensityEngine.propose and immutable IntensityReview. Full baseline audit; one existing session and explicit supported purpose/consent; current pain, recovery, local/systemic fatigue and adherence screens; daily RecoveryIntelligence review for the current trusted as_of date; explicit setup confirmation and no-active-overlay attestation. Superset requires two adjacent equal-set noncompeting isolation rows (>=2 sets), preserves longer rest, 30s transition per round. Time estimate reproduces Python rounding; positive sub-minute savings do not round up. Drop/rest_pause restricted to advanced trainees, one supported stable isolation row with RIR <=2, one optional extension after the last set, stop before pain or technique deterioration. Six exercise IDs are ported exactly from the extended_set_eligible catalog field. Drop: nominal 20% reduction, 20s transition, max 8 extra reps; rest_pause: 20s pause, unchanged load, max 5 extra reps; stop RIR 1. No forced reps, invented absolute loads, or extra straight-set count. Extension effort remains unquantified. Only time-efficiency is accepted for supersets and optional variety for extensions. Six existing evidence records (E09/E10/E11/E12/E80/E87) imported with inherited limitations, 38/90 now present; E10/E80/E87/E92 are context, not evidence for the exact protocol. No new literature audit.

44 new Dart test cases (three Python goldens and eligibility, current/daily recovery veto, consent, malformed data, unsupported exercises and pair overlap, timing, immutability, no-stacking gates). 252 total planned; CI pending. Stricter than Python quality.overlay: trusted current date, daily review, explicit equipment/setup feasibility and no-active-overlay attestations required. These flags do not authenticate equipment or existing overlays; the future local adapter must check them against the active session. No overlay composition, storage, timer or workout logging integration yet. Progression and mesocycle must exclude noncomparable intensity-method logs; existing straight-set audit still rejects modified technique rows. No automatic application or main merge. Full-app CI blocker remains separate.

## M2i / P10 — exercise execution and biomechanics

Prior Scientific Core CI 47805622757 passed all 252 tests and analysis. Reran Python v0.13 test_biomechanics.py (21) and test_design.py (20), all 41 passed. Copied the 80 execution and biomechanics records as compact Dart groups, including 21 pattern cue groups, 16 specific variant notes, and 80 qualitative joint-context/resistance-family entries. Verified the expanded normalized metadata read back from GitHub against Python FNV-1a checksum c8f13524 (all 80 match); not a cryptographic signature or scientific validation. The 64 other notes remain generic. Every torque curve is explicitly unknown without setup and geometry. E07/E08/E34 transferred from inherited registry, 41/90 records.

BiomechanicalEngine.compare returns qualitative differences, shared bookkeeping, and all eight tracked regional exposure differences. substitute requires explicit confirmation, one-based row/day, full baseline and candidate audits under the exact unchanged profile/agreement. Preserves dose, all direct and indirect counts, tracked regional exposures, budget, equipment/exclusions and duration; rebuilds evidence IDs; never transfers load. Infeasible or unavailable baseline is not repaired by this path; the Python legacy substitution had the same limitation. New ExerciseDesignReviewer returns descriptive density, execution cues, pattern overlap, low time buffer, priority order and historical exposure, never a quality score or hypertrophy prediction. Python goldens: introductory review 27/24/27/24 minutes and 6/5/6/5 sets; bench-dumbbell to pushup unchanged duration; cable row to unilateral dumbbell row 28/24/27/24 min. 24 new Dart test cases (276 expected total); latest CI must finish before claiming parity. No current literature re-review, professional validation, UI, SQLite or AI Coach integration. No production merge.
