-- Rerunnable additive migration for existing installations.
ALTER TABLE clinics ADD COLUMN IF NOT EXISTS state TEXT;
ALTER TABLE clinics ADD COLUMN IF NOT EXISTS city TEXT;
ALTER TABLE clinics ADD COLUMN IF NOT EXISTS admin_id BIGINT;
ALTER TABLE clinics ALTER COLUMN contact_number DROP NOT NULL;
ALTER TABLE clinicians ALTER COLUMN mobile_number DROP NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS clinicians_clinic_identity_key ON clinicians(clinic_id, clinician_id);
DO $$ BEGIN
    ALTER TABLE clinics ADD CONSTRAINT clinics_admin_clinician_fkey
        FOREIGN KEY (id, admin_id) REFERENCES clinicians(clinic_id, clinician_id)
        DEFERRABLE INITIALLY DEFERRED;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;
UPDATE clinics c SET admin_id = candidate.clinician_id FROM (
    SELECT p.clinic_id, MIN(p.clinician_id) AS clinician_id
    FROM clinicians p JOIN users u ON u.id=p.account_id
    WHERE u.role='clinic_admin' AND u.clinic_id=p.clinic_id
    GROUP BY p.clinic_id HAVING COUNT(*)=1
) candidate WHERE c.id=candidate.clinic_id AND c.admin_id IS NULL;
CREATE INDEX IF NOT EXISTS clinics_admin_id_idx ON clinics(admin_id);
CREATE TABLE IF NOT EXISTS dispatches (
    dispatch_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    order_id VARCHAR(30) NOT NULL REFERENCES patient_orders(order_id),
    batch_number INTEGER NOT NULL CHECK(batch_number>=1),
    reference_number TEXT, courier_agent TEXT,
    aligner_count INTEGER CHECK(aligner_count>=0),
    template_qty INTEGER CHECK(template_qty>=0),
    upper_aligner_qty INTEGER CHECK(upper_aligner_qty>=0),
    lower_aligner_qty INTEGER CHECK(lower_aligner_qty>=0),
    retainer_qty INTEGER CHECK(retainer_qty>=0),
    ship_to_name TEXT, ship_to_address TEXT, ship_to_contact TEXT,
    dispatched_at TIMESTAMPTZ, dispatched_by_name TEXT,
    dispatched_by_user_id BIGINT REFERENCES users(id) ON DELETE SET NULL,
    UNIQUE(order_id, batch_number)
);
CREATE TABLE IF NOT EXISTS dispatch_charges (
    dispatch_id BIGINT PRIMARY KEY REFERENCES dispatches(dispatch_id),
    total_amount NUMERIC(14,2) NOT NULL CHECK(total_amount>=0),
    currency_code VARCHAR(3) NOT NULL CHECK(currency_code ~ '^[A-Z]{3}$'),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE TABLE IF NOT EXISTS payments (
    payment_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    dispatch_id BIGINT NOT NULL REFERENCES dispatch_charges(dispatch_id),
    received_amount NUMERIC(14,2) NOT NULL CHECK(received_amount>0),
    received_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS payments_dispatch_id_idx ON payments(dispatch_id);

ALTER TABLE dispatches ADD COLUMN IF NOT EXISTS upper_template_qty INTEGER CHECK (upper_template_qty >= 0);
ALTER TABLE dispatches ADD COLUMN IF NOT EXISTS lower_template_qty INTEGER CHECK (lower_template_qty >= 0);
