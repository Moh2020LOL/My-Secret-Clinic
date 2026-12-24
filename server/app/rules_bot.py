"""البوت التقليدي: قوائم مرقمة، بدون أي API ذكاء اصطناعي.

الحالة في state["flow"] = {"step": ..., ...} وكل القيم قابلة للتحويل إلى JSON.
"""
import uuid
from datetime import date

from . import service
from .messages import Outgoing
from .text import format_day, format_minutes, is_triple_name, latin_digits

QUESTIONS = {
    "full_name": "اكتب الاسم الثلاثي للمريض:",
    "gender": "الجنس؟\n1- ذكر\n2- أنثى",
    "age": "العمر بالسنوات؟",
    "national_id": "رقم الهوية؟",
    "allergies": "هل لديه حساسية؟ من ماذا؟",
    "chronic_diseases": "هل لديه أمراض مزمنة؟",
    "current_medications": "ما الأدوية التي يتناولها حالياً؟",
    "family_history": "هل في العائلة أمراض وراثية أو مزمنة؟",
    "insurance": "اسم شركة التأمين الصحي؟",
}
SKIP_HINT = "\n(أرسل - للتخطي)"


def menu(ctx) -> Outgoing:
    return Outgoing(
        f"أهلاً بك في {ctx.clinic['name']} 👋\nهذا رد آلي.\n\n"
        "1- حجز موعد جديد\n2- إلغاء موعد\n3- العنوان والتواصل\n\n"
        f"أرسل رقم الخيار، أو 0 للرجوع هنا.\nللحالات الطارئة اتصل {ctx.settings.emergency_number}.")


INTENTS = (  # الإلغاء أولاً: «الغاء الحجز» ليست حجزاً
    ("2", ("الغ", "كنسل")),
    ("3", ("عنوان", "وين", "موقع")),
    ("1", ("حجز", "موعد")),
)


def intent(text):
    """فهم بسيط للكلام العادي محلياً بدون AI."""
    t = text.translate(str.maketrans("أإآ", "ااا"))
    return next((choice for choice, words in INTENTS if any(w in t for w in words)), None)


def _numbered(items):
    return "\n".join(f"{i}- {label}" for i, label in enumerate(items, 1))


def _pick(text, options):
    t = latin_digits(text).strip()
    if t.isdigit() and 1 <= int(t) <= len(options):
        return options[int(t) - 1]
    return None


async def handle(ctx, state, text):
    text = text.strip()
    flow = state.get("flow")
    if not flow or flow["step"] == "menu":
        text = intent(text) or text
    if text in ("0", "٠") or not flow:
        state["flow"] = {"step": "menu"}
        flow = state["flow"]
        if latin_digits(text) not in ("1", "2", "3"):
            return [menu(ctx)]
    return await _STEPS[flow["step"]](ctx, state, flow, text)


async def _menu(ctx, state, flow, text):
    choice = latin_digits(text)
    if choice == "3":
        c = ctx.clinic
        lines = [f"📍 {c['address'] or 'العنوان غير مسجل بعد'}"]
        if c["phone"]:
            lines.append(f"📞 {c['phone']}")
        return [Outgoing("\n".join(lines) + "\n\nأرسل 0 للقائمة.")]
    if choice not in ("1", "2"):
        return [menu(ctx)]
    if not state.get("phone"):
        flow["pending"] = choice
        flow["step"] = "contact"
        return [Outgoing("لتأكيد هويتك اضغط زر مشاركة رقم الجوال 👇", ask_contact=True)]
    return await (_start_booking if choice == "1" else _start_cancel)(ctx, state, flow)


async def _contact(ctx, state, flow, text):
    if not state.get("phone"):
        return [Outgoing("استعمل الزر لمشاركة رقمك، أو أرسل 0 للقائمة.", ask_contact=True)]
    start = _start_booking if flow["pending"] == "1" else _start_cancel
    return await start(ctx, state, flow)


async def _start_booking(ctx, state, flow):
    doctors = await service.doctors(ctx.conn)
    if not doctors:
        state.pop("flow")
        return [Outgoing("الحجز غير متاح حالياً.")]
    if len(doctors) == 1:
        flow["doctor"] = str(doctors[0]["id"])
        return await _ask_patient(ctx, state, flow)
    flow.update(step="doctor", options=[str(d["id"]) for d in doctors])
    return [Outgoing("اختر الطبيب:\n" + _numbered(d["full_name"] for d in doctors))]


async def _doctor(ctx, state, flow, text):
    choice = _pick(text, flow["options"])
    if choice is None:
        return [Outgoing("أرسل رقماً من القائمة، أو 0 للرجوع.")]
    flow["doctor"] = choice
    return await _ask_patient(ctx, state, flow)


async def _ask_patient(ctx, state, flow):
    patients = await service.patients_by_phone(ctx.conn, state["phone"])
    if not patients:
        return await _new_patient(ctx, state, flow)
    flow.update(step="patient", options=[str(p["id"]) for p in patients] + ["new"])
    return [Outgoing("الحجز لمن؟\n" + _numbered([p["full_name"] for p in patients] + ["مريض جديد"]))]


async def _patient(ctx, state, flow, text):
    choice = _pick(text, flow["options"])
    if choice is None:
        return [Outgoing("أرسل رقماً من القائمة، أو 0 للرجوع.")]
    if choice == "new":
        return await _new_patient(ctx, state, flow)
    flow["patient"] = state["last_patient_id"] = choice
    return _ask_complaint(flow)


async def _new_patient(ctx, state, flow):
    queue = ["full_name"] + await service.enabled_fields(ctx.conn, uuid.UUID(flow["doctor"]))
    flow.update(step="field", queue=queue, fields={})
    return [Outgoing(QUESTIONS["full_name"])]


