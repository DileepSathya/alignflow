import io
import json
import tempfile
import unittest
from pathlib import Path
from unittest.mock import MagicMock

from fastapi import FastAPI
from fastapi.testclient import TestClient
from PIL import Image

from app.opportunities import router_for


class OpportunityPhotoTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.conn = MagicMock()
        self.cursor = self.conn.cursor.return_value.__enter__.return_value
        self.cursor.fetchone.return_value = {
            'opportunity_id': 1, 'status': 'client', 'user_id': 8,
        }
        self.mongo = MagicMock()
        self.mongo.opportunity.find_one.return_value = {'_id': 1, 'photos': []}

        def connection():
            yield self.conn

        def actor():
            return {'id': 8, 'role': 'marketing', 'name': 'mark_1'}

        app = FastAPI()
        app.include_router(router_for(connection, actor, self.mongo, Path(self.temp.name)))
        self.client = TestClient(app)
        self.addCleanup(self.client.close)
        raw = io.BytesIO()
        Image.new('RGB', (640, 480), 'white').save(raw, 'JPEG')
        self.photo = ('files', ('clinic.jpg', raw.getvalue(), 'image/jpeg'))

    def test_client_can_add_photo_without_unlocking_fields(self):
        response = self.client.post('/api/opportunities/1/photos',
                                    data={'payload': json.dumps({'platform': 'web'})}, files=[self.photo])
        self.assertEqual(response.status_code, 201, response.text)
        self.assertEqual(len(response.json()['photos']), 1)
        self.assertEqual(response.json()['opportunity']['status'], 'client')
        payload = dict(clinic_name='Clinic', doctor_name='Doctor', address='Street',
                       state='Delhi', city='Delhi', contact_number='9876543210',
                       platform='web', retain_photos=['old'])
        response = self.client.put('/api/opportunities/1', data={'payload': json.dumps(payload)})
        self.assertEqual(response.status_code, 409, response.text)

    def test_server_rejects_fifth_photo(self):
        self.mongo.opportunity.find_one.return_value = {'_id': 1, 'photos': [
            {'photo_id': str(i), 'storage_key': f'1/{i}.jpg'} for i in range(4)]}
        response = self.client.post('/api/opportunities/1/photos',
                                    data={'payload': json.dumps({'platform': 'web'})}, files=[self.photo])
        self.assertEqual(response.status_code, 422, response.text)
        self.mongo.opportunity.replace_one.assert_not_called()

    def test_last_photo_can_be_removed(self):
        self.mongo.opportunity.find_one.return_value = {
            '_id': 1, 'photos': [{'photo_id': 'last', 'storage_key': '1/last.jpg'}]}
        response = self.client.delete('/api/opportunities/1/photos/last')
        self.assertEqual(response.status_code, 204, response.text)
        self.assertEqual(self.mongo.opportunity.replace_one.call_args.args[1]['photos'], [])

    def test_photo_changes_keep_owner_scope(self):
        self.cursor.fetchone.return_value = None
        response = self.client.post('/api/opportunities/1/photos',
                                    data={'payload': json.dumps({'platform': 'web'})}, files=[self.photo])
        self.assertEqual(response.status_code, 404)
        self.mongo.opportunity.replace_one.assert_not_called()
        query, params = self.cursor.execute.call_args.args
        self.assertIn('FOR UPDATE OF o', query)
        self.assertEqual(params, (1, False, 8))
