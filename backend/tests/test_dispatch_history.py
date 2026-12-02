import unittest
from unittest.mock import Mock, patch

from app import main


class DispatchHistoryTests(unittest.TestCase):
    def test_partial_final_and_legacy_quantities(self):
        shipped = {"status": "dispatch_completed", "quantity": 4, "dispatched_count": 4}
        store = Mock()
        store.find.return_value.sort.return_value = [
            {"order_id": "partial", "aligner_quantity": 10, "batches": [
                shipped, {"status": "qc_approved", "quantity": 6}]},
            {"order_id": "requested", "aligner_quantity": 10,
             "dispatch_mode": "first_batch_only", "batches": [shipped]},
            {"order_id": "final", "aligner_quantity": 4, "batches": [shipped]},
            {"order_id": "legacy", "aligner_quantity": 4, "status": "dispatch_completed"},
        ]
        with patch.object(main, "order_store", return_value=store):
            rows = main.dispatched_orders(user={"role": "dispatch"})["orders"]
        store.find.assert_called_once_with({"$or": [
            {"status": "dispatch_completed"},
            {"batches": {"$elemMatch": {"status": "dispatch_completed"}}}]})
        self.assertEqual([row["aligner_quantity"] for row in rows], [10, 10, 4, 4])
        self.assertEqual([(row["dispatched_count"], row["remaining_count"],
                           row["next_batch_number"], row["next_batch_status"]) for row in rows],
                         [(4, 6, 2, "qc_approved"), (4, 6, 2, "awaiting_batch_request"),
                          (4, 0, None, None), (4, 0, None, None)])

    def test_queue_requires_earliest_unshipped_batch_approval(self):
        store = Mock()
        store.find.return_value.sort.return_value = [
            {"order_id": "locked", "status": "qc_approved", "batches": [
                {"status": "manufactured"}, {"status": "qc_approved"}]},
            {"order_id": "ready", "status": "qc_approved", "batches": [
                {"status": "dispatch_completed"}, {"status": "qc_approved"}]},
            {"order_id": "legacy", "status": "qc_approved"},
        ]
        with patch.object(main, "order_store", return_value=store):
            rows = main.dispatch_orders(user={"role": "dispatch"})["orders"]
        self.assertEqual([row["order_id"] for row in rows], ["ready", "legacy"])
