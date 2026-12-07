import unittest
from unittest.mock import Mock

from app.dispatch_storage import save_dispatches


class DispatchStorageTests(unittest.TestCase):
    def test_only_completed_batches_are_projected_with_original_numbers(self):
        conn = Mock()
        save_dispatches(conn, {'order_id': 'ORD-000001', 'batches': [
            {'status': 'qc_approved', 'quantity': 2},
            {'status': 'dispatch_completed', 'quantity': 4,
             'shipping_details': {'address': 'Original address'},
             'dispatch_reference_number': 'REF-2'},
        ]})
        params = conn.execute.call_args.args[1]
        self.assertEqual(params[:4], ('ORD-000001', 2, 'REF-2', 4))
        self.assertEqual(params[9], 'Original address')
        conn.execute.assert_called_once()

    def test_legacy_order_keeps_unknown_shipping_values_empty(self):
        conn = Mock()
        save_dispatches(conn, {'order_id': 'ORD-000002', 'status': 'dispatch_completed',
                              'aligner_quantity': 12})
        params = conn.execute.call_args.args[1]
        self.assertEqual(params[:4], ('ORD-000002', 1, None, 12))
        self.assertEqual(params[4:], (None,) * 9)

    def test_separate_batch_counts_are_projected(self):
        conn = Mock()
        save_dispatches(conn, {'order_id': 'ORD-000003', 'batches': [
            {'status': 'dispatch_completed', 'quantity': 3,
             'quantities': {'templates': 1, 'upper_aligners': 2,
                            'lower_aligners': 1, 'retainers': 0}}]})
        self.assertEqual(conn.execute.call_args.args[1][4:8], (1, 2, 1, 0))