async def _field(ctx, state, flow, text):
    key = flow["queue"][0]
    value = "" if text == "-" and key != "full_name" else text
    if key == "full_name" and not is_triple_name(value):
        return [Outgoing("نحتاج الاسم الثلاثي كاملاً.")]
    if key == "gender" and value:
        value = {"1": "male", "2": "female"}.get(latin_digits(value))
        if value is None:
            return [Outgoing("أرسل 1 أو 2، أو - للتخطي.")]
    if key == "age" and value:
        value = latin_digits(value)
        if not (value.isdigit() and int(value) <= 130):
            return [Outgoing("اكتب العمر كرقم، أو - للتخطي.")]
    flow["fields"][key] = value
    flow["queue"].pop(0)
    if flow["queue"]:
        return [Outgoing(QUESTIONS[flow["queue"][0]] + SKIP_HINT)]
    try:
        pid = await service.create_patient(
            ctx.conn, ctx.clinic["id"], state["phone"], flow["fields"], ctx.now)
    except service.BookingError as e:
        state.pop("flow")
        return [Outgoing(str(e))]
    flow["patient"] = state["last_patient_id"] = str(pid)
    return _ask_complaint(flow)


def _ask_complaint(flow):
    flow["step"] = "complaint"
    return [Outgoing("ما سبب الزيارة (الشكوى الأساسية)؟")]


async def _complaint(ctx, state, flow, text):
    if not text:
        return _ask_complaint(flow)
    flow["complaint"] = text[:500]
    return await _ask_day(ctx, state, flow)


async def _ask_day(ctx, state, flow, prefix=""):
    days = await service.next_days(ctx.conn, ctx.clinic, uuid.UUID(flow["doctor"]), ctx.now)
    if not days:
        state.pop("flow")
        return [Outgoing(prefix + "لا توجد مواعيد متاحة قريباً، تواصل مع العيادة.")]
    flow.update(step="day", options=[d.isoformat() for d in days])
    return [Outgoing(prefix + "اختر اليوم:\n" + _numbered(format_day(d) for d in days))]


async def _day(ctx, state, flow, text):
    choice = _pick(text, flow["options"])
    if choice is None:
        return [Outgoing("أرسل رقماً من القائمة، أو 0 للرجوع.")]
    free = await service.slots(ctx.conn, ctx.clinic, uuid.UUID(flow["doctor"]),
                               date.fromisoformat(choice), ctx.now)
    if not free:
        return await _ask_day(ctx, state, flow, "امتلأ هذا اليوم. ")
    flow.update(step="time", day=choice, options=free[:20])
    return [Outgoing("اختر الوقت:\n" + _numbered(format_minutes(s) for s in free[:20]))]


async def _time(ctx, state, flow, text):
    choice = _pick(text, flow["options"])
    if choice is None:
        return [Outgoing("أرسل رقماً من القائمة، أو 0 للرجوع.")]
    flow.update(step="confirm", start=choice)
    day = date.fromisoformat(flow["day"])
    return [Outgoing(f"تأكيد الحجز: {format_day(day)} الساعة {format_minutes(choice)}\n1- تأكيد\n0- إلغاء")]


async def _confirm(ctx, state, flow, text):
    if latin_digits(text) != "1":
        return [Outgoing("أرسل 1 للتأكيد أو 0 للإلغاء.")]
    day = date.fromisoformat(flow["day"])
    try:
        await service.book(ctx.conn, ctx.clinic, state["phone"], uuid.UUID(flow["doctor"]),
                           uuid.UUID(flow["patient"]), day, flow["start"], flow["complaint"],
                           "bot", ctx.now)
    except service.BookingError as e:
        return await _ask_day(ctx, state, flow, f"{e} ")
    state.pop("flow")
    return [Outgoing(
        f"✅ تم الحجز: {format_day(day)} الساعة {format_minutes(flow['start'])}\n"
        "إن كانت لديك صور (تقارير، أشعة، تحاليل، بطاقة تأمين) أرسلها الآن.\nأرسل 0 للقائمة.")]


async def _start_cancel(ctx, state, flow):
    rows = await service.upcoming(ctx.conn, state["phone"], ctx.now)
    if not rows:
        state.pop("flow")
        return [Outgoing("لا توجد مواعيد قادمة على رقمك.")]
    flow.update(step="cancel", options=[str(r["id"]) for r in rows])
    return [Outgoing("أي موعد تريد إلغاءه؟\n" + _numbered(
        f"{r['full_name']} — {format_day(r['day'])} {format_minutes(r['start_min'])}" for r in rows))]


async def _cancel(ctx, state, flow, text):
    choice = _pick(text, flow["options"])
    if choice is None:
        return [Outgoing("أرسل رقماً من القائمة، أو 0 للرجوع.")]
    flow.update(step="cancel_confirm", appointment=choice)
    return [Outgoing("متأكد من الإلغاء؟\n1- نعم\n0- لا")]


async def _cancel_confirm(ctx, state, flow, text):
    if latin_digits(text) != "1":
        return [Outgoing("أرسل 1 للإلغاء أو 0 للرجوع.")]
    state.pop("flow")
    try:
        await service.cancel(ctx.conn, state["phone"], uuid.UUID(flow["appointment"]), ctx.now)
    except service.BookingError as e:
        return [Outgoing(str(e))]
    return [Outgoing("تم إلغاء الموعد.")]


_STEPS = {
    "menu": _menu, "contact": _contact, "doctor": _doctor, "patient": _patient,
    "field": _field, "complaint": _complaint, "day": _day, "time": _time,
    "confirm": _confirm, "cancel": _cancel, "cancel_confirm": _cancel_confirm,
}
