import io
import unittest
from datetime import datetime, timezone
from unittest.mock import Mock

from fastapi import HTTPException
from PIL import ExifTags, Image
from pydantic import ValidationError

from app.opportunities import Capture, Note, OpportunityFields, encode_photo, lock_open_opportunity


class OpportunityTests(unittest.TestCase):
    def test_notes_enforce_limit_individually(self):
        self.assertEqual(len(Note(content="word " * 400).content.split()), 400)
        for content in (" \n ", "word " * 401):
            with self.subTest(content_length=len(content)), self.assertRaises(ValidationError):
                Note(content=content)

    def test_optional_email_and_trimmed_fields(self):
        row = OpportunityFields(clinic_name=" Clinic ", doctor_name="Doctor",
                                address="Address", state="Delhi", city="Delhi",
                                contact_number="9876543210", email=" ")
        self.assertEqual(row.clinic_name, "Clinic")
        self.assertIsNone(row.email)

    def test_android_photo_is_visibly_stamped_and_has_gps_and_time(self):
        raw = io.BytesIO()
        Image.new("RGB", (640, 480), "white").save(raw, "JPEG")
        capture = Capture(latitude=13.0827, longitude=-80.2707,
                          captured_at=datetime(2026, 12, 10, 5, 5, 42, tzinfo=timezone.utc))
        with Image.open(io.BytesIO(encode_photo(raw.getvalue(), capture))) as result:
            self.assertLess(sum(result.getpixel((0, 479))), 40)
            self.assertGreater(sum(result.getpixel((0, 0))), 700)
            exif = result.getexif()
            self.assertEqual(exif.get_ifd(ExifTags.IFD.Exif)[36867], "2026:12:10 05:05:42")
            gps = exif.get_ifd(ExifTags.IFD.GPSInfo)
            self.assertEqual((gps[1], gps[3]), ("N", "W"))
            for tag, value in [(2, capture.latitude), (4, capture.longitude)]:
                degrees, minutes, seconds = gps[tag]
                self.assertAlmostEqual(float(degrees + minutes / 60 + seconds / 3600), abs(value), places=6)

    def test_converted_records_are_locked_and_rejected(self):
        cursor = Mock()
        cursor.fetchone.return_value = {"status": "client"}
        with self.assertRaises(HTTPException) as error:
            lock_open_opportunity(cursor, 42, {"role": "marketing", "id": 8})
        self.assertEqual(error.exception.status_code, 409)
        query, params = cursor.execute.call_args.args
        self.assertIn("FOR UPDATE OF o", query)
        self.assertEqual(params, (42, False, 8))

    def test_missing_or_out_of_scope_record_returns_404(self):
        cursor = Mock()
        cursor.fetchone.return_value = None
        with self.assertRaises(HTTPException) as error:
            lock_open_opportunity(cursor, 42, {"role": "marketing", "id": 8})
        self.assertEqual(error.exception.status_code, 404)
