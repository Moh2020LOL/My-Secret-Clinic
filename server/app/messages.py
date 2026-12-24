from dataclasses import dataclass


@dataclass
class Incoming:
    channel: str          # telegram | whatsapp
    chat_id: str
    message_id: str
    text: str = ""
    phone: str | None = None   # موثّق من المنصة فقط
    image: str | None = None   # معرف الملف على المنصة


@dataclass
class Outgoing:
    text: str
    ask_contact: bool = False


@dataclass
class Context:
    conn: object
    clinic: object
    settings: object
    now: object
    channel: str
