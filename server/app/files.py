import io
import uuid

from PIL import Image, ImageOps


def compress(data: bytes) -> bytes:
    with Image.open(io.BytesIO(data)) as im:
        im = ImageOps.exif_transpose(im).convert("RGB")
        im.thumbnail((1600, 1600))
        out = io.BytesIO()
        im.save(out, "JPEG", quality=75)
        return out.getvalue()


async def save_image(conn, settings, http, clinic_id, patient_id, data: bytes):
    jpeg = compress(data)
    file_id = uuid.uuid4()
    path = f"{clinic_id}/{patient_id}/{file_id}.jpg"
    r = await http.post(
        f"{settings.supabase_url}/storage/v1/object/patient-files/{path}",
        headers={"apikey": settings.supabase_secret_key,
                 "Authorization": f"Bearer {settings.supabase_secret_key}",
                 "Content-Type": "image/jpeg"},
        content=jpeg)
    r.raise_for_status()
    await conn.execute(
        "insert into patient_files (id, clinic_id, patient_id, category, storage_path, size_bytes) "
        "values ($1,$2,$3,'exam',$4,$5)", file_id, clinic_id, patient_id, path, len(jpeg))
