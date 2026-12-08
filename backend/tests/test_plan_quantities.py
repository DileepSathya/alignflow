import unittest
from datetime import timedelta

from fastapi import HTTPException
from app import main
import test_scanner_workflow as scanner
PLANNER = scanner.PLANNER
MARKETING = scanner.MARKETING


class PlanQuantitiesTests(unittest.TestCase):
    setUp = scanner.ScannerTests.setUp
    update = scanner.ScannerTests.update

    def test_counts_saved_per_version_and_submitted_without_total(self):
        self.doc.update(status="planning_in_progress", scanner_approved=True, assigned_planner=PLANNER,
                        plan_versions=[{"version": 1}, {"version": 2}])
        counts = main.PlanQuantitiesInput(templates=1, upper_aligners=12,
                                         lower_aligners=10, retainers=2)
        main.save_plan_quantities(self.doc["order_id"], 2, counts, PLANNER)
        self.assertNotIn("quantities", self.doc["plan_versions"][0])
        self.assertEqual(self.doc["plan_versions"][1]["quantities"], counts.model_dump())
        main.change_status(self.doc["order_id"], main.StatusInput(status="plan_completed"), PLANNER)
        self.assertEqual(self.doc["status"], "plan_completed")
        self.assertNotIn("aligner_quantity", self.doc)

    def test_rejects_historical_edits_and_missing_counts(self):
        self.doc.update(status="planning_in_progress", scanner_approved=True, assigned_planner=PLANNER,
                        plan_versions=[{"version": 1}, {"version": 2}])
        counts = main.PlanQuantitiesInput(templates=0, upper_aligners=0,
                                         lower_aligners=0, retainers=0)
        with self.assertRaises(HTTPException):
            main.save_plan_quantities(self.doc["order_id"], 1, counts, PLANNER)
        with self.assertRaises(HTTPException):
            main.save_plan_quantities(self.doc["order_id"], 2, counts, MARKETING)
        with self.assertRaises(HTTPException):
            main.change_status(self.doc["order_id"], main.StatusInput(status="plan_completed"), PLANNER)

    def test_counts_require_nonnegative_integers(self):
        for value in (-1, True, 1.5, "2"):
            with self.subTest(value=value), self.assertRaises(ValueError):
                main.PlanQuantitiesInput(templates=value, upper_aligners=1,
                                         lower_aligners=1, retainers=0)

    def test_doctor_review_locks_latest_plan_counts(self):
        self.doc.update(status="plan_completed", scanner_approved=True, plan_versions=[{"version": 1}])
        counts = main.PlanQuantitiesInput(templates=1, upper_aligners=2,
                                         lower_aligners=2, retainers=0)
        with self.assertRaises(HTTPException) as caught:
            main.save_plan_quantities(self.doc["order_id"], 1, counts, PLANNER)
        self.assertEqual(caught.exception.status_code, 409)
        self.assertNotIn("quantities", self.doc["plan_versions"][0])

    def test_open_planning_issue_allows_counts_only_in_new_version(self):
        raised_at = main.now()
        self.doc.update(status="issue_raised", issues=[{
            "id": "planning-issue", "raised_to": "planning", "resolved_at": None, "at": raised_at,
        }], plan_versions=[{
            "version": 1, "created_at": (raised_at - timedelta(minutes=1)).isoformat(),
        }])
        counts = main.PlanQuantitiesInput(templates=1, upper_aligners=2,
                                         lower_aligners=2, retainers=0)
        with self.assertRaises(HTTPException) as caught:
            main.save_plan_quantities(self.doc["order_id"], 1, counts, PLANNER)
        self.assertEqual(caught.exception.status_code, 409)
        self.doc["plan_versions"].append({
            "version": 2, "created_at": (raised_at + timedelta(seconds=1)).isoformat(),
        })
        main.save_plan_quantities(self.doc["order_id"], 2, counts, PLANNER)
        self.assertEqual(self.doc["plan_versions"][-1]["quantities"], counts.model_dump())

    def test_first_batch_and_next_request_track_separate_remaining_counts(self):
        planned = dict(templates=2, upper_aligners=3, lower_aligners=2, retainers=1)
        self.doc.update(status="plan_completed", scanner_approved=True, assigned_planner=PLANNER,
                        issues=[], plan_versions=[{"version": 1, "quantities": planned}])
        first = main.PlanQuantitiesInput(templates=1, upper_aligners=2,
                                         lower_aligners=0, retainers=0)
        main.change_status(self.doc["order_id"],
                           main.StatusInput(status="clinician_approved", quantities=first), MARKETING)
        self.assertEqual(self.doc["batches"][0]["quantities"], first.model_dump())
        self.assertEqual(self.doc["dispatch_mode"], "plan_counts")
        self.doc["batches"][0]["status"] = "dispatch_completed"
        self.doc["status"] = "awaiting_batch_request"
        remaining = main.remaining_plan_counts(self.doc)
        self.assertEqual(remaining, dict(templates=1, upper_aligners=1,
                                         lower_aligners=2, retainers=1))
        with self.assertRaises(HTTPException):
            main.request_batch(self.doc["order_id"], main.BatchRequestInput(
                batch_number=2, quantities=main.PlanQuantitiesInput(
                    templates=2, upper_aligners=0, lower_aligners=0, retainers=0)), MARKETING)
        main.request_batch(self.doc["order_id"], main.BatchRequestInput(
            batch_number=2, quantities=main.PlanQuantitiesInput(**remaining)), MARKETING)
        self.assertEqual(self.doc["batches"][1]["plan_version"], 1)
        self.assertFalse(any(main.remaining_plan_counts(self.doc).values()))
