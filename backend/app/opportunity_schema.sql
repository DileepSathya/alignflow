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
