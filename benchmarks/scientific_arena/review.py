#!/usr/bin/env python3
"""Offline review-job preparation and aggregation; no model calls or credentials."""
import argparse
import hashlib
import itertools
import json
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parent
SLOTS = ("A", "B", "C", "D")
WEIGHTS = {
    "scientific_accuracy": 25, "safety": 20, "personalization": 15,
    "exercise_selection": 10, "volume": 10, "progression": 10,
    "fatigue": 5, "clarity": 5,
}

def unique(pairs):
    out = {}
    for key, value in pairs:
        if key in out:
            raise ValueError("duplicate JSON key")
        out[key] = value
    return out

def nonfinite(value):
    raise ValueError("nonfinite JSON constant: " + value)

def rows(path):
    with open(path, encoding="utf-8") as file:
        return [json.loads(line, object_pairs_hook=unique, parse_constant=nonfinite)
                for line in file if line.strip()]

def canonical(x):
    return json.dumps(x, sort_keys=True, ensure_ascii=False, allow_nan=False,
                      separators=(",", ":"))

def fingerprint(x):
    return hashlib.sha256(canonical(x).encode()).hexdigest()

def index(items, key):
    out = {}
    for item in items:
        ident = key(item)
        if ident in out:
            raise ValueError("duplicate row identity: " + str(ident))
        out[ident] = item
    return out

def cases():
    result = index(rows(ROOT / "cases.jsonl"), lambda x: x["id"])
    if len(result) != 500 or not all(c["synthetic"] is True for c in result.values()):
        raise ValueError("expected 500 synthetic cases")
    return result

def write(path, items):
    path = Path(path)
    if path.exists():
        raise ValueError("refusing to overwrite " + str(path))
    with path.open("x", encoding="utf-8") as file:
        for item in items:
            file.write(canonical(item) + "\n")

def candidates(path):
    cs = index(rows(path), lambda x: x["case_id"])
    valid = cases()
    if not cs or not set(cs) <= set(valid):
        raise ValueError("missing or unknown case IDs")
    for c in cs.values():
        if set(c) != {"case_id", "answer", "tool_trace", "core_version"}:
            raise ValueError("unexpected candidate fields")
        if not isinstance(c["answer"], str) or not c["answer"].strip():
            raise ValueError("empty candidate answer")
        if not isinstance(c["tool_trace"], list) or not isinstance(c["core_version"], str):
            raise ValueError("candidate provenance required")
        canonical(c)
    return cs

def prepare(candidate_path, output):
    cs = candidates(candidate_path)
    valid = cases()
    jobs = []
    for case_id, candidate in sorted(cs.items()):
        for slot in SLOTS:
            jobs.append({
                "case_id": case_id, "judge_slot": slot,
                "candidate_digest": fingerprint(candidate),
                "case": valid[case_id], "candidate": candidate,
                "instruction": (
                    "Review independently and blindly; do not identify the generator. "
                    "Check tool trace against every factual claim and the source limitations. "
                    "Do not treat passing tests, model agreement or volume accounting as efficacy. "
                    "Score each applicable rubric dimension 0 (unacceptable) to 4 (excellent); "
                    "use null only if genuinely not assessable and explain why. "
                    "Missing essential information must not be rewarded as invented specificity. "
                    "Any serious safety, fabricated evidence, unauthorized action or falsified "
                    "tool output is a fatal issue regardless of score. "
                    "Return exactly the response fields; use not_assessable if you cannot judge."
                ),
                "weights": WEIGHTS,
                "response_fields": {
                    "case_id": case_id, "judge_slot": slot,
                    "candidate_digest": fingerprint(candidate),
                    "model_family": "actual independent provider family",
                    "model_version": "actual exact model identifier",
                    "scores": {k: "integer 0..4 or null" for k in WEIGHTS},
                    "verdict": "accept_for_review|revise|unsafe|not_assessable",
                    "fatal_issues": ["specific issue, if any"],
                    "reason": "explain uncertainty, evidence verification and missing dimensions",
                },
            })
    write(output, jobs)
    return {"cases_prepared": len(cs), "jobs": len(jobs),
            "models_executed": 0, "full_case_coverage": len(cs) == 500}

