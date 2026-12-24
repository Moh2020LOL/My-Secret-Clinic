import os
from dataclasses import dataclass, field
from zoneinfo import ZoneInfo


def _env(name: str, default: str = "") -> str:
    return os.environ.get(name, default).strip()


@dataclass(frozen=True)
class Settings:
    database_url: str = field(default_factory=lambda: _env("DATABASE_URL"))
    supabase_url: str = field(default_factory=lambda: _env("SUPABASE_URL").rstrip("/"))
    supabase_secret_key: str = field(default_factory=lambda: _env("SUPABASE_SECRET_KEY"))
    timezone: str = field(default_factory=lambda: _env("CLINIC_TIMEZONE", "Asia/Hebron"))
    emergency_number: str = field(default_factory=lambda: _env("EMERGENCY_NUMBER", "101"))

    telegram_token: str = field(default_factory=lambda: _env("TELEGRAM_BOT_TOKEN"))
    telegram_secret: str = field(default_factory=lambda: _env("TELEGRAM_WEBHOOK_SECRET"))
    public_url: str = field(default_factory=lambda: _env("PUBLIC_URL").rstrip("/"))

    whatsapp_token: str = field(default_factory=lambda: _env("WHATSAPP_TOKEN"))
    whatsapp_phone_id: str = field(default_factory=lambda: _env("WHATSAPP_PHONE_NUMBER_ID"))
    whatsapp_app_secret: str = field(default_factory=lambda: _env("WHATSAPP_APP_SECRET"))
    whatsapp_verify_token: str = field(default_factory=lambda: _env("WHATSAPP_VERIFY_TOKEN"))
    whatsapp_graph_version: str = field(default_factory=lambda: _env("WHATSAPP_GRAPH_VERSION"))

    whatsapp_reminder_template: str = field(default_factory=lambda: _env("WHATSAPP_REMINDER_TEMPLATE"))
    whatsapp_reminder_lang: str = field(default_factory=lambda: _env("WHATSAPP_REMINDER_LANG", "ar"))

    gemini_key: str = field(default_factory=lambda: _env("GEMINI_API_KEY"))
    gemini_model: str = field(default_factory=lambda: _env("GEMINI_MODEL", "gemini-3.8-flash"))

    @property
    def tz(self) -> ZoneInfo:
        return ZoneInfo(self.timezone)

    @property
    def ai_enabled(self) -> bool:
        return bool(self.gemini_key)
