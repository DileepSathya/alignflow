import unittest
from pydantic import ValidationError
from fastapi import HTTPException
from unittest.mock import Mock, patch
from app import main


class ClinicRegistrationTests(unittest.TestCase):
    def test_extra_doctors_can_be_saved_without_logins(self):
        cur = Mock()
        cur.fetchone.side_effect = [{'clinician_id': 10}, {'clinician_id': 11}, {'clinician_id': 12}]
        people = [
            main.ClinicianInput(name='Admin doctor', clinical_role='Dentist'),
            main.ClinicianInput(name='Profile doctor', clinical_role='Dentist'),
            main.ClinicianInput(name='Login doctor', clinical_role='Dentist',
                                username='doctor_login', password='password123'),
        ]
        with patch.object(main, 'provision_clinician') as provision:
            ids = main.save_clinicians(cur, 3, people, first_is_admin=True)
        self.assertEqual(ids, [10, 11, 12])
        provision.assert_called_once_with(cur, 3, 12, people[2])
        self.assertEqual(cur.execute.call_args.args[1], (3, [10, 11, 12]))

    def test_signup_trims_required_text_and_preserves_password(self):
        body = main.ClinicSignup(clinic_name=' Clinic ', business_address=' Address ',
            state=' State ', city=' City ', clinician_name=' Doctor ', clinical_role=' Dentist ',
            username=' admin_user ', password=' password123 ', email=' ', clinician_email=' ')
        self.assertEqual(body.username, 'admin_user')
        self.assertEqual(body.state, 'State')
        self.assertIsNone(body.email)
        self.assertIsNone(body.clinician_email)
        self.assertEqual(body.password, ' password123 ')

    def test_signup_rejects_blank_required_fields(self):
        values = dict(clinic_name='Clinic', business_address='Address', state='State', city='City',
                      clinician_name='Doctor', clinical_role='Dentist', username='admin_user', password='password123')
        for field in ('clinic_name', 'business_address', 'state', 'city', 'clinician_name', 'clinical_role', 'username'):
            with self.subTest(field=field), self.assertRaises(ValidationError):
                main.ClinicSignup(**dict(values, **{field: ' '}))

    def test_staff_creation_requires_location_before_writes(self):
        conn = Mock()
        body = main.ClinicInput(clinic_name='Clinic', business_address='Address')
        with self.assertRaises(HTTPException) as error:
            main.create_clinic(body, user={'id': 1}, conn=conn)
        self.assertEqual(error.exception.status_code, 422)
        conn.cursor.assert_not_called()

    def test_doctor_contact_is_optional_and_designation_cannot_be_blank(self):
        doctor = main.ClinicianInput(name=' Doctor ', mobile_number=' ', email=' ', clinical_role=' Dentist ')
        self.assertIsNone(doctor.mobile_number)
        self.assertIsNone(doctor.email)
        self.assertEqual(doctor.clinical_role, 'Dentist')
        with self.assertRaises(ValidationError):
            main.ClinicianInput(name='Doctor', clinical_role=' ')
