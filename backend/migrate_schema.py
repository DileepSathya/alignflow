"""Apply the additive schema and replay completed shipments. Run from backend."""
from pathlib import Path

import psycopg
from app.main import settings, orders
from app.dispatch_storage import save_dispatches
from app.opportunities import SCHEMA as OPPORTUNITY_SCHEMA


def main():
    with psycopg.connect(settings.database_url) as conn:
        conn.execute(Path(__file__).with_name('app').joinpath('schema.sql').read_text())
        conn.execute(OPPORTUNITY_SCHEMA.read_text(encoding='utf-8'))
    missing = []
    migrated = 0
    for order in orders.find({'$or': [
        {'status': 'dispatch_completed'},
        {'batches.status': 'dispatch_completed'},
    ]}):
        with psycopg.connect(settings.database_url) as conn:
            if not conn.execute('SELECT 1 FROM patient_orders WHERE order_id=%s',
                                (order['order_id'],)).fetchone():
                missing.append(order['order_id'])
                continue
            save_dispatches(conn, order)
            migrated += 1
    with psycopg.connect(settings.database_url) as conn:
        unresolved = conn.execute('SELECT id FROM clinics WHERE admin_id IS NULL').fetchall()
    print(f'Reconciled {migrated} orders. Missing patient-order links: {missing}')
    print(f'Clinics requiring admin assignment: {[row[0] for row in unresolved]}')
    if missing:
        raise SystemExit('Run migrate_patients.py to repair order links, then rerun this script.')


if __name__ == '__main__':
    main()
