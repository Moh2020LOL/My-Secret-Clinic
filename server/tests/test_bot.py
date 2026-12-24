"""يحتاج TEST_DATABASE_URL لقاعدة فارغة (تُمسح!). CI يوفرها."""
import asyncio
import hashlib
import hmac
import io
import json
import os
from datetime import datetime
from pathlib import Path

import asyncpg
import httpx
import pytest
from fastapi.testclient import TestClient
from PIL import Image

from app import reminders
from app.ai_bot import PHRASES
from app.channels import Telegram
from app.config import Settings
from app.dispatcher import Dispatcher
from app.main import create_app
from app.messages import Incoming
from app.rules_bot import intent
from app.scheduling import available_slots

ROOT = Path(__file__).resolve().parents[2]
DB = os.environ.get("TEST_DATABASE_URL", "")
needs_db = pytest.mark.skipif(not DB, reason="TEST_DATABASE_URL not set")
DOCTOR_USER = "11111111-1111-1111-1111-111111111111"


def test_slots_match_dart():
    assert available_slots(0, 540, 660, [], 20, 10) == [540, 570, 600, 630]
    assert available_slots(0, 540, 660, [(570, 30)], 20, 10) == [540, 610, 640]
    assert available_slots(1, 540, 660, [], 20, 0) == []


def test_telegram_accepts_only_own_contact():
    def update(user_id):
        return {"update_id": 1, "message": {"chat": {"id": 5, "type": "private"}, "from": {"id": 5},
                                             "contact": {"user_id": user_id, "phone_number": "97059"}}}
    assert Telegram.parse(update(5)).phone == "97059"
    assert Telegram.parse(update(6)).phone is None


class Channel:
    def __init__(self):
        self.sent = []

    async def send(self, chat_id, out):
        self.sent.append(out)

    async def download(self, ref):
        buf = io.BytesIO()
        Image.new("RGB", (2000, 1000)).save(buf, "PNG")
        return buf.getvalue()


async def no_sleep(_):
    pass


async def setup(mode):
    conn = await asyncpg.connect(DB)
    await conn.execute("drop schema if exists public cascade; create schema public;"
                       "drop schema if exists auth cascade; drop schema if exists storage cascade;"
                       "drop publication if exists powersync;")
    await conn.execute((ROOT / "server/tests/supabase_stub.sql").read_text())
    for f in sorted((ROOT / "supabase/migrations").glob("*.sql")):
        await conn.execute(f.read_text())
    await conn.execute(f"insert into auth.users values ('{DOCTOR_USER}','d@x.co')")
    async with conn.transaction():
        await conn.execute(f"select set_config('test.uid','{DOCTOR_USER}',true)")
        await conn.execute("select create_clinic('عيادة الاختبار','د. أحمد')")
    await conn.execute("update clinics set bot_mode=$1", mode)
    await conn.close()


class Chat:
    def __init__(self, pool, http, **settings):
        self.channel, self.n = Channel(), 0
        s = Settings(supabase_url="https://sb.test", supabase_secret_key="k", **settings)
        self.d = Dispatcher(s, pool, http, {"whatsapp": self.channel},
                            clock=lambda: datetime(2027, 1, 4, 8, 0, tzinfo=s.tz), sleep=no_sleep)

    async def say(self, text="", phone="970591234567", image=None, message_id=None):
        self.n += 1
        before = len(self.channel.sent)
        await self.d.process(Incoming("whatsapp", phone, message_id or f"{phone}-{self.n}",
                                      text=text, phone=phone, image=image))
        return "\n".join(o.text for o in self.channel.sent[before:])


def run(mode, scenario, handler=None, **settings):
    async def main():
        await setup(mode)
        async with asyncpg.create_pool(DB) as pool:
            transport = httpx.MockTransport(handler or (lambda r: httpx.Response(200, json={})))
            async with httpx.AsyncClient(transport=transport) as http:
                await scenario(Chat(pool, http, **settings), pool)
    asyncio.run(main())


@needs_db
def test_rule_bot_books_saves_image_and_cancels():
    async def scenario(chat, pool):
        assert "حجز موعد" in await chat.say("مرحبا")
        assert "الاسم الثلاثي" in await chat.say("١")
        assert "الاسم الثلاثي" in await chat.say("محمد علي")
        await chat.say("محمد علي حسن")
        for answer in ["1", "٣٠", "-", "بنسلين", "-", "-", "-", "-"]:
            reply = await chat.say(answer)
        assert "سبب الزيارة" in reply
        assert "اختر اليوم" in await chat.say("صداع")
        assert "اختر الوقت" in await chat.say("1")
        assert "تأكيد" in await chat.say("1")
        assert "تم الحجز" in await chat.say("1", message_id="confirm")
        assert await chat.say("1", message_id="confirm") == ""  # إعادة إرسال من المنصة
        row = await pool.fetchrow("select * from appointments")
        assert (row["source"], row["needs_review"], row["chief_complaint"]) == ("bot", 0, "صداع")
        assert await pool.fetchval("select allergies from patients") == "بنسلين"
        assert "تم حفظ" in await chat.say(image="media1")
        assert await pool.fetchval("select count(*) from patient_files") == 1
        # رقم آخر لا يرى ولا يلغي مواعيد غيره
        await chat.say("0", phone="970599999999")
        assert "لا توجد مواعيد" in await chat.say("2", phone="970599999999")
        await chat.say("0")
        assert "أي موعد" in await chat.say("2")
        await chat.say("1")
        assert "تم إلغاء" in await chat.say("1")
        assert await pool.fetchval("select status from appointments") == "cancelled"
    run("rules", scenario)


