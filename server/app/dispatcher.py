"""يربط القنوات بالبوت: منع التكرار، الحالة، الوضع، الصور."""
import asyncio
import json
import logging
import random
import time
import uuid
from collections import defaultdict, deque
from datetime import datetime, timedelta, timezone

from . import ai_bot, files, rules_bot, service
from .messages import Context, Incoming, Outgoing

log = logging.getLogger("iyadati")
IDLE = timedelta(minutes=30)
MAX_PER_MINUTE = 40
MAX_PENDING_IMAGES = 5


class Dispatcher:
    def __init__(self, settings, pool, http, channels, clock=None, sleep=asyncio.sleep):
        self.s, self.pool, self.http, self.channels = settings, pool, http, channels
        self.clock = clock or (lambda: datetime.now(settings.tz))
        self.sleep = sleep
        # تعمل الخدمة كنسخة واحدة: الأقفال والحد في الذاكرة.
        self.locks = defaultdict(asyncio.Lock)
        self.recent = defaultdict(deque)
        self.stylist = ai_bot.Stylist(settings, http)

    def _limited(self, key):
        q, now = self.recent[key], time.monotonic()
        while q and now - q[0] > 60:
            q.popleft()
        q.append(now)
        return len(q) > MAX_PER_MINUTE

    async def process(self, msg: Incoming):
        key = (msg.channel, msg.chat_id)
        if self._limited(key):
            return
        async with self.locks[key]:
            try:
                await self._process(msg)
            except Exception:
                # لا نسجل نص الرسالة: قد يحوي بيانات طبية.
                log.exception("failed to process %s message", msg.channel)

    async def _process(self, msg):
        async with self.pool.acquire() as conn:
            fresh = await conn.fetchval(
                "insert into bot_processed(channel, message_id) values ($1,$2) "
                "on conflict do nothing returning 1", msg.channel, msg.message_id)
            clinic = await service.clinic(conn)
            if not fresh or not clinic or clinic["bot_mode"] == "off":
                return
            row = await conn.fetchrow(
                "select state, updated_at from bot_conversations where channel=$1 and chat_id=$2",
                msg.channel, msg.chat_id)
            state = json.loads(row["state"]) if row else {}
            if row and datetime.now(timezone.utc) - row["updated_at"] > IDLE:
                state = {k: state[k] for k in ("phone",) if k in state}
            if msg.phone:
                state["phone"] = msg.phone

            ctx = Context(conn, clinic, self.s, self.clock(), msg.channel)
            ai = clinic["bot_mode"] == "ai" and self.s.ai_enabled
            replies = []
            if msg.image:
                pending = state.setdefault("pending_images", [])
                if len(pending) < MAX_PENDING_IMAGES:
                    pending.append(msg.image)
            text = msg.text.strip()
            if text or (msg.phone and msg.channel == "telegram"):
                replies = await rules_bot.handle(ctx, state, text or "شاركت رقمي")
            replies += await self._flush_images(ctx, state, bool(msg.image))

            await conn.execute(
                "insert into bot_conversations(channel, chat_id, state) values ($1,$2,$3) "
                "on conflict (channel, chat_id) do update set state=excluded.state, updated_at=now()",
                msg.channel, msg.chat_id, json.dumps(state, ensure_ascii=False))

        if replies and ai:
            for out in replies:
                out.text = await self.stylist.style(out.text)
            await self.sleep(random.uniform(3, 6))
        for out in replies:
            await self.channels[msg.channel].send(msg.chat_id, out)

    async def _flush_images(self, ctx, state, just_received):
        pending = state.get("pending_images") or []
        if not pending:
            return []
        patient = state.get("last_patient_id")
        if not patient and state.get("phone"):
            found = await service.patients_by_phone(ctx.conn, state["phone"])
            if len(found) == 1:
                patient = str(found[0]["id"])
        if not patient:
            return ([Outgoing("وصلت الصورة، وسأضيفها للملف بعد تحديد المريض أثناء الحجز.")]
                    if just_received else [])
        saved, failed = 0, []
        for ref in pending:
            try:
                data = await self.channels[ctx.channel].download(ref)
                await files.save_image(ctx.conn, self.s, self.http, ctx.clinic["id"],
                                       uuid.UUID(patient), data)
                saved += 1
            except Exception:
                log.exception("image not saved")
                failed.append(ref)
        state["pending_images"] = []
        out = []
        if saved:
            out.append(Outgoing(f"تم حفظ {saved} من الصور في الملف."))
        if failed:
            out.append(Outgoing("تعذر حفظ صورة، أعد إرسالها أو أحضرها معك للعيادة."))
        return out
