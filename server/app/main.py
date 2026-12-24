import asyncio
import json
import logging
from contextlib import asynccontextmanager
from datetime import datetime

import asyncpg
import httpx
from fastapi import BackgroundTasks, FastAPI, HTTPException, Request, Response

from . import reminders
from .channels import Telegram, WhatsApp
from .config import Settings
from .dispatcher import Dispatcher

log = logging.getLogger("iyadati")


async def _cleanup(pool):
    while True:
        try:
            await pool.execute("delete from bot_processed where created_at < now() - interval '3 days'")
            # المحادثة التي فيها رقم موثّق تبقى سنة لإرسال التذكيرات.
            await pool.execute("delete from bot_conversations where updated_at < now() - "
                               "case when state ? 'phone' then interval '365 days' "
                               "else interval '30 days' end")
        except Exception:
            log.exception("cleanup failed")
        await asyncio.sleep(24 * 3600)


async def _remind(pool, settings, channels):
    while True:
        try:
            await reminders.run_once(pool, settings, channels, datetime.now(settings.tz))
        except Exception:
            log.exception("reminders failed")
        await asyncio.sleep(600)


def create_app(settings: Settings | None = None) -> FastAPI:
    settings = settings or Settings()

    @asynccontextmanager
    async def lifespan(app):
        # سجلات httpx تطبع الروابط، ورابط تيليجرام يحوي التوكن.
        logging.getLogger("httpx").setLevel(logging.WARNING)
        # statement_cache_size=0 ليعمل مع pooler الخاص بـ Supabase.
        pool = await asyncpg.create_pool(settings.database_url, min_size=1, max_size=5,
                                         statement_cache_size=0)
        http = httpx.AsyncClient(timeout=30)
        app.state.telegram = Telegram(settings, http)
        app.state.whatsapp = WhatsApp(settings, http)
        app.state.dispatcher = Dispatcher(
            settings, pool, http,
            {"telegram": app.state.telegram, "whatsapp": app.state.whatsapp})
        if settings.telegram_token and settings.telegram_secret and settings.public_url:
            try:
                await app.state.telegram.set_webhook()
            except Exception as e:
                log.error("setWebhook failed: %s", type(e).__name__)
        cleaner = asyncio.create_task(_cleanup(pool))
        reminder = asyncio.create_task(_remind(
            pool, settings, {"telegram": app.state.telegram, "whatsapp": app.state.whatsapp}))
        yield
        reminder.cancel()
        cleaner.cancel()
        await http.aclose()
        await pool.close()

    app = FastAPI(lifespan=lifespan, docs_url=None, redoc_url=None, openapi_url=None)

    @app.get("/health")
    async def health():
        return {"ok": True}

    @app.post("/webhook/telegram")
    async def telegram(request: Request, tasks: BackgroundTasks):
        channel = request.app.state.telegram
        if not channel.valid(request.headers.get("x-telegram-bot-api-secret-token", "")):
            raise HTTPException(403)
        msg = channel.parse(await request.json())
        if msg:
            tasks.add_task(request.app.state.dispatcher.process, msg)
        return {"ok": True}

    @app.get("/webhook/whatsapp")
    async def whatsapp_verify(request: Request):
        q = request.query_params
        if (settings.whatsapp_verify_token and q.get("hub.mode") == "subscribe"
                and q.get("hub.verify_token") == settings.whatsapp_verify_token):
            return Response(q.get("hub.challenge", ""), media_type="text/plain")
        raise HTTPException(403)

    @app.post("/webhook/whatsapp")
    async def whatsapp(request: Request, tasks: BackgroundTasks):
        channel = request.app.state.whatsapp
        body = await request.body()
        if not channel.valid(body, request.headers.get("x-hub-signature-256", "")):
            raise HTTPException(403)
        for msg in channel.parse(json.loads(body)):
            tasks.add_task(request.app.state.dispatcher.process, msg)
        return {"ok": True}

    return app


app = create_app()
