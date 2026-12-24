"""عمليات العيادة. كل ما يخص مريضاً مقيد بمفتاح الهاتف الموثّق."""
import uuid
from datetime import date, datetime, timedelta

from .scheduling import available_slots
from .text import is_triple_name, phone_key

MAX_UPCOMING = 3
MAX_PATIENTS_PER_PHONE = 8
BOOKING_DAYS_AHEAD = 30
PATIENT_FIELDS = ["gender", "age", "national_id", "allergies", "chronic_diseases",
                  "current_medications", "family_history", "insurance"]
_COLUMNS = {"insurance": "insurance_company"}


class BookingError(Exception):
    """رسالتها تُعرض للمريض."""


async def clinic(conn):
    return await conn.fetchrow("select * from clinics limit 1")


async def doctors(conn):
    return await conn.fetch("select id, full_name from staff where is_doctor = 1 order by full_name")


async def enabled_fields(conn, doctor_id):
    off = {r["field_key"] for r in await conn.fetch(
        "select field_key from field_settings where doctor_id = $1 and enabled = 0", doctor_id)}
    return [f for f in PATIENT_FIELDS if f not in off]


async def slots(conn, clinic_row, doctor_id, day: date, now: datetime):
    if day < now.date() or day > now.date() + timedelta(days=BOOKING_DAYS_AHEAD):
        return []
    hours = await conn.fetchrow(
        "select is_off, start_min, end_min from day_overrides where doctor_id=$1 and day=$2",
        doctor_id, day)
    if hours is None:
        hours = await conn.fetchrow(
            "select is_off, start_min, end_min from working_hours where doctor_id=$1 and weekday=$2",
            doctor_id, day.isoweekday())
    is_off, start, end = tuple(hours) if hours else (0, 9 * 60, 17 * 60)
    busy = [(r["start_min"], r["duration_min"]) for r in await conn.fetch(
        "select start_min, duration_min from appointments "
        "where doctor_id=$1 and day=$2 and status <> 'cancelled'", doctor_id, day)]
    result = available_slots(is_off, start, end, busy,
                             clinic_row["session_min"], clinic_row["buffer_min"])
    if day == now.date():
        result = [s for s in result if s > now.hour * 60 + now.minute + 15]
    return result


async def next_days(conn, clinic_row, doctor_id, now, count=7):
    days = []
    for i in range(BOOKING_DAYS_AHEAD + 1):
        d = now.date() + timedelta(days=i)
        if await slots(conn, clinic_row, doctor_id, d, now):
            days.append(d)
            if len(days) == count:
                break
    return days


async def patients_by_phone(conn, phone):
    return await conn.fetch(
        "select id, full_name from patients where phone_key=$1 order by full_name", phone_key(phone))


async def create_patient(conn, clinic_id, phone, fields: dict, now):
    name = " ".join(str(fields.get("full_name", "")).split())
    if not is_triple_name(name) or len(name) > 100:
        raise BookingError("نحتاج الاسم الثلاثي كاملاً.")
    if len(await patients_by_phone(conn, phone)) >= MAX_PATIENTS_PER_PHONE:
        raise BookingError("وصلتم للحد الأقصى من الملفات لهذا الرقم، راجعوا العيادة.")
    row = {"id": uuid.uuid4(), "clinic_id": clinic_id, "full_name": name,
           "phone": "+" + phone.lstrip("+"), "phone_key": phone_key(phone)}
    for key in PATIENT_FIELDS:
        value = str(fields.get(key) or "").strip()[:500]
        if not value:
            continue
        if key == "age":
            if value.isdigit() and int(value) <= 130:
                row["birth_year"] = now.year - int(value)
        elif key == "gender":
            if value in ("male", "female"):
                row["gender"] = value
        else:
            row[_COLUMNS.get(key, key)] = value
    # أسماء الأعمدة من قائمة ثابتة أعلاه، والقيم كلها بارامترات.
    cols = ",".join(row)
    marks = ",".join(f"${i + 1}" for i in range(len(row)))
    await conn.execute(f"insert into patients ({cols}) values ({marks})", *row.values())
    return row["id"]


async def upcoming(conn, phone, now):
    return await conn.fetch(
        "select a.id, a.day, a.start_min, p.full_name, s.full_name as doctor "
        "from appointments a join patients p on p.id=a.patient_id join staff s on s.id=a.doctor_id "
        "where p.phone_key=$1 and a.status='upcoming' and (a.day > $2 or (a.day=$2 and a.start_min >= $3)) "
        "order by a.day, a.start_min",
        phone_key(phone), now.date(), now.hour * 60 + now.minute)


async def book(conn, clinic_row, phone, doctor_id, patient_id, day, start, complaint, source, now):
    async with conn.transaction():
        # نفس قفل trigger التضارب في قاعدة البيانات.
        await conn.execute("select pg_advisory_xact_lock(hashtext($1::text || $2::text))",
                           str(doctor_id), day.isoformat())
        if not await conn.fetchval("select 1 from patients where id=$1 and phone_key=$2",
                                   patient_id, phone_key(phone)):
            raise BookingError("الملف غير مرتبط برقمك.")
        if not await conn.fetchval("select 1 from staff where id=$1 and is_doctor=1", doctor_id):
            raise BookingError("الطبيب غير موجود.")
        if len(await upcoming(conn, phone, now)) >= MAX_UPCOMING:
            raise BookingError("لديك الحد الأقصى من المواعيد القادمة.")
        if start not in await slots(conn, clinic_row, doctor_id, day, now):
            raise BookingError("هذا الوقت لم يعد متاحاً.")
        await conn.execute(
            "insert into appointments (id, clinic_id, doctor_id, patient_id, day, start_min, "
            "duration_min, source, chief_complaint) values ($1,$2,$3,$4,$5,$6,$7,$8,$9)",
            uuid.uuid4(), clinic_row["id"], doctor_id, patient_id, day, start,
            clinic_row["session_min"], source, (complaint or "").strip()[:500] or None)


async def cancel(conn, phone, appointment_id, now):
    if appointment_id not in [r["id"] for r in await upcoming(conn, phone, now)]:
        raise BookingError("لم أجد هذا الموعد ضمن مواعيدك القادمة.")
    await conn.execute("update appointments set status='cancelled' where id=$1", appointment_id)
