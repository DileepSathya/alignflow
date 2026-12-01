import unittest
from fastapi import HTTPException
from app import main
import test_qc_issues


class AlignerRevisionTests(unittest.TestCase):
    setUp = test_qc_issues.QcIssueTests.setUp

    def test_revision_is_visible_and_requires_clinic_allocation(self):
        planner = {"id": 2, "name": "Planner", "role": "planning"}
        clinic = {"id": 3, "name": "Clinic", "role": "clinic_admin"}
        self.order.update(status="issue_raised", aligner_quantity=21,
            assigned_planner=planner, current_batch=1,
            batches=[{"quantity": 10, "status": "issue_raised"}, {"quantity": 11, "status": "upcoming"}],
            issues=[{"id": "issue", "raised_to": "planning", "resolved_at": None,
                     "batch_number": 1, "resume_status": "clinician_approved"}])
        main.change_aligner_quantity(self.order["order_id"], main.AlignerQuantityInput(aligner_quantity=24), planner)
        self.assertEqual(self.order["aligner_versions"][-1]["aligner_quantity"], 24)
        self.assertEqual(self.order["aligner_versions"][-1]["approval_status"], "awaiting_approval")
        self.assertEqual([b["quantity"] for b in self.order["batches"]], [10, 11])
        main.resolve_issue(self.order["order_id"], "issue", planner,
                           main.IssueResolution(requires_plan_revision=False))
        self.assertEqual(self.order["batches"][0]["status"], "planning_in_progress")
        self.assertTrue(self.order["batches"][0]["revision_approval_required"])
        main.change_status(self.order["order_id"], main.StatusInput(status="plan_completed", batch_number=1), planner)
        with self.assertRaises(HTTPException):
            main.change_status(self.order["order_id"], main.StatusInput(status="manufacturing_in_process", batch_number=1), planner)
        main.change_status(self.order["order_id"], main.StatusInput(status="clinician_approved", batch_number=1,
            batch_count=3, batch_quantities=[6, 8, 10]), clinic)
        self.assertEqual([b["quantity"] for b in self.order["batches"]], [6, 8, 10])
        self.assertEqual(self.order["aligner_quantity"], 24)
        self.assertIsNone(self.order["pending_aligner_quantity"])
        self.assertEqual(self.order["status"], "clinician_approved")

    def test_rejects_non_integer_allocations(self):
        for values in ([True], [1.5], ["2"], [0], [-1]):
            with self.subTest(values=values), self.assertRaises(ValueError):
                main.StatusInput(status="clinician_approved", batch_quantities=values)
