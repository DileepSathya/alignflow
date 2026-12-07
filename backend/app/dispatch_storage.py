"""Replayable PostgreSQL projection of completed MongoDB shipments."""


def save_dispatches(conn, order):
    sources = list(enumerate(order.get('batches') or [order], 1))
    for number, shipment in sources:
        if shipment.get('status') != 'dispatch_completed':
            continue
        shipping = shipment.get('shipping_details') or {}
        counts = shipment.get('packed_quantities') or shipment.get('quantities') or {}
        conn.execute(
            "INSERT INTO dispatches (order_id,batch_number,reference_number,aligner_count,"
            "upper_template_qty,lower_template_qty,template_qty,upper_aligner_qty,lower_aligner_qty,retainer_qty,"
            "ship_to_name,ship_to_address,ship_to_contact,dispatched_at,dispatched_by_name) "
            "VALUES (%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s) "
            "ON CONFLICT (order_id,batch_number) DO NOTHING",
            (order['order_id'], number, shipment.get('dispatch_reference_number'),
             shipment.get('dispatched_count', shipment.get('quantity', order.get('aligner_quantity'))),
             counts.get('upper_templates'), counts.get('lower_templates'), counts.get('templates'), counts.get('upper_aligners'),
             counts.get('lower_aligners'), counts.get('retainers'),
             shipping.get('clinic_name'), shipping.get('address'), shipping.get('contact'),
             shipment.get('dispatched_at'), shipment.get('dispatched_by')),
        )
