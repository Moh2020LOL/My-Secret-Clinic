"""تذكير قبل يوم، فقط لمن راسل البوت برقم موثّق (شرط واتساب وتيليجرام)."""
import json
import logging

import httpx

from .messages import Outgoing
from .text import format_day, format_minutes, phone_key

log = logging.getLogger("iyadati")
HOURS = range(10, 20)  # لا نزعج المرضى خارجها


async def run_once(pool, settings, channels, now):
    if now.hour not in HOURS:
        return 0
    clinic = await pool.fetchrow("select name, reminders from clinics limit 1")
    if not clinic or not clinic["reminders"]:
        return 0
    rows = await pool.fetch(
        "select a.id, a.day, a.start_min, p.full_name, p.phone_key "
        "from appointments a join patients p on p.id = a.patient_id "
        "where a.status = 'upcoming' and a.needs_review = 0 and a.day = $1::date + 1 "
        "and not exists (select 1 from bot_reminders r where r.appointment_id = a.id "
        "and r.day = a.day and r.start_min = a.start_min)", now.date())
    if not rows:
        return 0

    template = settings.whatsapp_reminder_template
    chats = {}
    # تيليجرام أولاً (مجاني)، ثم واتساب إن وُجد قالب معتمد.
    for c in await pool.fetch("select channel, chat_id, state from bot_conversations "
                              "order by channel, updated_at desc"):
        phone = json.loads(c["state"]).get("phone")
        ready = (settings.telegram_token if c["channel"] == "telegram"
                 else settings.whatsapp_token and template)
        if phone and ready:
            chats.setdefault(phone_key(phone), (c["channel"], c["chat_id"]))

    sent = 0
    for a in rows:
        target = chats.get(a["phone_key"])
        if not target:
            continue
        claim = (a["id"], a["day"], a["start_min"])
        if not await pool.fetchval(
                "insert into bot_reminders(appointment_id, day, start_min) values ($1,$2,$3) "
                "on conflict do nothing returning 1", *claim):
            continue
        channel, chat_id = target
        day, at = format_day(a["day"]), format_minutes(a["start_min"])
        try:
            if channel == "telegram":
                await channels[channel].send(chat_id, Outgoing(
                    f"تذكير: موعد {a['full_name']} غداً {day} الساعة {at} في {clinic['name']}."))
            else:
                await channels[channel].send_template(chat_id, template,
                                                      settings.whatsapp_reminder_lang,
                                                      [a["full_name"], day, at])
            sent += 1
        except Exception as e:
            log.error("reminder failed: %s", type(e).__name__)
            permanent = (isinstance(e, httpx.HTTPStatusError)
                         and 400 <= e.response.status_code < 500
                         and e.response.status_code != 429)
            if not permanent:
                await pool.execute("delete from bot_reminders where appointment_id=$1 "
                                   "and day=$2 and start_min=$3", *claim)
    return sent
