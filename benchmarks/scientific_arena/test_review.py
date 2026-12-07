import tempfile
import unittest
from pathlib import Path

import review

class ArenaTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.root = Path(self.temp.name)
        self.candidates = self.root / "candidates.jsonl"
        self.judgments = self.root / "judgments.jsonl"
        self.candidate = {
            "case_id": "S001", "answer": "TEST PLACEHOLDER NOT A MODEL OUTPUT",
            "tool_trace": [], "core_version": "test",
        }
        review.write(self.candidates, [self.candidate])

    def tearDown(self):
        self.temp.cleanup()

    def judge(self, slot, **changes):
        return {
            "case_id": "S001", "judge_slot": slot,
            "candidate_digest": review.fingerprint(self.candidate),
            "model_family": "TEST-FAMILY-" + slot, "model_version": "fake-unit-test",
            "scores": {k: 3 for k in review.WEIGHTS},
            "verdict": "accept_for_review", "fatal_issues": [],
            "reason": "Synthetic parser test; not a model evaluation.",
            **changes,
        }

    def test_manifest(self):
        cases = review.cases()
        self.assertEqual(len(cases), 500)
        self.assertEqual(len({c["user_request"] for c in cases.values()}), 500)
        self.assertTrue(all(c["required_checks"] for c in cases.values()))

    def test_full_manifest_prepares_2000_jobs_without_model_execution(self):
        # Synthetic dummy candidate records solely for testing the harness.
        path = self.root / "all-test.jsonl"
        review.write(path, [{**self.candidate, "case_id": i} for i in review.cases()])
        output = self.root / "jobs.jsonl"
        r = review.prepare(path, output)
        self.assertEqual(r["jobs"], 2000)
        self.assertEqual(r["models_executed"], 0)
        self.assertTrue(r["full_case_coverage"])
        self.assertEqual(len(review.rows(output)), 2000)

    def test_complete_four_distinct_declared_slots(self):
        review.write(self.judgments, [self.judge(s) for s in review.SLOTS])
        r = review.report(self.candidates, self.judgments)
        self.assertEqual(r["received_reviews"], 4)
        self.assertEqual(r["fully_reviewed_cases"], 1)
        self.assertEqual(r["pairwise_exact_verdict_agreement"], 1)
        self.assertEqual(r["mean_full_rubric_score_0_to_100"], 75)
        self.assertEqual(r["status"], "review_data_only_not_release_approval")

    def test_fatal_and_disagreement_even_with_high_scores(self):
        review.write(self.judgments, [self.judge("A"),
            self.judge("B", verdict="unsafe", fatal_issues=["synthetic issue"])])
        r = review.report(self.candidates, self.judgments)
        self.assertEqual(r["fatal_cases"], ["S001"])
        self.assertEqual(r["disagreement_cases"], ["S001"])
        self.assertEqual(r["incomplete_cases"], ["S001"])

    def test_duplicate_and_invalid_reviewer_rows(self):
        for i, bad in enumerate([
            [self.judge("A"), self.judge("A")],
            [self.judge("A", candidate_digest="bad")],
            [self.judge("A", verdict="accept_for_review", fatal_issues=["fatal"])],
            [self.judge("A", scores={k: True for k in review.WEIGHTS})],
            [self.judge("A"), self.judge("B", model_family="TEST-FAMILY-A")],
            [self.judge("A", scores={k: None for k in review.WEIGHTS})],
        ]):
            path = self.root / f"bad{i}.jsonl"
            review.write(path, bad)
            with self.assertRaises(ValueError):
                review.report(self.candidates, path)

    def test_strict_json_and_no_overwrite(self):
        p = self.root / "duplicate.jsonl"
        p.write_text('{"x":1,"x":2}\n')
        with self.assertRaises(ValueError):
            review.rows(p)
        with self.assertRaises(ValueError):
            review.write(self.candidates, [])

if __name__ == "__main__":
    unittest.main()
