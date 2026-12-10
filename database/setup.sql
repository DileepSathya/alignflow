-- Run once against the alignflow database. Prototype passwords are stored as plain text.
CREATE TABLE IF NOT EXISTS users (
    id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    username VARCHAR(30) NOT NULL UNIQUE,
    password TEXT NOT NULL,
    name TEXT NOT NULL,
    role VARCHAR(20) NOT NULL CHECK (role IN ('admin', 'marketing', 'scanner', 'planning', 'production', 'dispatch', 'clinic_admin', 'clinician')),
    clinic_id BIGINT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS sessions (
    token TEXT PRIMARY KEY,
    user_id BIGINT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    expires_at TIMESTAMPTZ NOT NULL
);

CREATE UNIQUE INDEX IF NOT EXISTS users_username_lower_key ON users (lower(username));

CREATE TABLE IF NOT EXISTS clinics (
    id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    clinic_name TEXT NOT NULL,
    contact_number TEXT NOT NULL,
    email TEXT,
    business_address TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    signup_source TEXT NOT NULL DEFAULT 'marketing',
    approval_status TEXT NOT NULL DEFAULT 'approved',
    reviewed_by BIGINT REFERENCES users(id) ON DELETE SET NULL,
    reviewed_at TIMESTAMPTZ,
    rejection_reason TEXT
);

ALTER TABLE clinics ADD COLUMN IF NOT EXISTS created_by BIGINT REFERENCES users(id) ON DELETE SET NULL;
CREATE INDEX IF NOT EXISTS clinics_created_by_idx ON clinics (created_by);
DO $$ BEGIN
    ALTER TABLE users ADD CONSTRAINT users_clinic_id_fkey FOREIGN KEY (clinic_id) REFERENCES clinics(id) ON DELETE CASCADE;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

CREATE TABLE IF NOT EXISTS clinicians (
    clinician_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name TEXT NOT NULL,
    mobile_number TEXT NOT NULL,
    email TEXT,
    clinic_id BIGINT NOT NULL REFERENCES clinics(id) ON DELETE CASCADE,
    clinical_role TEXT NOT NULL DEFAULT 'doctor',
    added_by BIGINT REFERENCES users(id) ON DELETE SET NULL,
    account_id BIGINT UNIQUE REFERENCES users(id) ON DELETE SET NULL
);
CREATE INDEX IF NOT EXISTS clinicians_clinic_id_idx ON clinicians (clinic_id);

CREATE TABLE IF NOT EXISTS patients (
    patient_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    clinic_patient_id VARCHAR(100),
    name VARCHAR(160) NOT NULL,
    mobile_number VARCHAR(30) NOT NULL,
    email TEXT,
    clinic_id BIGINT NOT NULL REFERENCES clinics(id),
    clinician_id BIGINT REFERENCES clinicians(clinician_id) ON DELETE SET NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (clinic_id, clinic_patient_id)
);
CREATE INDEX IF NOT EXISTS patients_clinic_id_idx ON patients (clinic_id);

CREATE TABLE IF NOT EXISTS patient_orders (
    order_id VARCHAR(30) PRIMARY KEY,
    patient_id BIGINT NOT NULL REFERENCES patients(patient_id),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS patient_orders_patient_id_idx ON patient_orders (patient_id);

-- Existing clinics stored the dentist only in the clinics table.
ALTER TABLE clinics ADD COLUMN IF NOT EXISTS dentist_name TEXT;
INSERT INTO clinicians (name, mobile_number, email, clinic_id)
SELECT c.dentist_name, c.contact_number, c.email, c.id
FROM clinics c
WHERE c.dentist_name IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM clinicians p
    WHERE p.clinic_id = c.id AND p.name = c.dentist_name
      AND p.mobile_number = c.contact_number
);
ALTER TABLE clinics DROP COLUMN IF EXISTS dentist_name;

-- Change this password before the app is accessible to anyone else.
INSERT INTO users (username, password, name, role)
VALUES ('admin', 'admin', 'Admin', 'admin')
ON CONFLICT (username) DO NOTHING;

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
CREATE TABLE IF NOT EXISTS opportunities (
    opportunity_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    clinic_name TEXT NOT NULL,
    doctor_name TEXT NOT NULL,
    contact_number TEXT NOT NULL,
    email TEXT,
    address TEXT NOT NULL,
    state TEXT NOT NULL,
    city TEXT NOT NULL,
    status TEXT NOT NULL DEFAULT 'opportunity' CHECK (status IN ('opportunity', 'client')),
    user_id BIGINT REFERENCES users(id) ON DELETE SET NULL,
    clinic_id BIGINT UNIQUE REFERENCES clinics(id) ON DELETE SET NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    converted_at TIMESTAMPTZ
);
CREATE INDEX IF NOT EXISTS opportunities_owner_status_created_idx
    ON opportunities (user_id, status, created_at DESC);
CREATE INDEX IF NOT EXISTS opportunities_status_created_idx
    ON opportunities (status, created_at DESC);