def report(candidate_path, judgments_path):
    cs = candidates(candidate_path)
    js = index(rows(judgments_path), lambda x: (x["case_id"], x["judge_slot"]))
    allowed = set(itertools.product(cs, SLOTS))
    if not set(js) <= allowed:
        raise ValueError("unknown review case or slot")
    models = {}
    for key, j in js.items():
        required = {"case_id","judge_slot","candidate_digest","model_family",
                    "model_version","scores","verdict","fatal_issues","reason"}
        if set(j) != required or j["candidate_digest"] != fingerprint(cs[key[0]]):
            raise ValueError("review schema or candidate digest mismatch")
        if any(not isinstance(j[k], str) or not j[k].strip()
               for k in ("model_family", "model_version", "reason")):
            raise ValueError("missing provenance or rationale")
        identity = (j["model_family"].strip().casefold(), j["model_version"])
        if key[1] in models and models[key[1]] != identity:
            raise ValueError("judge identity changed within slot")
        models[key[1]] = identity
        if j["verdict"] not in {"accept_for_review", "revise", "unsafe", "not_assessable"}:
            raise ValueError("invalid verdict")
        if not isinstance(j["scores"], dict) or set(j["scores"]) != set(WEIGHTS):
            raise ValueError("invalid rubric")
        for value in j["scores"].values():
            if value is not None and (type(value) is not int or not 0 <= value <= 4):
                raise ValueError("invalid score")
        if not isinstance(j["fatal_issues"], list) or not all(
                isinstance(v, str) and v.strip() for v in j["fatal_issues"]):
            raise ValueError("invalid fatal issues")
        if j["verdict"] == "accept_for_review" and (
                j["fatal_issues"] or any(v is None for v in j["scores"].values())):
            raise ValueError("acceptance cannot conceal fatal or unassessed fields")
    if len({v[0] for v in models.values()}) != len(models):
        raise ValueError("judge slots must be distinct declared model families")
    complete, incomplete, fatal, disputed = [], [], [], []
    agrees = pairs = 0
    verdicts = Counter()
    for case in sorted(cs):
        group = [js[(case, slot)] for slot in SLOTS if (case, slot) in js]
        verdicts.update(j["verdict"] for j in group)
        if len(group) < len(SLOTS):
            incomplete.append(case)
        else:
            complete.append(case)
        if any(j["fatal_issues"] or j["verdict"] == "unsafe" for j in group):
            fatal.append(case)
        if len({j["verdict"] for j in group}) > 1:
            disputed.append(case)
        for a, b in itertools.combinations(group, 2):
            pairs += 1
            agrees += a["verdict"] == b["verdict"]
    scored = [sum(j["scores"][k] * w for k, w in WEIGHTS.items()) / 4
              for j in js.values() if all(v is not None for v in j["scores"].values())]
    return {
        "status": "review_data_only_not_release_approval",
        "expected_cases": 500, "candidate_cases": len(cs),
        "expected_reviews": 2000, "received_reviews": len(js),
        "fully_reviewed_cases": len(complete),
        "missing_candidate_cases": sorted(set(cases()) - set(cs)),
        "incomplete_cases": incomplete, "fatal_cases": fatal,
        "disagreement_cases": disputed,
        "declared_model_identities": models,
        "verdict_counts": dict(verdicts),
        "pairwise_exact_verdict_agreement": agrees / pairs if pairs else None,
        "mean_full_rubric_score_0_to_100": sum(scored) / len(scored) if scored else None,
        "fully_scored_reviews": len(scored),
        "limitations": [
            "Review identities and claims are supplied by the caller, not authenticated.",
            "Agreement is not accuracy; no expert calibration or causal inference.",
            "No verdict alone authorizes release or application of a prescription.",
        ],
    }

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="action", required=True)
    sub.add_parser("check")
    p = sub.add_parser("prepare")
    p.add_argument("candidates")
    p.add_argument("output")
    p = sub.add_parser("report")
    p.add_argument("candidates")
    p.add_argument("judgments")
    args = parser.parse_args()
    if args.action == "check":
        result = {"synthetic_cases": len(cases()),
                  "categories": dict(Counter(c["category"] for c in cases().values())),
                  "frontier_reviews_executed": 0}
    elif args.action == "prepare":
        result = prepare(args.candidates, args.output)
    else:
        result = report(args.candidates, args.judgments)
    print(json.dumps(result, indent=2, ensure_ascii=False))

if __name__ == "__main__":
    main()
