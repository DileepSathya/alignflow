import json
import os
from getpass import getpass
from pathlib import Path

import requests


CONFIG_PATH = Path(__file__).with_name("sample_data.json")


class SeedAPI:
    def __init__(self, base_url):
        self.base_url = base_url.rstrip("/")
        self.session = requests.Session()

    def request(self, method, path, payload=None):
        response = self.session.request(
            method,
            f"{self.base_url}/{path.lstrip('/')}",
            json=payload,
            timeout=30,
        )
        response.raise_for_status()
        return response.json() if response.content else {}

    def login(self, username, password):
        result = self.request(
            "POST",
            "/api/login",
            {"username": username, "password": password},
        )

        if result["user"]["role"] != "admin":
            raise RuntimeError("An admin login is required.")

        self.session.headers.update({
            "Authorization": f"Bearer {result['token']}"
        })
        return result["user"]

    def get_clinics(self):
        return self.request("GET", "/api/clinics")["clinics"]

    def close(self):
        self.session.close()


def normalize(value):
    return value.strip().casefold()


def report_error(label, exc):
    if isinstance(exc, requests.HTTPError) and exc.response is not None:
        print(
            f"FAILED {label}: "
            f"{exc.response.status_code} {exc.response.text}"
        )
    else:
        print(f"FAILED {label}: {exc}")


def validate_config(config):
    configured_clinics = config.get("clinics", [])
    patients = config.get("patients", [])

    clinic_names = set()
    admin_usernames = set()

    for clinic in configured_clinics:
        name = normalize(clinic["clinic_name"])
        username = normalize(clinic["admin_username"])

        if name in clinic_names:
            raise ValueError(
                f"Duplicate configured clinic name: {clinic['clinic_name']}"
            )
        if username in admin_usernames:
            raise ValueError(
                f"Duplicate clinic admin: {clinic['admin_username']}"
            )

        clinic_names.add(name)
        admin_usernames.add(username)

        doctors = clinic["clinicians"]
        if not doctors:
            raise ValueError(
                f"No doctors configured for {clinic['clinic_name']}."
            )

        if normalize(doctors[0]["name"]) != normalize(clinic["admin_name"]):
            raise ValueError(
                f"The first doctor at {clinic['clinic_name']} "
                "must match admin_name."
            )

        doctor_names = [normalize(doctor["name"]) for doctor in doctors]
        if len(doctor_names) != len(set(doctor_names)):
            raise ValueError(
                f"Duplicate doctor names at {clinic['clinic_name']}."
            )

    request_ids = set()

    for patient in patients:
        request_id = patient["request_id"]

        if not isinstance(request_id, str) or not 8 <= len(request_id) <= 100:
            raise ValueError(
                "Each patient request_id must contain 8–100 characters."
            )
        if request_id in request_ids:
            raise ValueError(f"Duplicate request_id: {request_id}")
        request_ids.add(request_id)

        if not patient["patient_name"].strip():
            raise ValueError("Patient name cannot be blank.")
        if not patient["notes"].strip():
            raise ValueError(
                f"Notes are required for {patient['patient_name']}."
            )

        matches = [
            clinic
            for clinic in configured_clinics
            if normalize(clinic["admin_username"])
            == normalize(patient["clinic_admin_username"])
        ]

        if len(matches) != 1:
            raise ValueError(
                f"No unique configured clinic for "
                f"{patient['clinic_admin_username']}."
            )

        if not any(
            normalize(doctor["name"]) == normalize(patient["doctor_name"])
            for doctor in matches[0]["clinicians"]
        ):
            raise ValueError(
                f"Doctor {patient['doctor_name']} is not configured "
                f"at {matches[0]['clinic_name']}."
            )


def seed_users(api, users, password):
    existing = {
        normalize(user["username"]): user
        for user in api.request("GET", "/api/users")["users"]
    }

    failures = 0

    for role, usernames in users.items():
        for username in usernames:
            current = existing.get(normalize(username))

            if current:
                if current["role"] != role:
                    print(
                        f"FAILED {username}: existing role is "
                        f"{current['role']}, expected {role}."
                    )
                    failures += 1
                else:
                    print(f"Skipped existing user: {username}")
                continue

            try:
                result = api.request(
                    "POST",
                    "/api/users",
                    {
                        "name": username,
                        "username": username,
                        "password": password,
                        "role": role,
                    },
                )
                existing[normalize(username)] = result["user"]
                print(f"Created user: {username} ({role})")
            except requests.RequestException as exc:
                report_error(username, exc)
                failures += 1

    return failures


def seed_clinics(api, configured_clinics, password):
    existing = api.get_clinics()
    failures = 0

    for clinic in configured_clinics:
        name = clinic["clinic_name"]

        # The API returns doctor account IDs, not account usernames.
        # Match the configured clinic by its unique name.
        matches = [
            item
            for item in existing
            if normalize(item["clinic_name"]) == normalize(name)
        ]

        if len(matches) > 1:
            print(f"FAILED {name}: multiple existing clinics have this name.")
            failures += 1
            continue

        if matches:
            existing_doctors = {
                normalize(doctor["name"])
                for doctor in matches[0].get("clinicians", [])
            }
            missing = [
                doctor["name"]
                for doctor in clinic["clinicians"]
                if normalize(doctor["name"]) not in existing_doctors
            ]

            if missing:
                print(
                    f"FAILED {name}: existing clinic is missing doctors: "
                    f"{', '.join(missing)}. Add those doctors before "
                    "submitting their patient orders."
                )
                failures += 1
            else:
                print(f"Skipped existing clinic: {name}")
            continue

        # The first doctor becomes the clinic admin.
        # Other doctors are profiles without separate login accounts.
        doctors = []
        for doctor in clinic["clinicians"]:
            doctors.append({
                "name": doctor["name"],
                "mobile_number": doctor.get("mobile_number"),
                "email": doctor.get("email"),
                "clinical_role": doctor.get("clinical_role", "doctor"),
            })

        payload = {
            "clinic_name": name,
            "contact_number": clinic["contact_number"],
            "business_address": clinic["business_address"],
            "state": clinic["state"],
            "city": clinic["city"],
            "email": clinic.get("email"),
            "admin_username": clinic["admin_username"],
            "admin_password": password,
            "clinicians": doctors,
        }

        try:
            result = api.request("POST", "/api/clinics", payload)
            existing.append(result["clinic"])
            print(
                f"Created clinic: {name} "
                f"({len(doctors)} doctors)"
            )
        except requests.RequestException as exc:
            report_error(name, exc)
            failures += 1

    return failures


