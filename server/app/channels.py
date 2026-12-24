import hashlib
import hmac

from .messages import Incoming, Outgoing

MAX_IMAGE = 10 * 1024 * 1024


class Telegram:
    def __init__(self, settings, http):
        self.s, self.http = settings, http
        self.api = f"https://api.telegram.org/bot{settings.telegram_token}"

    def valid(self, secret_header: str) -> bool:
        return bool(self.s.telegram_secret) and hmac.compare_digest(
            secret_header.encode(), self.s.telegram_secret.encode())

    @staticmethod
    def parse(update: dict) -> Incoming | None:
        m = update.get("message")
        if not m or m.get("chat", {}).get("type") != "private":
            return None
        msg = Incoming("telegram", str(m["chat"]["id"]), str(update["update_id"]),
                       text=m.get("text") or m.get("caption") or "")
        contact = m.get("contact")
        # نقبل فقط رقم المرسل نفسه، لا جهة اتصال يشاركها عن غيره.
        if contact and contact.get("user_id") == m.get("from", {}).get("id"):
            msg.phone = contact["phone_number"]
        if m.get("photo"):
            msg.image = m["photo"][-1]["file_id"]
        return msg

    async def send(self, chat_id: str, out: Outgoing):
        markup = ({"keyboard": [[{"text": "📱 مشاركة رقمي", "request_contact": True}]],
                   "resize_keyboard": True, "one_time_keyboard": True}
                  if out.ask_contact else {"remove_keyboard": True})
        r = await self.http.post(f"{self.api}/sendMessage", json={
            "chat_id": chat_id, "text": out.text[:4000], "reply_markup": markup})
        r.raise_for_status()

    async def download(self, file_id: str) -> bytes:
        r = await self.http.get(f"{self.api}/getFile", params={"file_id": file_id})
        r.raise_for_status()
        info = r.json()["result"]
        if info.get("file_size", 0) > MAX_IMAGE:
            raise ValueError("image too large")
        f = await self.http.get(
            f"https://api.telegram.org/file/bot{self.s.telegram_token}/{info['file_path']}")
        f.raise_for_status()
        return f.content

    async def set_webhook(self):
        r = await self.http.post(f"{self.api}/setWebhook", json={
            "url": f"{self.s.public_url}/webhook/telegram",
            "secret_token": self.s.telegram_secret, "allowed_updates": ["message"]})
        r.raise_for_status()


class WhatsApp:
    def __init__(self, settings, http):
        self.s, self.http = settings, http
        self.graph = f"https://graph.facebook.com/{settings.whatsapp_graph_version}"
        self.auth = {"Authorization": f"Bearer {settings.whatsapp_token}"}

    def valid(self, body: bytes, signature: str) -> bool:
        if not self.s.whatsapp_app_secret:
            return False
        expected = "sha256=" + hmac.new(
            self.s.whatsapp_app_secret.encode(), body, hashlib.sha256).hexdigest()
        return hmac.compare_digest(expected.encode(), signature.encode())

    def parse(self, payload: dict) -> list[Incoming]:
        out = []
        for entry in payload.get("entry", []):
            for change in entry.get("changes", []):
                value = change.get("value", {})
                if value.get("metadata", {}).get("phone_number_id") != self.s.whatsapp_phone_id:
                    continue
                for m in value.get("messages", []):
                    sender = m.get("from")
                    if not sender:
                        continue
                    msg = Incoming("whatsapp", sender, m["id"], phone=sender)
                    if m.get("type") == "text":
                        msg.text = m["text"]["body"]
                    elif m.get("type") == "image":
                        msg.image = m["image"]["id"]
                        msg.text = m["image"].get("caption", "")
                    out.append(msg)
        return out

    async def send(self, chat_id: str, out: Outgoing):
        r = await self.http.post(f"{self.graph}/{self.s.whatsapp_phone_id}/messages",
                                 headers=self.auth, json={
                                     "messaging_product": "whatsapp", "to": chat_id,
                                     "type": "text", "text": {"body": out.text[:4000]}})
        r.raise_for_status()

    async def send_template(self, chat_id: str, name: str, lang: str, params: list[str]):
        r = await self.http.post(f"{self.graph}/{self.s.whatsapp_phone_id}/messages",
                                 headers=self.auth, json={
                                     "messaging_product": "whatsapp", "to": chat_id,
                                     "type": "template", "template": {
                                         "name": name, "language": {"code": lang},
                                         "components": [{"type": "body", "parameters": [
                                             {"type": "text", "text": p} for p in params]}]}})
        r.raise_for_status()

    async def download(self, media_id: str) -> bytes:
        r = await self.http.get(f"{self.graph}/{media_id}", headers=self.auth)
        r.raise_for_status()
        info = r.json()
        if int(info.get("file_size", 0)) > MAX_IMAGE:
            raise ValueError("image too large")
        f = await self.http.get(info["url"], headers=self.auth)
        f.raise_for_status()
        return f.content
