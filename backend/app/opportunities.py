"""Authenticated CRM endpoints and the clinic conversion lock."""

import io
import logging
from contextlib import contextmanager
import re
from datetime import datetime, timezone
from pathlib import Path
from typing import Annotated, Literal
from uuid import uuid4

from bson import ObjectId
from fastapi import APIRouter, Depends, File, Form, HTTPException, Query, UploadFile
from fastapi.responses import FileResponse
from PIL import ExifTags, Image, ImageDraw, ImageFont, ImageOps, UnidentifiedImageError
from pymongo.errors import OperationFailure, PyMongoError, ServerSelectionTimeoutError
from PIL.TiffImagePlugin import IFDRational
from pydantic import BaseModel, ConfigDict, Field, ValidationError, field_validator

logger = logging.getLogger(__name__)
SCHEMA = Path(__file__).with_name("opportunity_schema.sql")
MAX_PHOTO_BYTES = 12 * 1024 * 1024


class OpportunityFields(BaseModel):
    model_config = ConfigDict(str_strip_whitespace=True)
    clinic_name: str = Field(min_length=1, max_length=200)
    doctor_name: str = Field(min_length=1, max_length=200)
    address: str = Field(min_length=1, max_length=1000)
    state: str = Field(min_length=1, max_length=100)
    city: str = Field(min_length=1, max_length=100)
    contact_number: str = Field(pattern=r"^\+?[0-9 ()-]{7,24}$")
    email: str | None = Field(default=None, max_length=254)

    @field_validator("email")
    @classmethod
    def validate_email(cls, value):
        if value and not re.fullmatch(r"[^\s@]+@[^\s@]+\.[^\s@]+", value):
            raise ValueError("Enter a valid email address")
        return value or None

    @field_validator("contact_number")
    @classmethod
    def validate_phone(cls, value):
        if not 7 <= sum(ch.isdigit() for ch in value) <= 15:
            raise ValueError("Enter a valid contact number")
        return value


class Note(BaseModel):
    content: str

    @field_validator("content")
    @classmethod
    def validate_content(cls, value):
        value = value.strip()
        if not 1 <= len(value.split()) <= 400:
            raise ValueError("A note must contain 1 to 400 words")
        return value


class Capture(BaseModel):
    latitude: float = Field(ge=-90, le=90)
    longitude: float = Field(ge=-180, le=180)
    captured_at: datetime

    @field_validator("captured_at")
    @classmethod
    def validate_timestamp(cls, value):
        if value.utcoffset() is None:
            raise ValueError("Capture time must include a timezone")
        return value.astimezone(timezone.utc)


class PhotoBatch(BaseModel):
    platform: Literal["web", "android"]
    captures: list[Capture] = Field(default_factory=list, max_length=4)


class OpportunityForm(OpportunityFields, PhotoBatch):
    expected_updated_at: datetime | None = None
    retain_photos: list[str] = Field(default_factory=list, max_length=4)
    notes: list[Note] = Field(default_factory=list)


def find_opportunity(cur, opportunity_id, user, *, lock=False):
    cur.execute(
        "SELECT o.*, u.name AS creator_name FROM opportunities o "
        "LEFT JOIN users u ON u.id=o.user_id "
        "WHERE o.opportunity_id=%s AND (%s OR o.user_id=%s)"
        + (" FOR UPDATE OF o" if lock else ""),
        (opportunity_id, user["role"] == "admin", user["id"]),
    )
    row = cur.fetchone()
    if not row:
        raise HTTPException(404, "Opportunity not found")
    return row


def lock_open_opportunity(cur, opportunity_id, user):
    row = find_opportunity(cur, opportunity_id, user, lock=True)
    if row["status"] != "opportunity":
        raise HTTPException(409, "This opportunity has already been converted")
    return row


def gps_dms(value):
    degrees = int(abs(value))
    minutes = (abs(value) - degrees) * 60
    seconds = round((minutes % 1) * 60 * 10000)
    return (IFDRational(degrees), IFDRational(int(minutes)), IFDRational(seconds, 10000))