def resolve_patient(patient, existing_clinics, configured_clinics):
    configured_matches = [
        clinic
        for clinic in configured_clinics
        if normalize(clinic["admin_username"])
        == normalize(patient["clinic_admin_username"])
    ]

    if len(configured_matches) != 1:
        raise ValueError(
            f"Expected one configured clinic for admin "
            f"{patient['clinic_admin_username']}; "
            f"found {len(configured_matches)}."
        )

    clinic_name = configured_matches[0]["clinic_name"]

    matching_clinics = [
        clinic
        for clinic in existing_clinics
        if normalize(clinic["clinic_name"]) == normalize(clinic_name)
    ]

    if len(matching_clinics) != 1:
        raise ValueError(
            f"Expected one existing clinic named {clinic_name}; "
            f"found {len(matching_clinics)}."
        )

    clinic = matching_clinics[0]

    matching_doctors = [
        doctor
        for doctor in clinic.get("clinicians", [])
        if normalize(doctor["name"]) == normalize(patient["doctor_name"])
    ]

    if len(matching_doctors) != 1:
        raise ValueError(
            f"Expected one doctor named {patient['doctor_name']} "
            f"at {clinic_name}; found {len(matching_doctors)}."
        )

    return clinic, matching_doctors[0]


def seed_patients(api, patients, configured_clinics):
    existing_clinics = api.get_clinics()
    prepared = []

    # Resolve every patient before creating any orders.
    for patient in patients:
        clinic, doctor = resolve_patient(
            patient,
            existing_clinics,
            configured_clinics,
        )

        payload = {
            "request_id": patient["request_id"],
            "patient_name": patient["patient_name"],
            "clinic_id": clinic["id"],
            "clinician_id": doctor["clinician_id"],
            "notes": patient["notes"],
            "age": patient.get("age"),
            "patient_mobile_number": patient.get("patient_mobile_number"),
            "patient_email": patient.get("patient_email"),
            "clinic_patient_id": patient.get("clinic_patient_id"),
            "case_id": patient.get("case_id"),
        }
        prepared.append((patient, clinic, doctor, payload))

    failures = 0

    for patient, clinic, doctor, payload in prepared:
        try:
            result = api.request("POST", "/api/orders", payload)
            order = result["order"]

            # Reusing a request ID can return an earlier order.
            if (
                order["clinic_id"] != clinic["id"]
                or order["clinician_id"] != doctor["clinician_id"]
                or normalize(order["patient_name"])
                != normalize(patient["patient_name"])
            ):
                print(
                    f"FAILED {patient['patient_name']}: request_id "
                    f"{patient['request_id']} belongs to an existing "
                    "order with different patient or doctor assignments."
                )
                failures += 1
                continue

            print(
                f"Order {order['order_id']}: "
                f"{patient['patient_name']} → "
                f"{clinic['clinic_name']} → {doctor['name']}"
            )
        except requests.RequestException as exc:
            report_error(patient["patient_name"], exc)
            failures += 1

    return failures


def main():
    config = json.loads(CONFIG_PATH.read_text(encoding="utf-8"))
    validate_config(config)

    users = config.get("users", {})
    clinics = config.get("clinics", [])
    patients = config.get("patients", [])

    username = os.getenv("API_USERNAME") or input(
        "Admin username: "
    ).strip()
    password = os.getenv("API_PASSWORD") or getpass(
        "Admin password: "
    )

    team_password = None
    clinic_password = None

    if any(users.values()):
        team_password = os.getenv("TEAM_PASSWORD") or getpass(
            "Initial password for new sample team users: "
        )
        if not team_password.strip():
            raise ValueError("Team password cannot be blank.")

    if clinics:
        clinic_password = os.getenv("CLINIC_PASSWORD") or getpass(
            "Initial password for new clinic admins (8+ characters): "
        )
        if not clinic_password.strip() or len(clinic_password) < 8:
            raise ValueError("Clinic password must contain 8+ characters.")

    api = SeedAPI(
        os.getenv("API_BASE_URL") or config["base_url"]
    )

    try:
        user = api.login(username, password)
        print(f"\nLogged in as {user['username']}")

        failures = 0

        if any(users.values()):
            print("\nCreating team users...")
            failures += seed_users(api, users, team_password)

        if clinics:
            print("\nCreating clinics...")
            failures += seed_clinics(api, clinics, clinic_password)

        if patients:
            print("\nCreating patient orders...")
            failures += seed_patients(api, patients, clinics)

        if failures:
            print(f"\nFinished with {failures} failure(s).")
            return 1

        print("\nFinished successfully.")
        return 0
    finally:
        api.close()


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except (
        OSError,
        ValueError,
        KeyError,
        RuntimeError,
        requests.RequestException,
    ) as exc:
        report_error("Setup", exc)
        raise SystemExit(1)