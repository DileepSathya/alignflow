"""Replayable PostgreSQL projection of completed MongoDB shipments."""


def save_dispatches(conn, order):
    sources = list(enumerate(order.get('batches') or [order], 1))
    for number, shipment in sources:
        if shipment.get('status') != 'dispatch_completed':
            continue
        shipping = shipment.get('shipping_details') or {}
        conn.execute(
            "INSERT INTO dispatches (order_id,batch_number,reference_number,aligner_count,"
            "ship_to_name,ship_to_address,ship_to_contact,dispatched_at,dispatched_by_name) "
            "VALUES (%s,%s,%s,%s,%s,%s,%s,%s,%s) "
            "ON CONFLICT (order_id,batch_number) DO NOTHING",
            (order['order_id'], number, shipment.get('dispatch_reference_number'),
             shipment.get('dispatched_count', shipment.get('quantity', order.get('aligner_quantity'))),
             shipping.get('clinic_name'), shipping.get('address'), shipping.get('contact'),
             shipment.get('dispatched_at'), shipment.get('dispatched_by')),
        )