def encode_photo(raw, capture):
    try:
        with Image.open(io.BytesIO(raw), formats=["JPEG", "PNG", "WEBP"]) as source:
            if source.width * source.height > 32_000_000:
                raise HTTPException(422, "Photo resolution is too large")
            image = ImageOps.exif_transpose(source).convert("RGB")
    except (UnidentifiedImageError, OSError, Image.DecompressionBombError) as exc:
        raise HTTPException(422, "Choose a valid JPEG, PNG or WebP photo") from exc
    image.thumbnail((2400, 2400))
    exif = Image.Exif()
    if capture:
        stamp = capture.captured_at
        exif_stamp = stamp.strftime("%Y:%m:%d %H:%M:%S")
        exif[306] = exif_stamp
        exif[ExifTags.IFD.Exif] = {36867: exif_stamp, 36881: "+00:00"}
        exif[ExifTags.IFD.GPSInfo] = {
            1: "N" if capture.latitude >= 0 else "S",
            2: gps_dms(capture.latitude),
            3: "E" if capture.longitude >= 0 else "W",
            4: gps_dms(capture.longitude),
            7: tuple(IFDRational(v) for v in (stamp.hour, stamp.minute, stamp.second)),
            29: stamp.strftime("%Y:%m:%d"),
        }
        lines = (stamp.strftime("%Y-%m-%d %H:%M:%S UTC"),
                 f"Lat {capture.latitude:.6f}   Lon {capture.longitude:.6f}")
        if image.width < 320 or image.height < 100:
            raise HTTPException(422, "Captured photo is too small")
        size = max(14, image.width // 38)
        font = ImageFont.load_default(size=size)
        draw = ImageDraw.Draw(image)
        top = image.height - size * 4
        draw.rectangle((0, top, image.width, image.height), fill="black")
        for i, line in enumerate(lines):
            draw.text((size, top + size // 2 + i * size * 1.5), line, font=font, fill="white")
    output = io.BytesIO()
    image.save(output, "JPEG", quality=88, exif=exif)
    return output.getvalue()


def router_for(connection, clinic_manager, mongo, root):
    router = APIRouter(prefix="/api/opportunities")
    photos = mongo.opportunity
    notes = mongo.opportunity_notes

    @router.on_event("startup")
    def migrate():
        with contextmanager(connection)() as conn:
            conn.execute(SCHEMA.read_text(encoding="utf-8"))
        # The notes cursor uses opportunity ID followed by Mongo's ordered ID.
        try:
            notes.create_index([("opportunity_id", 1), ("_id", -1)])
        except (OperationFailure, ServerSelectionTimeoutError):
            logger.warning("Opportunity note index unavailable", exc_info=True)

    def metadata(opportunity_id):
        return (photos.find_one({"_id": opportunity_id}) or {}).get("photos", [])

    def public_photos(items):
        return [
            {key: value.replace(tzinfo=timezone.utc)
             if isinstance(value, datetime) and value.tzinfo is None else value
             for key, value in item.items() if key != "storage_key"}
            for item in items
        ]

    def note_document(opportunity_id, note, user):
        return {"opportunity_id": opportunity_id, "content": note.content,
                "created_by": user["id"], "author": user["name"],
                "created_at": datetime.now(timezone.utc)}

    @router.get("")
    def listing(q: str = "", state: str = "", city: str = "",
                status: Literal["", "opportunity", "client"] = "",
                page: Annotated[int, Query(ge=1, le=100000)] = 1,
                user=Depends(clinic_manager), conn=Depends(connection)):
        conditions = ["(%s OR o.user_id=%s)"]
        values = [user["role"] == "admin", user["id"]]
        if q.strip():
            conditions.append("(strpos(lower(o.clinic_name), lower(%s)) > 0 OR "
                              "strpos(lower(o.doctor_name), lower(%s)) > 0 OR "
                              "strpos(o.contact_number, %s) > 0)")
            values.extend([q.strip()] * 3)
        for column, value in (("state", state), ("city", city), ("status", status)):
            if value:
                conditions.append(f"lower(o.{column})=lower(%s)")
                values.append(value.strip())
        where = " AND ".join(conditions)
        total = conn.execute(f"SELECT count(*) AS total FROM opportunities o WHERE {where}", values).fetchone()
        rows = conn.execute(
            f"SELECT o.* FROM opportunities o WHERE {where} "
            "ORDER BY o.created_at DESC, o.opportunity_id DESC LIMIT 20 OFFSET %s",
            [*values, (page - 1) * 20],
        ).fetchall()
        return {"opportunities": rows, **total}

    @router.get("/summary")
    def summary(user=Depends(clinic_manager), conn=Depends(connection)):
        return conn.execute(
            "SELECT count(*) AS total, count(*) FILTER (WHERE status='opportunity') AS opportunities, "
            "count(*) FILTER (WHERE status='client') AS clients, "
            "COALESCE(array_agg(DISTINCT state ORDER BY state) FILTER (WHERE state <> ''), ARRAY[]::text[]) AS states "
            "FROM opportunities WHERE %s OR user_id=%s",
            (user["role"] == "admin", user["id"]),
        ).fetchone()

    def parse_payload(model, payload):
        try:
            return model.model_validate_json(payload)
        except ValidationError as exc:
            raise HTTPException(422, exc.errors(include_context=False, include_input=False)) from exc

    def save(form, files, user, conn, opportunity_id=None, remove_photo=None):
        edit_fields = isinstance(form, OpportunityForm)
        retained = set(form.retain_photos) if edit_fields else set()
        initial_notes = form.notes if edit_fields else []
        if len(files) > 4 or (edit_fields and (
                len(retained) != len(form.retain_photos) or
                not 1 <= len(retained) + len(files) <= 4 or
                (opportunity_id is None and retained))):
            raise HTTPException(422, "Save between one and four photos")
        if (form.platform == "android" and len(form.captures) != len(files)) or (
                form.platform == "web" and form.captures):
            raise HTTPException(422, "Each Android photo must include GPS and capture time")
        if opportunity_id is not None and initial_notes:
            raise HTTPException(422, "Use the notes endpoint to append notes")
        new_files = []
        for index, file in enumerate(files):
            raw = file.file.read(MAX_PHOTO_BYTES + 1)
            if len(raw) > MAX_PHOTO_BYTES:
                raise HTTPException(413, "Each photo must be 12 MB or smaller")
            capture = form.captures[index] if form.captures else None
            new_files.append((encode_photo(raw, capture), capture))
        fields = form.model_dump(include=set(OpportunityFields.model_fields)) if edit_fields else {}
        written, removed = [], []
        previous = None
        photo_update_attempted = False
        revision = uuid4().hex
        creating = opportunity_id is None
        try:
            with conn.transaction(), conn.cursor() as cur:
                if creating:
                    cur.execute(
                        "INSERT INTO opportunities (clinic_name,doctor_name,address,state,city,contact_number,email,user_id) "
                        "VALUES (%(clinic_name)s,%(doctor_name)s,%(address)s,%(state)s,%(city)s,%(contact_number)s,%(email)s,%(user_id)s) "
                        "RETURNING *", {**fields, "user_id": user["id"]},
                    )
                    row = cur.fetchone()
                    opportunity_id = row["opportunity_id"]
                else:
                    # Conversion locks clinic fields; follow-up photos remain manageable.
                    existing = (lock_open_opportunity(cur, opportunity_id, user) if edit_fields
                                else find_opportunity(cur, opportunity_id, user, lock=True))
                    if edit_fields and form.expected_updated_at is not None and (
                            form.expected_updated_at != existing["updated_at"]):
                        raise HTTPException(409, "This opportunity has changed. Reload it before saving.")
                    if edit_fields:
                        cur.execute(
                            "UPDATE opportunities SET clinic_name=%(clinic_name)s,doctor_name=%(doctor_name)s,"
                            "address=%(address)s,state=%(state)s,city=%(city)s,contact_number=%(contact_number)s,"
                            "email=%(email)s,updated_at=NOW() WHERE opportunity_id=%(id)s RETURNING *",
                            {**fields, "id": opportunity_id},
                        )
                    else:
                        cur.execute("UPDATE opportunities SET updated_at=NOW() "
                                    "WHERE opportunity_id=%s RETURNING *", (opportunity_id,))
                    row = cur.fetchone()
                previous = photos.find_one({"_id": opportunity_id})
                old_items = (previous or {}).get("photos", [])
                old_ids = {item["photo_id"] for item in old_items}
                if not edit_fields:
                    if remove_photo is not None and remove_photo not in old_ids:
                        raise HTTPException(404, "Photo not found")
                    retained = old_ids - {remove_photo}
                    if not 0 <= len(retained) + len(new_files) <= 4:
                        raise HTTPException(422, "Save at most four photos")
                if not retained <= old_ids:
                    raise HTTPException(409, "Photos have changed. Reload the opportunity.")
                items = [item for item in old_items if item["photo_id"] in retained]
                removed = [root / item["storage_key"] for item in old_items if item["photo_id"] not in retained]
                for data, capture in new_files:
                    photo_id = uuid4().hex
                    key = f"{opportunity_id}/{photo_id}.jpg"
                    path = root / key
                    path.parent.mkdir(parents=True, exist_ok=True)
                    written.append(path)
                    path.write_bytes(data)
                    items.append({"photo_id": photo_id, "storage_key": key,
                                  "source": "camera" if capture else "upload",
                                  "uploaded_by": user["id"], "uploaded_at": datetime.now(timezone.utc),
                                  **(capture.model_dump() if capture else {})})
                photo_update_attempted = True
                photos.replace_one({"_id": opportunity_id}, {"_id": opportunity_id,
                                   "opportunity_id": opportunity_id, "revision": revision,
                                   "photos": items}, upsert=True)
                if initial_notes:
                    notes.insert_many([note_document(opportunity_id, note, user) for note in initial_notes])
        except Exception:
            try:
                safe_to_clean = not photo_update_attempted
                if photo_update_attempted:
                    # Match this write so recovery cannot overwrite a concurrent edit.
                    applied = {"_id": opportunity_id, "revision": revision}
                    if previous is None:
                        safe_to_clean = photos.delete_one(applied).deleted_count == 1
                    else:
                        safe_to_clean = photos.replace_one(applied, previous).matched_count == 1
                    if creating and initial_notes:
                        notes.delete_many({"opportunity_id": opportunity_id})
                if safe_to_clean:
                    for path in written:
                        cleanup(path)
            except PyMongoError:
                logger.exception("Could not roll back opportunity storage for %s", opportunity_id)
            raise
        for path in removed:
            cleanup(path)
        return {"opportunity": row, "photos": public_photos(items)}

    @router.post("", status_code=201)
    def create(payload: Annotated[str, Form()], files: Annotated[list[UploadFile], File()],
               user=Depends(clinic_manager), conn=Depends(connection, use_cache=False)):
        return save(parse_payload(OpportunityForm, payload), files, user, conn)

    @router.put("/{opportunity_id}")
    def update(opportunity_id: int, payload: Annotated[str, Form()],
               files: Annotated[list[UploadFile] | None, File()] = None,
               user=Depends(clinic_manager), conn=Depends(connection, use_cache=False)):
        return save(parse_payload(OpportunityForm, payload), files or [], user, conn, opportunity_id)

    @router.get("/{opportunity_id}")
    def detail(opportunity_id: int, user=Depends(clinic_manager), conn=Depends(connection)):
        with conn.cursor() as cur:
            row = find_opportunity(cur, opportunity_id, user)
        return {"opportunity": row, "photos": public_photos(metadata(opportunity_id))}

    @router.post("/{opportunity_id}/photos", status_code=201)
    def add_photos(opportunity_id: int, payload: Annotated[str, Form()],
                   files: Annotated[list[UploadFile], File()],
                   user=Depends(clinic_manager), conn=Depends(connection, use_cache=False)):
        return save(parse_payload(PhotoBatch, payload), files, user, conn, opportunity_id)

    @router.delete("/{opportunity_id}/photos/{photo_id}", status_code=204)
    def delete_photo(opportunity_id: int, photo_id: str,
                     user=Depends(clinic_manager), conn=Depends(connection, use_cache=False)):
        save(PhotoBatch(platform="web"), [], user, conn, opportunity_id, remove_photo=photo_id)

    @router.get("/{opportunity_id}/photos/{photo_id}")
    def photo(opportunity_id: int, photo_id: str,
              user=Depends(clinic_manager), conn=Depends(connection)):
        with conn.cursor() as cur:
            find_opportunity(cur, opportunity_id, user)
        for item in metadata(opportunity_id):
            if item["photo_id"] == photo_id:
                path = root / item["storage_key"]
                if path.is_file():
                    return FileResponse(path, media_type="image/jpeg", headers={"Cache-Control": "private, no-store"})
        raise HTTPException(404, "Photo not found")

    @router.get("/{opportunity_id}/notes")
    def history(opportunity_id: int, before: str = "",
                user=Depends(clinic_manager), conn=Depends(connection)):
        with conn.cursor() as cur:
            find_opportunity(cur, opportunity_id, user)
        query = {"opportunity_id": opportunity_id}
        if before:
            if not ObjectId.is_valid(before):
                raise HTTPException(422, "Invalid note cursor")
            query["_id"] = {"$lt": ObjectId(before)}
        result = list(notes.find(query).sort("_id", -1).limit(21))
        more = len(result) > 20
        items = [serialize_note(item) for item in result[:20]]
        return {"notes": items, "next": items[-1]["note_id"] if more else None}

    @router.post("/{opportunity_id}/notes", status_code=201)
    def append(opportunity_id: int, note: Note,
               user=Depends(clinic_manager), conn=Depends(connection)):
        with conn.cursor() as cur:
            find_opportunity(cur, opportunity_id, user)
        document = note_document(opportunity_id, note, user)
        notes.insert_one(document)
        return {"note": serialize_note(document)}

    return router


def serialize_note(document):
    item = dict(document)
    item["note_id"] = str(item.pop("_id"))
    if item["created_at"].tzinfo is None:
        item["created_at"] = item["created_at"].replace(tzinfo=timezone.utc)
    return item


def cleanup(path):
    try:
        path.unlink(missing_ok=True)
    except OSError:
        logger.warning("Could not remove opportunity photo %s", path, exc_info=True)
