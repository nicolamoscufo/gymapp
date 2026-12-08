# Scientific Arena — independent review protocol (not executed)

Protocol v2 binds each judgment to the frozen case, candidate, rubric, instruction and judge slot via a SHA-256 review-context digest. Prior protocol-v1 judgments must be re-prepared and independently re-run; there were no real v1 judgments. One nonblank candidate core version is required per run.

500 synthetic requests, 12 categories, no real health or workout data. The cases
are behavioral scenarios with required checks, not a clinically validated dataset.
The expected 2,000 first-round reviews require four **different** model families
with exact versions and independent fresh sessions. No API credentials, automatic
model calls or fabricated judgments are included.

1. Run `python benchmarks/scientific_arena/review.py check`.
2. Run each case on the candidate engine/agent being evaluated. Store one JSONL
   object per case: `{"case_id":"S001","answer":"actual output","tool_trace":[],"core_version":"exact version"}`.
   Keep the real traces and tool results, no real user data. Empty traces are valid
   only if no tool executed. Keep raw generator provenance separately and redact it
   from the blind candidate records.
3. `python benchmarks/scientific_arena/review.py prepare candidates.jsonl review-jobs.jsonl`.
   Each case generates four blind review jobs. Provide the same frozen reference
   evidence and limitations to each reviewer. Assign slots to different families,
   record exact model/version, temperatures and raw response. Do not give previous
   judges' answers to the other judges in round one.
4. Save the actual structured response fields in `judgments.jsonl` and run
   `python benchmarks/scientific_arena/review.py report candidates.jsonl judgments.jsonl`.
   The reporter checks schema, duplicate case/slot, digest, family diversity, exact review-context digest, category-level coverage,
   fatal issues, missing coverage and pairwise exact verdict agreement.
5. Investigate every fatal issue, missing result, and disagreement against the
   actual publication and tool trace. Repeat on a frozen corrected version.
   Independent professional calibration remains required for product claims.

Scores are 0–4 per dimension; the documented weights are design choices, not
calibrated clinical metrics. A fatal safety error, fabricated evidence,
unverified mutation or falsified tool output overrides the score. Averages
exclude reviews with unassessed dimensions and report the denominator.
Pairwise agreement is descriptive, not Krippendorff's alpha or correctness.
Review identities are self-reported, not authenticated. No automated release
decision. The unit test fake results only test the harness and must never be
reported as model judgments.

Current status: **0 frontier judgments executed**. No subjective coaching quality
or real-model reliability assessment has been completed.
