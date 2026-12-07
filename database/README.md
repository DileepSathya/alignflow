# One-time setup on local PostgreSQL

PostgreSQL 17 is installed locally and listens on `localhost:5432`. Create a database named `alignflow` in pgAdmin, then open its Query Tool and run the contents of `setup.sql` once.

Or run these commands from the project root in PowerShell (enter your PostgreSQL password when prompted):

```powershell
& 'C:\Program Files\PostgreSQL\17\bin\createdb.exe' -h localhost -U postgres -W alignflow
& 'C:\Program Files\PostgreSQL\17\bin\psql.exe' -h localhost -U postgres -W -d alignflow -f database/setup.sql
```

The script creates the `users`, `sessions`, `clinics`, `clinicians`, `patients`, and `patient_orders` tables and seeds `admin` / `admin`. It is safe to rerun if needed. Run it again on an existing database to copy legacy dentist records into `clinicians` and remove the old `dentist_name` column from `clinics`. The clinic name, contact number, email, and area remain on `clinics`. Change the seeded password immediately for any shared environment. The API applies additive clinic and dispatch schema updates at startup from `backend/app/schema.sql`. Fresh installations still require `setup.sql`.

## Orders: MongoDB

Patient records and patient-to-order links live in PostgreSQL. New patients receive an application patient ID (`PAT-000001` format). A clinic patient ID is optional and unique within its clinic; supplying the same clinic patient ID on a later order reuses the patient record when name and mobile match. The `/api/patients` endpoint lists or searches PostgreSQL patient records. Patient edits update the linked orders' displayed contact details.

For existing installations, rerun `database/setup.sql`, then run `migrate_patients.py` from the `backend` directory after backing up PostgreSQL and MongoDB. It copies earlier MongoDB patient records to PostgreSQL, links existing orders, and can be rerun. Old MongoDB patient documents are retained for review. Legacy orders did not capture patient mobile numbers or clinician IDs; fill those in from the clinic records where available.

Orders and their uploaded documents use MongoDB. Install and run MongoDB locally, or supply a MongoDB connection string through the API environment:

```text
MONGODB_URL=mongodb://localhost:27017
MONGODB_DATABASE=alignflow
```

The backend creates unique indexes on `order_id` and `request_id` when an order endpoint is first used. A MongoDB counter atomically assigns display IDs such as `ORD-000001`; gaps are possible if a submission fails after reserving a number. The underlying MongoDB `_id` remains the internal identifier. New uploads are saved under the private `data/orders/` directory; MongoDB stores document metadata and SHA-256 checksums. Downloads still go through the authenticated API. Set `DATA_DIR` in `backend/.env` to move the storage root. Back up MongoDB and `data/orders/` together. Existing demo `db.json` orders are not automatically imported.

To copy existing GridFS files into `data/orders/`, run `backend/.venv312/Scripts/python.exe migrate_gridfs_documents.py` from the `backend` directory. The script verifies file length, records each new storage key and checksum, and can be rerun safely. It retains GridFS originals for rollback. Confirm downloads and backups before removing any originals manually.

For local development, `run_application.bat` starts a MongoDB process bound to `127.0.0.1` when nothing is listening on port 27017. Its data lives in ignored `.local/mongodb/data`. This local instance has no MongoDB authentication and must stay bound to loopback. The API still uses PostgreSQL authentication and role checks. If `MONGODB_URL` is set in `backend/.env`, the launcher leaves MongoDB startup to that connection instead.

For a shared or production deployment, run an authenticated MongoDB service and set `MONGODB_URL` to an account with read/write and index creation permissions for the `alignflow` database, for example `mongodb://USERNAME:PASSWORD@localhost:27017/alignflow?authSource=admin` (URL encode special characters in the password). Keep credentials in `backend/.env`; do not commit that file. The separately installed Windows service named `MongoDB` is configured with authentication and uses its own data directory. The development launcher does not alter that service or its data.


## Clinic admin and dispatch schema upgrade

`clinics.admin_id` references `clinicians.clinician_id`. The composite foreign key also verifies that the designated doctor belongs to the clinic. The doctor uses `clinicians.account_id` to link to the login in `users`. Creation sets the pointer within the registration transaction. Staff can reassign an existing doctor with a login through `PUT /api/clinics/{clinic_id}/admin` with `{"clinician_id": 123}`. Reassignment updates login roles and invalidates clinic sessions.

State and city are nullable for historical records. The API accepts and saves both fields. Both staff creation and public registration require state and city. Historical clinics can be edited with missing location values. Clinic and doctor contact numbers and emails are optional in storage and the API.

The nine SQL tables are `clinics`, `clinicians`, `users`, `sessions`, `patients`, `patient_orders`, `dispatches`, `dispatch_charges`, and `payments`. Billing is per dispatch, with a separate receipt row for each instalment. Amounts use `NUMERIC(14,2)`. Balance is the charge minus `COALESCE(SUM(payments.received_amount), 0)`. Quantities for templates, upper aligners, lower aligners, and retainers are separate nullable columns. Unknown historical values remain null.

Back up PostgreSQL, MongoDB, and the configured upload directory together before upgrading. Run `backend/app/schema.sql` in a PostgreSQL transaction for an existing installation, or let the API apply it at startup. Run `setup.sql` for a fresh database. The schema update backfills the admin pointer only for clinics with exactly one matching admin doctor. Existing non-null pointers are preserved.

From the `backend` directory, run `.venv312/Scripts/python.exe migrate_schema.py` to replay completed MongoDB shipments into SQL. It reports clinics without an admin and shipments missing SQL patient-order links. Repair missing links using the existing `migrate_patients.py`, then rerun. Each shipment is identified by `(order_id, batch_number)` so replay preserves existing rows and payment references. Review missing or ambiguous admin assignments before assigning a doctor. Historical totals and shipping snapshots are retained without inventing missing values.

MongoDB completion is the durable shipment event. New dispatch completion writes the SQL projection after the MongoDB update. If SQL fails after MongoDB commits, retry the same completion request with the same reference and quantity to repair the projection. `migrate_schema.py` also repairs these records in bulk. Existing dispatch screens continue to read the MongoDB workflow while the projection is reconciled. Foreign keys prevent dispatches without SQL order links and prevent deletion of referenced billing records.

The upgrade is additive. To roll the application back, retain the added tables and columns while running the previous code. Restore the coordinated backups if a full data rollback is required.