@needs_db
def test_off_mode_is_silent():
    async def scenario(chat, pool):
        assert await chat.say("مرحبا") == ""
    run("off", scenario)


def test_phrases_exist_in_rule_bot():
    source = (ROOT / "server/app/rules_bot.py").read_text()
    for phrase in PHRASES:
        assert phrase.split("\n")[0] in source, phrase


def test_free_text_intent():
    assert intent("بدي أحجز") == "1"
    assert intent("الغاء الحجز") == "2"
    assert intent("وين العيادة؟") == "3"
    assert intent("مرحبا") is None


@needs_db
def test_gemini_only_styles_and_never_sees_patient_text():
    sent = []

    def gemini(request):
        sent.append(request.content.decode())
        rows = [[f"لطفاً {p}"] for p in PHRASES]
        rows[2] = ["عمرك 99؟"]  # غيّر الأرقام: يجب رفضه
        return httpx.Response(200, json={"candidates": [{"content": {"parts": [
            {"text": json.dumps(rows, ensure_ascii=False)}]}}]})

    async def scenario(chat, pool):
        await chat.say("بدي أحجز اسمي سري جداً")
        assert "لطفاً اكتب الاسم" in "\n".join(o.text for o in chat.channel.sent)
        await chat.say("محمد علي حسن")
        await chat.say("1")
        assert chat.channel.sent[-1].text.startswith("العمر بالسنوات؟")
        assert len(sent) == 1 and "محمد" not in sent[0] and "سري" not in sent[0]

    run("ai", scenario, gemini, gemini_key="x")


@needs_db
def test_gemini_failure_keeps_original_text():
    async def scenario(chat, pool):
        assert "اكتب الاسم الثلاثي" in await chat.say("بدي أحجز")

    run("ai", scenario, lambda r: httpx.Response(500), gemini_key="x")


@needs_db
def test_webhooks_require_signatures():
    asyncio.run(setup("off"))
    s = Settings(database_url=DB, telegram_secret="tg", whatsapp_app_secret="wa",
                 whatsapp_verify_token="vt", telegram_token="", public_url="")
    with TestClient(create_app(s)) as client:
        assert client.post("/webhook/telegram", json={}).status_code == 403
        assert client.post("/webhook/telegram", json={},
                           headers={"x-telegram-bot-api-secret-token": "tg"}).status_code == 200
        assert client.post("/webhook/whatsapp", content=b"{}").status_code == 403
        sig = "sha256=" + hmac.new(b"wa", b"{}", hashlib.sha256).hexdigest()
        assert client.post("/webhook/whatsapp", content=b"{}",
                           headers={"x-hub-signature-256": sig}).status_code == 200
        q = "hub.mode=subscribe&hub.verify_token=vt&hub.challenge=42"
        assert client.get(f"/webhook/whatsapp?{q}").text == "42"


@needs_db
def test_reminder_sent_once_to_verified_phone():
    async def run():
        await setup("rules")
        pool = await asyncpg.create_pool(DB, min_size=1, max_size=2)
        try:
            clinic = await pool.fetchval("update clinics set reminders=1 returning id")
            doctor = await pool.fetchval("select id from staff limit 1")
            patient = await pool.fetchval(
                "insert into patients(clinic_id, full_name, phone, phone_key) "
                "values ($1,'سعيد علي حسن','+970599000111','599000111') returning id", clinic)
            await pool.execute(
                "insert into appointments(clinic_id, doctor_id, patient_id, day, start_min, "
                "duration_min) values ($1,$2,$3,'2027-01-05',600,20)", clinic, doctor, patient)
            await pool.execute("insert into bot_conversations(channel, chat_id, state) values "
                               "('telegram','5','{\"phone\":\"970599000111\"}')")
            channel = Channel()
            s = Settings(telegram_token="t")
            args = (pool, s, {"telegram": channel})
            assert await reminders.run_once(*args, datetime(2027, 1, 4, 8)) == 0
            assert await reminders.run_once(*args, datetime(2027, 1, 4, 12)) == 1
            assert await reminders.run_once(*args, datetime(2027, 1, 4, 13)) == 0
            assert "10:00" in channel.sent[0].text
        finally:
            await pool.close()
    asyncio.run(run())
