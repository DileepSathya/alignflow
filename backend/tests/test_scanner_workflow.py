import unittest
import asyncio
import io
import tempfile
from pathlib import Path
from types import SimpleNamespace
from copy import deepcopy
from datetime import timedelta
from unittest.mock import patch, MagicMock
from fastapi import HTTPException
from starlette.datastructures import Headers, UploadFile
from app import main

SCANNER = {'id': 12, 'name': 'Scanner', 'role': 'scanner'}
MARKETING = {'id': 13, 'name': 'Marketing', 'role': 'marketing'}
ADMIN = {'id': 1, 'name': 'Admin', 'role': 'admin'}
PLANNER = {'id': 20, 'name': 'Planner', 'role': 'planning'}

class ScannerTests(unittest.TestCase):
    def test_delete_empty_latest_version_is_independent(self):
        for category in ('scan', 'xray', 'photograph', 'plan'):
            with self.subTest(category=category):
                self.setUpVersionsForDeletion()
                self.doc['documents'] = [{'id': 'old', 'category': category,
                                          f'{category}_version': 1}]
                result = main.delete_document_version(self.doc['order_id'], category, 2, ADMIN)['order']
                self.assertEqual(result[f'{category}_version'], 1)
                for other in {'scan', 'xray', 'photograph', 'plan'} - {category}:
                    self.assertEqual(result[f'{other}_version'], 2)
                self.assertEqual(len(result['documents']), 1)

    def setUpVersionsForDeletion(self):
        for category in ('scan', 'xray', 'photograph', 'plan'):
            self.doc[f'{category}_versions'] = [{'version': 1}, {'version': 2}]

    def test_delete_rejects_historical_nonempty_and_unauthorized(self):
        self.setUpVersionsForDeletion()
        for category in ('scan', 'xray', 'photograph', 'plan'):
            with self.subTest(category=category):
                self.assert_status(409, main.delete_document_version, self.doc['order_id'], category, 1, ADMIN)
                self.doc['documents'] = [{'id': 'latest', 'category': category,
                                          f'{category}_version': 2}]
                self.assert_status(409, main.delete_document_version, self.doc['order_id'], category, 2, ADMIN)
                self.doc['documents'] = []
        self.assert_status(403, main.delete_document_version, self.doc['order_id'], 'plan', 2, SCANNER)
        self.assert_status(403, main.delete_document_version, self.doc['order_id'], 'scan', 2, PLANNER)

    def test_delete_only_version_and_concurrent_change(self):
        self.doc['plan_versions'] = [{'version': 1, 'quantities': {'upper': 4}}]
        result = main.delete_document_version(self.doc['order_id'], 'plan', 1, ADMIN)['order']
        self.assertEqual(result['plan_version'], 0)
        self.doc['plan_versions'] = [{'version': 1}]
        self.store.find_one_and_update.side_effect = lambda *args, **kwargs: None
        self.assert_status(409, main.delete_document_version, self.doc['order_id'], 'plan', 1, ADMIN)

    def test_issue_recipient_can_version_and_upload_case_documents(self):
        self.store.update_one.side_effect = lambda guard, change: SimpleNamespace(
            matched_count=1 if self.update(guard, change) else 0)
        with tempfile.TemporaryDirectory() as directory, patch.object(main.settings, 'data_dir', Path(directory)):
            for user in (MARKETING, SCANNER):
                self.doc.update(status='issue_raised', issues=[{'id': 'team-issue', 'raised_to': user['role'], 'resolved_at': None}])
                for category, filename in [('scan', 'upper.stl'), ('xray', 'opg.pdf'), ('photograph', 'front.jpg')]:
                    if category == 'scan':
                        main.create_scan_version(self.doc['order_id'], user=user)
                    else:
                        main.create_image_version(self.doc['order_id'], category, user=user)
                    upload = UploadFile(filename=filename, file=io.BytesIO(b'file'),
                                        headers=Headers({'content-type': 'application/octet-stream'}))
                    result = asyncio.run(main.upload_order_document(self.doc['order_id'], upload,
                                         user=user, category=category, image_version=main.latest_image_version(self.doc, category) if category != 'scan' else None))['order']
                    self.assertEqual(result['documents'][-1]['category'], category)
                other = SCANNER if user == MARKETING else MARKETING
                self.assert_status(403, main.create_scan_version, self.doc['order_id'], user=other)
                self.doc['issues'][0]['resolved_at'] = main.now()
                self.assert_status(403, main.create_scan_version, self.doc['order_id'], user=user)

    def test_document_preparation_permission_survives_mutation_response(self):
        for user in (SCANNER, MARKETING, ADMIN):
            with self.subTest(role=user['role']):
                response = main.create_image_version(self.doc['order_id'], 'xray', user)
                self.assertIn('can_prepare_documents', response['order'])
                self.assertEqual(response['order']['can_prepare_documents'],
                                 main.can_prepare_documents(self.doc, user))
    def setUp(self):
        self.doc = {'_id': 'test', 'order_id': 'ORD-000001', 'status': 'scanner_review',
                    'updated_at': main.now(), 'documents': [], 'history': [],
                    'checklist': main.new_checklist()}
        self.store = MagicMock()
        self.store.find_one.side_effect = lambda *a: deepcopy(self.doc)
        self.store.find_one_and_update.side_effect = self.update
        self.patch = patch.object(main, 'order_store', return_value=self.store)
        self.patch.start()
        self.addCleanup(self.patch.stop)

    def update(self, guard, change, **kw):
        for key, value in guard.items():
            actual = self.doc.get(key)
            if key == 'assigned_planner.id':
                actual = (self.doc.get('assigned_planner') or {}).get('id')
            if actual != value:
                return None
        self.doc.update(deepcopy(change.get('$set', {})))
        for key, amount in change.get('$inc', {}).items():
            self.doc[key] = self.doc.get(key, 0) + amount
        for key, value in change.get('$push', {}).items():
            self.doc.setdefault(key, []).append(deepcopy(value))
        return deepcopy(self.doc)

    def assert_status(self, code, fn, *args, **kwargs):
        with self.assertRaises(HTTPException) as caught:
            fn(*args, **kwargs)
        self.assertEqual(caught.exception.status_code, code)


    def test_assignment_required_before_document_approval(self):
        self.doc.update(status=main.DOCUMENT_REVIEW, review_revision=1,
                        documents=[{'id': 'scan', 'category': 'scan'}])
        decision = main.DocumentDecision(revision=1)
        self.assert_status(409, main.approve_documents, self.doc['order_id'], decision, user=PLANNER)
        claimed = main.assign_order(self.doc['order_id'], user=PLANNER)['order']
        self.assertEqual(claimed['status'], main.DOCUMENT_REVIEW)
        self.assert_status(409, main.assign_order, self.doc['order_id'], user=PLANNER)
        approved = main.approve_documents(self.doc['order_id'], decision, user=ADMIN)['order']
        self.assertEqual(approved['status'], 'planning_in_progress')
        self.assertEqual(approved['assigned_planner']['id'], PLANNER['id'])

    def test_admin_assignment_survives_document_corrections(self):
        self.doc.update(status=main.DOCUMENT_REVIEW, review_revision=1,
                        documents=[{'id': 'scan', 'name': 'scan.stl', 'category': 'scan'},
                                   {'id': 'xray', 'category': 'xray'},
                                   {'id': 'photo', 'category': 'photograph'}])
        assigned = main.admin_assign_order(self.doc['order_id'],
            main.AdminAssignment(user_id=ADMIN['id']), admin=ADMIN)['order']
        self.assertEqual(assigned['status'], main.DOCUMENT_REVIEW)
        main.raise_document_issues(self.doc['order_id'],
            main.DocumentIssues(revision=1, document_ids=['scan'], note='Replace scan'), user=PLANNER)
        self.doc['documents'].append({'id': 'new', 'category': 'scan'})
        reviewed = main.submit_documents(self.doc['order_id'], user=MARKETING)['order']
        approved = main.approve_documents(self.doc['order_id'],
            main.DocumentDecision(revision=reviewed['review_revision']), user=PLANNER)['order']
        self.assertEqual(approved['assigned_planner']['id'], ADMIN['id'])
        self.assertEqual(approved['status'], 'planning_in_progress')

    def test_admin_uploads_xray_and_photograph_before_review(self):
        self.store.update_one.side_effect = lambda guard, change: SimpleNamespace(
            matched_count=1 if self.update(guard, change) else 0)
        with tempfile.TemporaryDirectory() as directory, patch.object(main.settings, 'data_dir', Path(directory)):
            for category, filename in [('xray', 'opg.pdf'), ('photograph', 'front.jpg')]:
                upload = UploadFile(filename=filename, file=io.BytesIO(b'image'),
                                    headers=Headers({'content-type': 'application/octet-stream'}))
                order = asyncio.run(main.upload_order_document(self.doc['order_id'], upload,
                                    user=ADMIN, category=category))['order']
                document = order['documents'][-1]
                self.assertEqual((document['category'], document['name']), (category, filename))
            self.doc['status'] = main.DOCUMENT_REVIEW
            with self.assertRaises(HTTPException) as caught:
                asyncio.run(main.upload_order_document(self.doc['order_id'], upload,
                            user=ADMIN, category='photograph'))
            self.assertEqual(caught.exception.status_code, 403)

    def test_review_requires_every_upload_category(self):
        self.doc['documents'] = [{'id': 'scan', 'category': 'scan'}]
        self.assert_status(409, main.submit_documents, self.doc['order_id'], user=ADMIN)
        self.doc['documents'].append({'id': 'xray', 'category': 'xray'})
        self.assert_status(409, main.submit_documents, self.doc['order_id'], user=ADMIN)
        self.doc['documents'].append({'id': 'photo', 'category': 'photograph'})
        self.assertEqual(main.submit_documents(self.doc['order_id'], user=ADMIN)['order']['status'],
                         main.DOCUMENT_REVIEW)

    def test_scan_versions_preserve_legacy_and_create_empty_latest(self):
        self.doc['documents'] = [{'id': 'legacy', 'name': 'scan.stl', 'category': 'scan'}]
        self.assertEqual(main.public_order(self.doc)['scan_version'], 1)
        result = main.create_scan_version(self.doc['order_id'], user=SCANNER)['order']
        self.assertEqual([v['version'] for v in result['scan_versions']], [1, 2])
        self.assertEqual(result['documents'][0]['scan_version'], 1)
        self.assertEqual(main.scan_document_ids(self.doc), [])
        self.assert_status(409, main.submit_documents, self.doc['order_id'], user=SCANNER)
        self.doc.update(status=main.DOCUMENT_REVIEW)
        self.assert_status(409, main.approve_documents, self.doc['order_id'],
                           main.DocumentDecision(revision=self.doc['review_revision']), user=PLANNER)

    def test_plan_versions_preserve_legacy_and_are_independent(self):
        self.doc['documents'] = [{'id': 'legacy', 'name': 'plan.pdf', 'category': 'plan'}]
        self.assertEqual(main.public_order(self.doc)['plan_version'], 1)
        result = main.create_plan_version(self.doc['order_id'], user=ADMIN)['order']
        self.assertEqual([v['version'] for v in result['plan_versions']], [1, 2])
        self.assertEqual(result['documents'][0]['plan_version'], 1)
        self.assertEqual(result['scan_version'], 0)
        self.assertEqual(len(result['documents']), 1)

    def test_plan_changes_require_planning_or_admin(self):
        self.assert_status(403, main.create_plan_version, self.doc['order_id'], user=SCANNER)
        self.doc.update(status='submitted', scanner_approved=True)
        main.create_plan_version(self.doc['order_id'], user=PLANNER)
        upload = UploadFile(filename='plan.pdf', file=io.BytesIO(b'plan'))
        with self.assertRaises(HTTPException) as caught:
            asyncio.run(main.upload_order_document(self.doc['order_id'], upload,
                        user=SCANNER, category='plan', plan_version=1))
        self.assertEqual(caught.exception.status_code, 403)
        self.doc['documents'] = [{'id': 'plan', 'name': 'plan.pdf', 'category': 'plan',
                                  'role': 'scanner', 'plan_version': 1}]
        self.assert_status(403, main.delete_order_document, self.doc['order_id'], 'plan', user=SCANNER)

    def test_plan_version_creation_conflicts_and_cancelled_case(self):
        result = main.create_plan_version(self.doc['order_id'], user=ADMIN)['order']
        self.assertEqual(result['plan_version'], 1)
        stale = deepcopy(self.doc)
        main.create_plan_version(self.doc['order_id'], user=ADMIN)
        with patch.object(main, 'get_order', return_value=stale):
            self.assert_status(409, main.create_plan_version, self.doc['order_id'], user=ADMIN)
        self.assertEqual(main.latest_plan_version(self.doc), 2)
        self.doc['status'] = 'cancelled'
        self.assert_status(409, main.create_plan_version, self.doc['order_id'], user=ADMIN)

    def test_plan_upload_requires_created_latest_version(self):
        for version in (None, 1):
            upload = UploadFile(filename='plan.pdf', file=io.BytesIO(b'plan'))
            with self.assertRaises(HTTPException) as caught:
                asyncio.run(main.upload_order_document(self.doc['order_id'], upload,
                            user=ADMIN, category='plan', plan_version=version))
            self.assertEqual(caught.exception.status_code, 409)
        self.doc.update(plan_versions=[{'version': 1}, {'version': 2}], documents=[
            {'id': 'old', 'name': 'plan.pdf', 'category': 'plan', 'role': 'planning'}])
        self.assert_status(409, main.delete_order_document, self.doc['order_id'], 'old', user=ADMIN)
        for version in (None, 1):
            upload = UploadFile(filename='plan.pdf', file=io.BytesIO(b'plan'))
            with self.assertRaises(HTTPException) as caught:
                asyncio.run(main.upload_order_document(self.doc['order_id'], upload,
                            user=ADMIN, category='plan', plan_version=version))
            self.assertEqual(caught.exception.status_code, 409)

    def test_multiple_plan_uploads_and_upload_creation_race(self):
        self.store.update_one.side_effect = lambda guard, change: SimpleNamespace(
            matched_count=1 if self.update(guard, change) else 0)
        with tempfile.TemporaryDirectory() as directory, patch.object(main.settings, 'data_dir', Path(directory)):
            for version in (1, 1, 2, 2):
                if main.latest_plan_version(self.doc) != version:
                    main.create_plan_version(self.doc['order_id'], user=ADMIN)
                upload = UploadFile(filename='plan.pdf', file=io.BytesIO(b'plan'),
                                    headers=Headers({'content-type': 'application/pdf'}))
                result = asyncio.run(main.upload_order_document(self.doc['order_id'], upload,
                    user=ADMIN, category='plan', plan_version=version))['order']
            self.assertEqual([d['plan_version'] for d in result['documents']], [1, 1, 2, 2])
            saved = list(Path(directory).rglob('*.pdf'))
            def race(guard, change):
                main.create_plan_version(self.doc['order_id'], user=ADMIN)
                return SimpleNamespace(matched_count=1 if self.update(guard, change) else 0)
            self.store.update_one.side_effect = race
            upload = UploadFile(filename='raced.pdf', file=io.BytesIO(b'plan'),
                                headers=Headers({'content-type': 'application/pdf'}))
            with self.assertRaises(HTTPException) as caught:
                asyncio.run(main.upload_order_document(self.doc['order_id'], upload,
                            user=ADMIN, category='plan', plan_version=2))
            self.assertEqual(caught.exception.status_code, 409)
            self.assertEqual(list(Path(directory).rglob('*.pdf')), saved)

    def test_first_scan_version_and_conflicting_creation(self):
        first = main.create_scan_version(self.doc['order_id'], user=SCANNER)['order']
        self.assertEqual(first['scan_version'], 1)
        stale = deepcopy(self.doc)
        main.create_scan_version(self.doc['order_id'], user=SCANNER)
        with patch.object(main, 'get_order', return_value=stale):
            self.assert_status(409, main.create_scan_version, self.doc['order_id'], user=SCANNER)
        self.assertEqual(main.latest_scan_version(self.doc), 2)

    def test_historical_scan_delete_and_upload_are_rejected(self):
        self.doc.update(scan_versions=[{'version': 1}, {'version': 2}], documents=[
            {'id': 'old', 'name': 'old.stl', 'category': 'scan', 'role': 'scanner', 'scan_version': 1},
            {'id': 'new', 'name': 'new.stl', 'category': 'scan', 'role': 'scanner', 'scan_version': 2}])
        self.assertEqual(main.scan_document_ids(self.doc), ['new'])
        self.assert_status(409, main.delete_order_document, self.doc['order_id'], 'old', user=SCANNER)
        upload = UploadFile(filename='scan.stl', file=io.BytesIO(b'scan'))
        with self.assertRaises(HTTPException) as caught:
            asyncio.run(main.upload_order_document(self.doc['order_id'], upload,
                        user=SCANNER, category='scan', scan_version=1))
        self.assertEqual(caught.exception.status_code, 409)

    def test_cancelled_order_cannot_create_scan_version(self):
        self.doc['status'] = 'cancelled'
        self.assert_status(409, main.create_scan_version, self.doc['order_id'], user=SCANNER)

    def test_uploads_share_latest_version_and_first_upload_creates_v1(self):
        self.store.update_one.side_effect = lambda guard, change: SimpleNamespace(
            matched_count=1 if self.update(guard, change) else 0)
        with tempfile.TemporaryDirectory() as directory, patch.object(main.settings, 'data_dir', Path(directory)):
            for version in (1, 1, 2, 2):
                if version == 2 and main.latest_scan_version(self.doc) == 1:
                    main.create_scan_version(self.doc['order_id'], user=SCANNER)
                upload = UploadFile(filename='scan.stl', file=io.BytesIO(b'solid scan'),
                                    headers=Headers({'content-type': 'application/octet-stream'}))
                result = asyncio.run(main.upload_order_document(self.doc['order_id'], upload,
                    user=SCANNER, category='scan', scan_version=version))['order']
                self.assertEqual(result['scan_version'], version)
                self.assertEqual(result['documents'][-1]['scan_version'], version)
            self.assertEqual([d['scan_version'] for d in result['documents']], [1, 1, 2, 2])
            self.assertEqual(len(main.scan_document_ids(self.doc)), 2)

    def test_clinician_can_prepare_and_submit_assigned_case(self):
        user = dict(id=42, role="clinician", name="Doctor", clinic_id=10, clinician_id=4)
        self.doc.update(clinic_id=10, clinician_id=4)
        for item in self.doc["checklist"]:
            docs = []
            for index in range(item["min_files"]):
                key = f"{item['id']}-{index}"
                self.doc["documents"].append({"id": key, "name": key + item["extensions"][0]})
                docs.append(key)
            main.update_checklist(self.doc["order_id"], item["id"],
                main.ChecklistInput(document_ids=docs, text="Instructions" if item["allow_text"] else ""), user=user)
        self.assert_status(403, main.update_checklist, self.doc["order_id"], "upper_arch",
                           main.ChecklistInput(verified=True), user=user)
        self.doc["documents"].extend([{"id": "xray", "category": "xray"}, {"id": "photo", "category": "photograph"}])
        result = main.submit_documents(self.doc["order_id"], user=user)
        self.assertEqual(result["order"]["status"], main.DOCUMENT_REVIEW)

    def test_clinician_decisions_follow_order_stage(self):
        user = dict(id=42, role="clinician", name="Doctor", clinic_id=10, clinician_id=4)
        self.doc.update(clinic_id=10, clinician_id=4, status="plan_completed", issues=[])
        order_id = self.doc["order_id"]
        result = main.add_issue(order_id, main.IssueInput(text="Revise plan", raised_to="planning"), user=user)
        self.assertEqual(result["order"]["status"], "issue_raised")
        self.assertIsNone(result["order"]["issues"][0]["raised_to"])
        self.assert_status(409, main.change_status, order_id, main.StatusInput(status="cancelled"), user=user)
        self.doc.update(status="plan_completed", issues=[])
        main.change_status(order_id, main.StatusInput(status="clinician_approved"), user=user)
        self.assert_status(409, main.change_status, order_id, main.StatusInput(status="cancelled"), user=user)

    def test_snapshot_is_independent(self):
        self.doc['checklist'][0]['extensions'].append('.new')
        self.assertNotIn('.new', main.new_checklist()[0]['extensions'])

    def test_missing_files_cannot_be_verified(self):
        self.assert_status(409, main.update_checklist, self.doc['order_id'], 'upper_arch',
                           main.ChecklistInput(verified=True), user=SCANNER)

    def test_activity_combines_legacy_history_and_new_scanner_action(self):
        timestamp = (main.now() - timedelta(days=1)).replace(microsecond=123000)
        self.doc.update(
            created_at=timestamp, created_by=MARKETING, clinic_id=10,
            history=[{"status": "scanner_review", "at": timestamp, "by": MARKETING["name"]},
                     {"status": "scanner_missing", "at": timestamp, "by": SCANNER["name"]}],
            scanner_history=[{"action": "Requested missing items", "by": SCANNER["name"],
                              "at": timestamp.replace(microsecond=123456).isoformat(),
                              "details": {"status": "scanner_missing"}}],
        )
        main.update_checklist(self.doc["order_id"], "upper_arch",
                              main.ChecklistInput(), user=SCANNER)
        entries = main.order_activity_detail(self.doc["order_id"], user=SCANNER)["activity"]
        self.assertEqual([entry["action"] for entry in entries],
                         ["Updated upper_arch", "Requested missing items", "Order created"])
        self.assertEqual(entries[0]["actor"], SCANNER)
        self.assertEqual(entries[0]["at"], self.doc["updated_at"])
        self.assertEqual(entries[1]["details"]["to_status"], "scanner_missing")
        other_clinic = {"role": "clinic_admin", "clinic_id": 11}
        self.assert_status(404, main.order_activity_detail, self.doc["order_id"], user=other_clinic)

    def test_marketing_cannot_verify_or_approve(self):
        self.assert_status(403, main.update_checklist, self.doc['order_id'], 'upper_arch',
                           main.ChecklistInput(verified=True), user=MARKETING)
        self.assert_status(403, main.approve_documents, self.doc['order_id'],
                           main.DocumentDecision(revision=0), user=MARKETING)

    def test_incomplete_order_cannot_be_approved(self):
        self.assert_status(409, main.submit_documents, self.doc['order_id'], user=SCANNER)

    def test_photo_count_and_duplicate_ids(self):
        item = self.doc['checklist'][3]
        self.doc['documents'] = [{'id': str(i), 'name': f'{i}.jpg'} for i in range(5)]
        item['document_ids'] = ['0'] * 5
        self.assertFalse(main.item_ready(item, self.doc))
        item['document_ids'] = [str(i) for i in range(5)]
        self.assertTrue(main.item_ready(item, self.doc))

    def test_wrong_type_and_foreign_files_rejected(self):
        self.doc['documents'] = [{'id': 'a', 'name': 'scan.txt'}]
        for ids in [['a'], ['foreign']]:
            self.assert_status(422, main.update_checklist, self.doc['order_id'], 'upper_arch',
                               main.ChecklistInput(document_ids=ids), user=SCANNER)

    def add_text_requirement(self):
        self.doc['checklist'].append(dict(id='requirements', label='Treatment requirements',
            mandatory=False, min_files=1, extensions=['.pdf'], allow_text=True,
            document_ids=[], text='', verified=False, waiver=None))

    def test_text_requirements_can_be_verified(self):
        self.add_text_requirement()
        result = main.update_checklist(self.doc['order_id'], 'requirements',
            main.ChecklistInput(text='Instructions', verified=True), user=SCANNER)
        self.assertTrue(result['order']['checklist'][-1]['verified'])
        self.assertEqual(result['order']['checklist'][-1]['verified_by'], 'Scanner')

    def test_admin_exception_then_planner_approval(self):
        for item in self.doc['checklist']:
            main.update_checklist(self.doc['order_id'], item['id'],
                main.ChecklistInput(waiver_reason='Approved clinical exception'), user=ADMIN)
        self.doc['documents'] = [{'id': 'scan', 'name': 'scan.stl', 'category': 'scan'}]
        self.doc["documents"].extend([{"id": "xray", "category": "xray"}, {"id": "photo", "category": "photograph"}])
        main.submit_documents(self.doc['order_id'], user=SCANNER)
        main.assign_order(self.doc['order_id'], user=PLANNER)
        result = main.approve_documents(self.doc['order_id'],
            main.DocumentDecision(revision=self.doc['review_revision']), user=PLANNER)['order']
        self.assertEqual(result['status'], 'planning_in_progress')
        self.assertTrue(result['scanner_approved'])
        self.assertEqual(result['history'][-1]['status'], 'planning_in_progress')
        self.assertEqual(main.get_order(self.doc['order_id'], {'role': 'planning'})['status'], 'planning_in_progress')

    def test_scanner_cannot_authorize_exception(self):
        self.assert_status(403, main.update_checklist, self.doc['order_id'], 'upper_arch',
                           main.ChecklistInput(waiver_reason='missing'), user=SCANNER)

    def test_issue_attachment_is_linked_and_retry_keeps_one_copy(self):
        self.doc.update(status='manufactured', issues=[])
        order_id = self.doc['order_id']
        issue_id = main.add_issue(order_id, main.IssueInput(
            text='Tray needs revision', raised_to='production'), user=ADMIN)['issue_id']
        self.store.update_one.side_effect = lambda guard, change: SimpleNamespace(
            matched_count=int(self.update(guard, change) is not None))

        def attach(user):
            upload = UploadFile(filename='tray.stl', file=io.BytesIO(b'solid tray'),
                                headers=Headers({'content-type': 'application/octet-stream'}))
            return asyncio.run(main.upload_order_document(order_id, upload, user=user, issue_id=issue_id))

        with tempfile.TemporaryDirectory() as directory, patch.object(main.settings, 'data_dir', Path(directory)):
            self.assert_status(403, attach, dict(ADMIN, id=42))
            attach(ADMIN)
            order = attach(ADMIN)['order']
            self.assertEqual(len(order['documents']), 1)
            self.assertEqual(order['documents'][0]['issue_id'], order['issues'][0]['id'])
            self.assertEqual(order['documents'][0]['category'], 'issue')
            files = [p for p in Path(directory).rglob('*') if p.is_file()]
            self.assertEqual([p.read_bytes() for p in files], [b'solid tray'])

    def test_admin_can_upload_and_select_a_required_file(self):
        order_id = self.doc['order_id']
        self.store.update_one.side_effect = lambda guard, change: SimpleNamespace(
            matched_count=int(self.update(guard, change) is not None))
        upload = UploadFile(filename='upper.stl', file=io.BytesIO(b'solid scan'),
                            headers=Headers({'content-type': 'application/octet-stream'}))
        with tempfile.TemporaryDirectory() as directory, patch.object(main.settings, 'data_dir', Path(directory)):
            order = asyncio.run(main.upload_order_document(order_id, upload, user=ADMIN))['order']
        document = order['documents'][0]
        self.assertEqual(document['role'], 'admin')
        selection = main.ChecklistInput(document_ids=[document['id']])
        result = main.update_checklist(order_id, 'upper_arch', selection, user=ADMIN)['order']
        self.assertEqual(result['checklist'][0]['document_ids'], [document['id']])
        self.assertEqual(result['documents'][0]['category'], 'scan')
        self.assert_status(403, main.update_checklist, order_id, 'upper_arch',
                           main.ChecklistInput(verified=True), user=ADMIN)
        self.doc["documents"].extend([{"id": "xray", "category": "xray"}, {"id": "photo", "category": "photograph"}])
        self.assertEqual(main.submit_documents(order_id, user=ADMIN)['order']['status'], main.DOCUMENT_REVIEW)

    def test_uploaded_plan_cannot_be_used_in_scan_checklist(self):
        order_id = self.doc['order_id']
        self.store.update_one.side_effect = lambda guard, change: SimpleNamespace(
            matched_count=int(self.update(guard, change) is not None))
        upload = UploadFile(filename='plan.stl', file=io.BytesIO(b'solid plan'),
                            headers=Headers({'content-type': 'application/octet-stream'}))
        with tempfile.TemporaryDirectory() as directory, patch.object(main.settings, 'data_dir', Path(directory)):
            main.create_plan_version(order_id, user=ADMIN)
            result = asyncio.run(main.upload_order_document(order_id, upload, user=ADMIN, category='plan', plan_version=1))
        document = result['order']['documents'][0]
        self.assertEqual(document['category'], 'plan')
        self.assert_status(422, main.update_checklist, order_id, 'upper_arch',
                           main.ChecklistInput(document_ids=[document['id']]), user=ADMIN)

    def test_planner_can_attach_video_only_as_a_plan_document(self):
        order_id = self.doc['order_id']
        self.doc.update(status='submitted', scanner_approved=True)
        self.store.update_one.side_effect = lambda guard, change: SimpleNamespace(
            matched_count=int(self.update(guard, change) is not None))
        main.create_plan_version(order_id, user=PLANNER)
        with tempfile.TemporaryDirectory() as directory, patch.object(main.settings, 'data_dir', Path(directory)):
            for filename, mime in [('preview.MP4', 'video/mp4'), ('preview.mov', 'video/quicktime'),
                                   ('preview.webm', 'video/webm')]:
                with self.subTest(filename=filename):
                    upload = UploadFile(filename=filename, file=io.BytesIO(b'preview'),
                                        headers=Headers({'content-type': 'application/octet-stream'}))
                    with self.assertRaises(main.HTTPException) as error:
                        asyncio.run(main.upload_order_document(order_id, upload, user=PLANNER, category='scan'))
                    self.assertEqual(error.exception.status_code, 400)
                    result = asyncio.run(main.upload_order_document(
                        order_id, upload, user=PLANNER, category='plan', plan_version=1))
                    video = result['order']['documents'][-1]
                    self.assertEqual((video['category'], video['plan_version'], video['content_type']),
                                     ('plan', 1, mime))

    def test_admin_can_classify_an_unlinked_legacy_document(self):
        order_id = self.doc['order_id']
        self.doc['documents'] = [{'id': 'legacy', 'name': 'legacy.pdf'},
                                 {'id': 'scan', 'name': 'scan.stl'}]
        self.doc['scanner_history'] = [{'details': {'checklist': [{'document_ids': ['scan']}]}}]
        body = main.DocumentCategoryInput(category='plan')
        self.assert_status(403, main.classify_order_document, order_id, 'legacy', body, user=SCANNER)
        self.assert_status(409, main.classify_order_document, order_id, 'scan', body, user=ADMIN)

        def classify(guard, update):
            self.assertEqual(guard['documents.id'], 'legacy')
            self.doc['documents'][0]['category'] = update['$set']['documents.$.category']
            return SimpleNamespace(matched_count=1)

        self.store.update_one.side_effect = classify
        result = main.classify_order_document(order_id, 'legacy', body, user=ADMIN)
        self.assertEqual([file['category'] for file in result['order']['documents']], ['plan', 'scan'])

    def test_admin_can_submit_and_approve_complete_documents(self):
        order_id = self.doc['order_id']
        for item in self.doc['checklist']:
            document_ids = []
            for index in range(item['min_files']):
                key = f"{item['id']}-{index}"
                self.doc['documents'].append({'id': key, 'name': key + item['extensions'][0]})
                document_ids.append(key)
            item['document_ids'] = document_ids
        self.doc["documents"].extend([{"id": "xray", "category": "xray"}, {"id": "photo", "category": "photograph"}])
        review = main.submit_documents(order_id, user=ADMIN)['order']
        self.assertEqual(review['status'], main.DOCUMENT_REVIEW)
        main.assign_order(self.doc['order_id'], user=PLANNER)
        approved = main.approve_documents(order_id,
            main.DocumentDecision(revision=review['review_revision']), user=ADMIN)['order']
        self.assertEqual(approved['status'], 'planning_in_progress')
        self.assertTrue(approved['scanner_approved'])
        self.assertEqual(approved['planner_document_approval']['user_id'], ADMIN['id'])

    def test_admin_can_claim_order_dropped_by_planner(self):
        self.doc.update(status='submitted', scanner_approved=True)
        order_id = self.doc['order_id']
        main.assign_order(order_id, user=PLANNER)
        dropped = main.change_assignment(order_id, main.AssignmentChange(reason='Unavailable'), user=PLANNER)['order']
        self.assertEqual(dropped['status'], 'submitted')
        self.assertIsNone(dropped['assigned_planner'])
        claimed = main.admin_assign_order(order_id, main.AdminAssignment(user_id=ADMIN['id']), admin=ADMIN)['order']
        self.assertEqual(claimed['status'], 'planning_in_progress')
        self.assertEqual(claimed['assigned_planner']['id'], ADMIN['id'])

    def test_admin_reassignment_closes_at_clinician_approval(self):
        self.doc['assigned_planner'] = PLANNER
        for status in main.VISIBLE_PRODUCTION_STEPS:
            with self.subTest(status=status):
                self.doc['status'] = status
                self.assertFalse(main.public_order(self.doc)['planner_assignment_open'])
                self.assert_status(409, main.change_assignment, self.doc['order_id'],
                                   main.AssignmentChange(user_id=ADMIN['id']), user=ADMIN)

    def test_missing_request_visible_to_marketing(self):
        main.request_missing(self.doc['order_id'], main.MissingItemsInput(note='Please upload scans'), user=SCANNER)
        result = main.get_order(self.doc['order_id'], MARKETING)
        self.assertEqual(result['status'], 'scanner_missing')
        self.assertEqual(len(result['missing_request']['items']), sum(i['mandatory'] for i in self.doc['checklist']))

    def test_internal_teams_can_list_search_and_open_orders_across_stages(self):
        self.store.count_documents.return_value = 1
        cursor = self.store.find.return_value.sort.return_value.skip.return_value
        for status in ['scanner_review', 'planning_in_progress', 'cancelled', 'dispatch_completed']:
            self.doc['status'] = status
            if status == 'dispatch_completed':
                self.doc.pop('checklist')  # Historical order.
            cursor.limit.return_value = [self.doc]
            for role in ['marketing', 'scanner', 'planning', 'production']:
                user = {'role': role}
                with self.subTest(status=status, role=role):
                    for term in ['', self.doc['order_id']]:
                        result = main.list_orders(q=term, user=user)
                        query = self.store.find.call_args.args[0]
                        self.assertEqual(set(query), {'$or'} if term else set())
                        self.assertEqual(result['orders'][0]['status'], status)
                    detail = main.order_detail(self.doc['order_id'], user)['order']
                    self.assertEqual(detail['status'], status)
                    if status == 'scanner_review' and role in {'planning', 'production'}:
                        self.assertTrue(detail['workflow_read_only'])
                        self.assertIsNone(detail['production_progress']['status_group'])
                        self.assert_status(403, main.add_comment, self.doc['order_id'],
                                           main.CommentInput(text='Comment'), user=user)

    def test_claim_requires_approval(self):
        self.assert_status(409, main.assign_order, self.doc['order_id'], {'role': 'planning', 'id': 20, 'name': 'Planner'})
        self.store.find_one_and_update.assert_not_called()

    def test_approved_checklist_is_locked(self):
        self.doc['status'] = 'submitted'
        self.doc['scanner_approved'] = True
        self.assert_status(409, main.update_checklist, self.doc['order_id'], 'upper_arch',
                           main.ChecklistInput(), user=SCANNER)

    def test_linked_document_cannot_be_deleted(self):
        self.doc['documents'] = [{'id': 'a', 'name': 'upper.stl', 'role': 'scanner', 'checklist_id': 'upper_arch'}]
        self.assert_status(409, main.delete_order_document, self.doc['order_id'], 'a', user=SCANNER)

    def test_concurrent_edit_rejected(self):
        self.add_text_requirement()
        self.store.find_one_and_update.side_effect = None
        self.store.find_one_and_update.return_value = None
        self.assert_status(409, main.update_checklist, self.doc['order_id'], 'requirements',
                           main.ChecklistInput(text='Instructions'), user=MARKETING)

    def test_revision_blocks_stale_edit_even_with_same_timestamp(self):
        stale = deepcopy(self.doc)
        self.doc['review_revision'] = 1
        self.assert_status(409, main.save_scanner_change, stale,
                           {'checklist': stale['checklist']}, SCANNER, 'stale review')

    def test_upload_links_file_and_invalidates_previous_verification(self):
        item = self.doc['checklist'][0]
        item['verified'] = True
        item['waiver'] = {'reason': 'Old exception'}
        def upload_update(guard, change):
            return SimpleNamespace(matched_count=1 if self.update(guard, change) else 0)
        self.store.update_one.side_effect = upload_update
        upload = UploadFile(filename='upper.stl', file=io.BytesIO(b'solid scan'),
                            headers=Headers({'content-type': 'application/octet-stream'}))
        with tempfile.TemporaryDirectory() as directory, patch.object(main.settings, 'data_dir', Path(directory)):
            result = asyncio.run(main.upload_order_document(self.doc['order_id'], upload,
                user=SCANNER, checklist_id='upper_arch'))['order']
            self.assertEqual(len(result['documents']), 1)
            item = result['checklist'][0]
            self.assertEqual(item['document_ids'], [result['documents'][0]['id']])
            self.assertFalse(item['verified'])
            self.assertIsNone(item['waiver'])
            self.assertTrue(list(Path(directory).rglob('*')))

    def test_complete_review_releases_order_without_mapping(self):
        self.doc['documents'] = [{'id': 'scan', 'name': 'scan.stl', 'category': 'scan'}]
        order_id = self.doc['order_id']
        self.doc["documents"].extend([{"id": "xray", "category": "xray"}, {"id": "photo", "category": "photograph"}])
        first = main.submit_documents(order_id, user=MARKETING)['order']
        issue = main.DocumentIssues(revision=first['review_revision'], document_ids=['scan'],
                                    note='Please replace this scan')
        main.raise_document_issues(order_id, issue, user=PLANNER)
        self.assert_status(409, main.submit_documents, order_id, user=MARKETING)
        self.doc['documents'].append({'id': 'corrected', 'name': 'new.stl', 'category': 'scan'})
        second = main.submit_documents(order_id, user=MARKETING)['order']
        self.assert_status(409, main.approve_documents, order_id, issue, user=PLANNER)
        main.assign_order(self.doc['order_id'], user=PLANNER)
        result = main.approve_documents(order_id,
            main.DocumentDecision(revision=second['review_revision']), user=PLANNER)['order']
        self.assertEqual(result['status'], 'planning_in_progress')
        self.assertEqual(result['planner_document_approval']['user_id'], PLANNER['id'])
        self.assertFalse(any(i['document_ids'] for i in result['checklist']))

    def test_non_scan_documents_do_not_enable_submission(self):
        for document in [{'id': 'plan', 'category': 'plan'},
                         {'id': 'issue', 'category': 'scan', 'issue_id': 'issue'},
                         {'id': 'unclassified'}]:
            self.doc['documents'] = [document]
            self.assert_status(409, main.submit_documents, self.doc['order_id'], user=ADMIN)

    def test_missing_document_request_needs_no_file_selection(self):
        self.doc.update(status=main.DOCUMENT_REVIEW, review_revision=1,
                        documents=[{'id': 'scan', 'name': 'scan.stl', 'category': 'scan'}])
        self.assert_status(422, main.raise_document_issues, self.doc['order_id'],
                           main.DocumentIssues(revision=1, document_ids=['foreign'], note='Replace'), user=PLANNER)
        result = main.raise_document_issues(self.doc['order_id'],
            main.DocumentIssues(revision=1, note='Please upload lower arch'), user=PLANNER)['order']
        self.assertEqual(result['missing_request']['items'], [])
        self.assertEqual(result['missing_request']['scan_document_ids'], ['scan'])

    def test_legacy_correction_request_does_not_require_remapping(self):
        self.doc.update(status='scanner_missing', missing_request={'mappings': {'upper_arch': {}}},
                        documents=[{'id': 'scan', 'name': 'scan.stl', 'checklist_id': 'upper_arch'}])
        self.doc["documents"].extend([{"id": "xray", "category": "xray"}, {"id": "photo", "category": "photograph"}])
        self.assertEqual(main.submit_documents(self.doc['order_id'], user=ADMIN)['order']['status'],
                         main.DOCUMENT_REVIEW)
    def test_legacy_migration_targets_only_unassigned_unapproved_submissions(self):
        collection = MagicMock()
        with patch.object(main, '_orders_indexed', False), patch.object(main, 'orders', collection):
            # Bypass this test fixture's order_store patch.
            self.patch.stop()
            try:
                main.order_store()
                main.order_store()
            finally:
                self.patch.start()
        collection.update_many.assert_called_once()
        query, update = collection.update_many.call_args.args
        self.assertEqual(query, {'status': 'submitted', 'assigned_planner': None,
                                 'scanner_approved': {'$ne': True}})
        self.assertEqual(update['$set']['status'], 'scanner_review')

if __name__ == '__main__':
    unittest.main()
